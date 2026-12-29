import 'dart:async';
import 'dart:typed_data';

import 'glossary.dart';

// Plain Dart (no Flutter): the translation benchmark (tool/benchmark/, kept
// local, not in git) scores these exact rules on labelled photos.

/// A box in normalised image coordinates (0..1, or any one scale).
typedef Box = ({double left, double top, double right, double bottom});

/// One object of the second scan: its name in the main language and box.
typedef Named = ({String name, Box box});

/// Boxes at least this similar (intersection over union) are the same
/// object in both scans.
const matchIou = 0.5;

/// Intersection over union of two boxes: 1 for the same box, 0 apart.
double iou(Box a, Box b) {
  final ix =
      (a.right < b.right ? a.right : b.right) -
      (a.left > b.left ? a.left : b.left);
  final iy =
      (a.bottom < b.bottom ? a.bottom : b.bottom) -
      (a.top > b.top ? a.top : b.top);
  final i = (ix > 0 ? ix : 0) * (iy > 0 ? iy : 0);
  final u =
      (a.right - a.left) * (a.bottom - a.top) +
      (b.right - b.left) * (b.bottom - b.top) -
      i;
  return u > 0 ? i / u : 0;
}

/// The object of [others] whose box overlaps [box] most (the first on a
/// tie), with its IoU; null with 0 when none overlaps.
(Named?, double) bestMatch(Box box, List<Named> others) {
  Named? best;
  var score = 0.0;
  for (final o in others) {
    final s = iou(box, o.box);
    if (s > score) (best, score) = (o, s);
  }
  return (best, score);
}

/// The card's translation of [word] (at [box]): the [second] scan's name at
/// the same spot, when Wiktionary agrees that it means the same; else null
/// (the card offers "Look up"). Never a word the scan didn't see.
String? translationOf({
  required Glossary learn,
  required Glossary main,
  required String word,
  required Box box,
  required List<Named> second,
}) {
  final (match, score) = bestMatch(box, second);
  if (match == null || score < matchIou) return null;
  return sameMeaning(learn, word, main, match.name) ? match.name : null;
}

/// What the second scan asks Mirage for: only names and boxes, the same
/// options the benchmark uses.
const secondScanOptions = <String, Object?>{
  'sections': ['objects'],
  'fields': ['bbox', 'score'],
  'max_objects': 24,
};

/// One photo's second scan and the glossaries that check it: started once the
/// first scan's stickers are up, [ready] once all are in. Without one of them
/// (a failed scan) there are no translations.
class SecondScan {
  SecondScan({
    required this.into,
    required Future<List<Named>> scan,
    required Future<Glossary> learn,
    required Future<Glossary> main,
  }) {
    done = () async {
      final (objects, l, m) = await (
        scan.then<List<Named>?>((v) => v, onError: (_) => null),
        learn.then<Glossary?>((v) => v, onError: (_) => null),
        main.then<Glossary?>((v) => v, onError: (_) => null),
      ).wait;
      _objects = objects ?? const [];
      _learn = l;
      _main = m;
      _ready = true;
    }();
  }

  /// The main language, the second scan's.
  final String into;
  late final Future<void> done;

  bool _ready = false;
  List<Named> _objects = const [];
  Glossary? _learn, _main;

  bool get ready => _ready;

  /// [word]'s card translation; null when there is none, or not [ready].
  String? translate(String word, Box box) {
    final learn = _learn, main = _main;
    if (learn == null || main == null) return null;
    return translationOf(
      learn: learn,
      main: main,
      word: word,
      box: box,
      second: _objects,
    );
  }
}

/// The two scans of one frozen photo, newest run wins: the first in the
/// learning language (its result gives the stickers), then the second in
/// the main language (its [second] gives the card's translation). A run
/// started meanwhile (a language change, another photo) makes an older
/// run's results drop out. Until a run's first scan succeeds, [second] stays
/// the one that goes with the stickers still on screen.
class PhotoScans<T> {
  PhotoScans({
    required this.firstScan,
    required this.secondScan,
    required this.glossary,
  });

  final Future<T> Function(Uint8List jpeg, String learn) firstScan;
  final Future<List<Named>> Function(Uint8List jpeg, String into) secondScan;
  final Future<Glossary> Function(String code) glossary;

  int _run = 0;

  /// The second scan that goes with the latest first scan that succeeded.
  SecondScan? get second => _second;
  SecondScan? _second;

  /// Scans [jpeg] in [learn], then starts the second scan in [into]. Null
  /// when a newer run started before the first scan finished or failed. When
  /// the newest run's first scan fails, [second] stays as it was.
  Future<T?> run(Uint8List jpeg, String learn, String into) async {
    final run = ++_run;
    final T result;
    try {
      result = await firstScan(jpeg, learn);
    } catch (_) {
      if (run != _run) return null;
      rethrow;
    }
    if (run != _run) return null;
    _second = SecondScan(
      into: into,
      scan: secondScan(jpeg, into),
      learn: glossary(learn),
      main: glossary(into),
    );
    return result;
  }

  /// Drops the current run (the photo is gone).
  void clear() {
    _run++;
    _second = null;
  }
}
