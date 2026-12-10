import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'cactus_bindings.dart';
import 'frame.dart';
import 'mirage_result.dart';

/// Default options passed to `cactus_describe` as JSON. Key names come from
/// the Cactus Python wrapper and blog; the debug sheet can change them.
const Map<String, Object?> kDefaultDescribeOptions = {
  'sections': ['scene', 'objects'],
  'fields': ['bbox', 'score', 'mask', 'position', 'description'],
  'mask_format': 'largest',
  'max_objects': 24,
};

/// Result of one scan, with timings for the debug line.
class ScanResult {
  const ScanResult({
    required this.scan,
    required this.frameWidth,
    required this.frameHeight,
    required this.convertMs,
    required this.modelMs,
  });

  final MirageScan scan;
  final int frameWidth;
  final int frameHeight;
  final int convertMs;
  final int modelMs;

  int get totalMs => convertMs + modelMs;
}

class MirageException implements Exception {
  MirageException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Runs Mirage in its own isolate. Only that isolate touches native code;
/// this class is the plain-Dart front door for the UI.
class MirageEngine {
  MirageEngine._(this._isolate, this._requests, this.loadMs);

  final Isolate _isolate;
  final SendPort _requests;

  /// Time `cactus_load` took, for the debug line.
  final int loadMs;

  static Future<MirageEngine> start(ByteData model) async {
    final replies = ReceivePort();
    final isolate = await Isolate.spawn(
      _engineMain,
      _Init(
        replies.sendPort,
        TransferableTypedData.fromList([model.buffer.asUint8List(
          model.offsetInBytes,
          model.lengthInBytes,
        )]),
      ),
      debugName: 'mirage-engine',
    );
    final first = await replies.first;
    replies.close();
    if (first is _Ready) return MirageEngine._(isolate, first.port, first.loadMs);
    isolate.kill();
    throw MirageException(first is _Failed ? first.error : 'engine did not start');
  }

  Future<ScanResult> describeJpeg(
    Uint8List jpeg, {
    Map<String, Object?> options = kDefaultDescribeOptions,
    String? language,
  }) =>
      _send(_Request(jpeg, jsonEncode(options), language));

  Future<ScanResult> _send(_Request request) async {
    final reply = ReceivePort();
    _requests.send((request, reply.sendPort));
    final result = await reply.first;
    reply.close();
    if (result is ScanResult) return result;
    throw MirageException(result is _Failed ? result.error : '$result');
  }

  void dispose() => _isolate.kill(priority: Isolate.immediate);
}

// ---------------------------------------------------------------------------
// Messages

class _Init {
  _Init(this.reply, this.model);
  final SendPort reply;
  final TransferableTypedData model;
}

class _Ready {
  _Ready(this.port, this.loadMs);
  final SendPort port;
  final int loadMs;
}

class _Failed {
  _Failed(this.error);
  final String error;
}

class _Request {
  _Request(this.jpeg, this.options, this.language);
  final Uint8List jpeg;
  final String options;
  final String? language;
}

// ---------------------------------------------------------------------------
// Engine isolate

Future<void> _engineMain(_Init init) async {
  final CactusBindings cactus;
  final int loadMs;
  try {
    final sw = Stopwatch()..start();
    cactus = CactusBindings.open();
    final bytes = init.model.materialize().asUint8List();
    // Kept for the life of the isolate: cactus.h doesn't say whether
    // cactus_load copies the archive.
    final model = malloc<Uint8>(bytes.length);
    model.asTypedList(bytes.length).setAll(0, bytes);
    final rc = cactus.load(model.cast(), bytes.length);
    if (rc < 0) throw MirageException('cactus_load: ${cactus.lastErrorText()}');
    if (cactus.models() & CactusBindings.vision == 0) {
      throw MirageException('mirage.cact did not load as a vision model');
    }
    loadMs = sw.elapsedMilliseconds;
  } catch (e) {
    init.reply.send(_Failed('$e'));
    return;
  }

  final runner = _Runner(cactus);
  final requests = ReceivePort();
  init.reply.send(_Ready(requests.sendPort, loadMs));
  await for (final msg in requests) {
    final (request, reply) = msg as (_Request, SendPort);
    try {
      reply.send(runner.run(request));
    } catch (e) {
      reply.send(_Failed('$e'));
    }
  }
}

class _Runner {
  _Runner(this.cactus);

  final CactusBindings cactus;
  Pointer<Uint8> _rgb = nullptr;
  int _rgbCap = 0;
  int _outCap = 4 * 1024 * 1024;
  late Pointer<Uint8> _out = malloc<Uint8>(_outCap);

  ScanResult run(_Request r) {
    final sw = Stopwatch()..start();
    final frame = frameFromJpeg(r.jpeg);
    final convertMs = sw.elapsedMilliseconds;
    sw
      ..reset()
      ..start();
    final raw = _describe(frame, r.options, r.language);
    final modelMs = sw.elapsedMilliseconds;
    return ScanResult(
      scan: parseMirage(raw),
      frameWidth: frame.width,
      frameHeight: frame.height,
      convertMs: convertMs,
      modelMs: modelMs,
    );
  }

  String _describe(RgbFrame f, String options, String? language) {
    if (_rgbCap < f.rgb.length) {
      if (_rgb != nullptr) malloc.free(_rgb);
      _rgb = malloc<Uint8>(f.rgb.length);
      _rgbCap = f.rgb.length;
    }
    _rgb.asTypedList(f.rgb.length).setAll(0, f.rgb);
    final opts = options.toNativeUtf8();
    final lang = language == null || language.isEmpty
        ? nullptr.cast<Utf8>()
        : language.toNativeUtf8();
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        final rc = cactus.describe(_rgb.cast(), f.width, f.height, opts, lang,
            nullptr, _out.cast(), _outCap);
        if (rc >= 0) return _out.cast<Utf8>().toDartString();
        final err = cactus.lastErrorText();
        // Some Cactus calls report "<n> bytes needed" when out is too small.
        final needed = RegExp(r'(\d+) bytes needed').firstMatch(err);
        if (needed == null || attempt > 0) {
          throw MirageException('cactus_describe ($rc): $err');
        }
        malloc.free(_out);
        _outCap = int.parse(needed.group(1)!) + 1024;
        _out = malloc<Uint8>(_outCap);
      }
      throw MirageException('cactus_describe failed');
    } finally {
      malloc.free(opts);
      if (lang != nullptr) malloc.free(lang);
    }
  }
}
