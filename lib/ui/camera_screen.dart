import 'dart:async';

import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../engine/frame.dart';
import '../engine/mirage_engine.dart';
import '../engine/mirage_result.dart';
import '../glossary.dart';
import '../glossary_assets.dart';
import '../languages.dart';
import '../onboarding/guide.dart';
import '../onboarding/onboarding.dart';
import '../onboarding/sample_scene.dart';
import '../settings.dart';
import '../speech.dart';
import '../translation.dart';
import '../system.dart';
import '../words/word_store.dart';
import 'label_overlay.dart';
import 'sheets.dart';
import 'theme.dart';
import 'word_sheet.dart';
import 'words_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({
    super.key,
    required this.settings,
    required this.engine,
    required this.onReplayOnboarding,
    this.startCamera = true,
  });

  final Settings settings;

  /// Mirage, still loading at first; a photo taken before it is ready is
  /// kept and labelled once it is.
  final Future<MirageEngine> engine;

  /// False after "Not now": the camera stays off until the shutter is tapped.
  final bool startCamera;
  final VoidCallback onReplayOnboarding;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  final _speech = Speech();
  WordStore? _store;

  CameraController? _camera;
  String? _cameraError;

  /// The camera is off: not started yet ("Not now") or refused.
  late bool _cameraOff = !widget.startCamera;
  bool _cameraDenied = false;
  bool _cameraStarting = false;

  MirageEngine? _engine;
  String? _engineError;

  /// A photo is waiting for Mirage to finish loading.
  bool _waitingForMirage = false;

  late Language _language = widget.settings.learning;
  Map<String, Object?> _options = Map.of(kDefaultDescribeOptions);

  /// Scans under way (a language change may start one while another runs).
  int _busy = 0;
  bool get _scanning => _busy > 0;
  Uint8List? _photo;

  /// Names the frozen photo, so a word keeps one picture per photo.
  String? _photoId;

  /// The language [_labels] are in (the picker may already show another
  /// while a re-scan runs).
  Language? _labelsLanguage;

  /// Both scans of the frozen photo: the learning language's for the
  /// stickers, then the reader's own for the word card, which waits for it.
  late final _scans = PhotoScans<ScanResult>(
    firstScan: (jpeg, learn) async {
      final engine = await _readyEngine();
      final r = await engine.describeJpeg(jpeg,
          options: _options, language: learn == 'en' ? null : learn);
      _saveScan(jpeg, r, learn);
      return r;
    },
    secondScan: (jpeg, into) async =>
        secondScan(await widget.engine, jpeg, into),
    glossary: loadGlossary,
  );
  Size? _frameSize;
  List<MirageObject> _labels = const [];
  int? _selected;
  bool _flashAreas = false;
  Timer? _flashTimer;
  ScanResult? _last;
  String? _scanError;

  /// The frozen photo has been through Mirage (its stickers may be none).
  bool _scanned = false;

  /// The word just saved as the first one, for the "Your first word!" card.
  String? _firstWord;
  File? _firstPicture;

  /// My words has something new since it was last opened.
  bool _wordsBadge = false;

  final _shutterKey = GlobalKey();
  final _stickerKey = GlobalKey();
  final _sheetKey = GlobalKey();
  final _saveKey = GlobalKey();

  bool get _frozen => _photo != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_cameraOff) _initCamera();
    widget.engine.then(
      (e) {
        if (mounted) setState(() => _engine = e);
      },
      onError: (Object e) {
        if (mounted) setState(() => _engineError = '$e');
      },
    );
    WordStore.open().then(
      (s) {
        if (mounted) setState(() => _store = s);
      },
      onError: (Object e) {
        debugPrint('NOMEO could not open saved words: $e');
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    _flashTimer?.cancel();
    _speech.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final camera = _camera;
    if (state == AppLifecycleState.inactive) {
      _camera = null;
      camera?.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed && camera == null) {
      _resumeCamera();
    }
  }

  /// Restarts the camera after the app was in the background. While it is
  /// off, only once it was allowed in Settings, so Android's prompt doesn't
  /// come back by itself.
  Future<void> _resumeCamera() async {
    if (_cameraOff && !await System.cameraAllowed()) return;
    _initCamera();
  }

  /// Starts the camera, which shows Android's prompt the first time.
  Future<void> _initCamera() async {
    if (_cameraStarting) return;
    _cameraStarting = true;
    try {
      final cameras = await availableCameras();
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _cameraError = null;
        _cameraOff = false;
        _cameraDenied = false;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.code == 'CameraAccessDenied') {
          _cameraOff = true;
          _cameraDenied = true;
        } else {
          _cameraError = 'Camera: ${e.description ?? e.code}';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _cameraError = 'Camera: $e');
    } finally {
      _cameraStarting = false;
    }
  }

  // --- Scanning -----------------------------------------------------------

  /// Keeps the exact photo Mirage saw and its answer, to compare against
  /// Cactus's reference runner. On Android they land in
  /// /sdcard/Android/data/com.nomeo.app/files/scans (readable with adb pull).
  Future<void> _saveScan(Uint8List jpeg, ScanResult r, String language) async {
    try {
      final base = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      final dir = await Directory('${base.path}/scans').create(recursive: true);
      final name = '${DateTime.now().toIso8601String().replaceAll(':', '-')}'
          '_$language';
      await File('${dir.path}/$name.jpg').writeAsBytes(jpeg);
      await File('${dir.path}/$name.json').writeAsString(r.scan.raw);
    } catch (e) {
      debugPrint('NOMEO could not save scan: $e');
    }
  }

  Future<void> _freeze() async {
    final camera = _camera;
    if (camera == null || _scanning) return;
    setState(() {
      _busy++;
      _scanError = null;
    });
    try {
      final file = await camera.takePicture();
      final bytes = await file.readAsBytes();
      setState(() {
        _photo = bytes;
        _photoId = '${DateTime.now().microsecondsSinceEpoch}';
        _scanned = false;
      });
      await _scanPhoto(bytes);
    } catch (e) {
      if (mounted) setState(() => _scanError = '$e');
    } finally {
      if (mounted) setState(() => _busy--);
    }
  }

  /// Freezes and scans the photo that ships with the app, for when the
  /// first scans find nothing.
  Future<void> _trySample() async {
    if (_scanning) return;
    final bytes = (await rootBundle.load(sampleAsset)).buffer.asUint8List();
    if (!mounted) return;
    setState(() {
      _busy++;
      _scanError = null;
      _photo = bytes;
      _scans.clear();
      _photoId = 'sample';
      _labels = const [];
      _selected = null;
      _scanned = false;
    });
    try {
      await _scanPhoto(bytes);
    } catch (e) {
      if (mounted) setState(() => _scanError = '$e');
    } finally {
      if (mounted) setState(() => _busy--);
    }
  }

  /// Freezes a photo picked from the gallery and scans it like a taken one.
  /// Cancelling the picker changes nothing.
  Future<void> _pickPhoto() async {
    if (_scanning) return;
    final XFile? file;
    try {
      // Ask the picker for a moderate size; HEIC comes back as JPEG.
      file = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 2560, maxHeight: 2560);
    } catch (e) {
      if (mounted) setState(() => _scanError = 'Gallery: $e');
      return;
    }
    if (file == null || !mounted || _scanning) return;
    setState(() {
      _busy++;
      _scanError = null;
    });
    try {
      final picked = await file.readAsBytes();
      // A tear-off, not a closure: a closure here would capture this async
      // method's context (its Future), which can't be sent to an isolate.
      final bytes = await compute(uprightJpeg, picked);
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _scans.clear();
        _photoId = '${DateTime.now().microsecondsSinceEpoch}';
        _labels = const [];
        _selected = null;
        _scanned = false;
      });
      await _scanPhoto(bytes);
    } catch (e) {
      if (mounted) setState(() => _scanError = '$e');
    } finally {
      if (mounted) setState(() => _busy--);
    }
  }

  /// Mirage, waiting for it to finish loading if need be.
  Future<MirageEngine> _readyEngine() async {
    final engine = _engine;
    if (engine != null) return engine;
    setState(() => _waitingForMirage = true);
    try {
      return await widget.engine;
    } finally {
      if (mounted) setState(() => _waitingForMirage = false);
    }
  }

  /// Runs both scans on the frozen photo (again after a language change).
  /// The stickers come with the first; the card waits for the second.
  Future<void> _scanPhoto(Uint8List bytes) async {
    final language = _language;
    final result = await _scans.run(bytes, language.code, _mainCode);
    if (result == null || !mounted || _photo != bytes) return;
    setState(() {
      _last = result;
      _scanError = null;
      _frameSize =
          Size(result.frameWidth.toDouble(), result.frameHeight.toDouble());
      _labels = pickStickers(result.scan.objects);
      _labelsLanguage = language;
      _selected = null;
      _scanned = true;
    });
    _flashAllAreas();
    final second = _scans.second!;
    second.done.then((_) {
      if (mounted && _scans.second == second) setState(() {});
    });
  }

  /// The reader's own language, the translations'.
  String get _mainCode => widget.settings.mainLanguage(phoneLanguage()).code;

  /// [o]'s card translation from [second], the scan that goes with its
  /// sticker; null while that scan runs. During a re-scan (or after a failed
  /// one) the old stickers keep their old translations.
  static Choice? _choose(SecondScan? second, MirageObject o) =>
      second?.choose(o.name, (
        left: o.box.left,
        top: o.box.top,
        right: o.box.right,
        bottom: o.box.bottom,
      ));

  /// What to store for [o]: the translation its card shows, if any.
  static SavedTranslation? _savedTranslation(
      SecondScan? second, MirageObject o) {
    final choice = _choose(second, o);
    final t = choice?.translation;
    if (second == null || choice == null || t == null) return null;
    return SavedTranslation(
      text: t.text,
      language: t.english ? 'en' : second.into,
      level: choice.level.name,
      partial: t.partial,
    );
  }

  /// Opens the word on Wiktionary, in the browser (online, only on press).
  void _lookUp(int i) {
    final language = _labelsLanguage ?? _language;
    launchUrl(
      wiktionaryUrl(_labels[i].name, language.english),
      mode: LaunchMode.externalApplication,
    ).catchError((Object e) {
      debugPrint('NOMEO could not open Wiktionary: $e');
      return false;
    });
  }

  /// Shows every object's area right after a scan, then fades it out.
  void _flashAllAreas() {
    _flashTimer?.cancel();
    setState(() => _flashAreas = true);
    _flashTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _flashAreas = false);
    });
  }

  /// Re-scans the frozen photo (both scans) after either language changed.
  Future<void> _setLanguage(Language language) async {
    setState(() => _language = language);
    widget.settings.language = language.code;
    _saveSettings();
    final photo = _photo;
    if (photo == null) return;
    setState(() {
      _busy++;
      _scanError = null;
    });
    try {
      await _scanPhoto(photo);
    } catch (e) {
      if (mounted) setState(() => _scanError = '$e');
    } finally {
      if (mounted) setState(() => _busy--);
    }
  }

  void _unfreeze() {
    setState(() {
      _photo = null;
      _scans.clear();
      _photoId = null;
      _labels = const [];
      _selected = null;
      _scanned = false;
      _firstWord = null;
    });
  }

  void _saveSettings() => widget.settings.save().catchError(
    (Object e) => debugPrint('NOMEO could not save settings: $e'),
  );

  void _skipTips() {
    setState(() => widget.settings.tipsDone = true);
    _saveSettings();
  }

  /// Opens the word's card and says it; only the card's button saves.
  void _onStickerTap(int i) {
    _flashTimer?.cancel();
    setState(() {
      _flashAreas = false;
      _selected = i;
    });
    _speak(i);
  }

  void _speak(int i) => _speech.say(_labels[i].name, _labelsLanguage ?? _language);

  void _closeCard() => setState(() {
    _selected = null;
    _firstWord = null;
  });

  /// Saves a word in the background; the tick and the card update once stored.
  /// Saved while the second scan still runs, it gets its translation when
  /// that scan is done, even if the photo is gone by then.
  Future<void> _saveWord(MirageObject object, Language language) async {
    final store = _store, photo = _photo, photoId = _photoId;
    final second = _scans.second;
    if (store == null || photo == null || photoId == null) return;
    // The word that ends the tips counts as the first one too, so a replay
    // shows the card again.
    final first = store.length == 0 || !widget.settings.tipsDone;
    final pending = second != null && !second.ready;
    try {
      final card = await store.save(
        language: language.code,
        photo: photoId,
        jpeg: photo,
        object: object,
        sceneObjects: _labels,
        translation: _savedTranslation(second, object),
      );
      if (pending) {
        _translateLater(store, second, object, language, photoId);
      }
      if (!mounted) return;
      setState(() {
        if (first) {
          _firstWord = card.name;
          _firstPicture = card.pictures.isEmpty
              ? null
              : store.file(card.pictures.first.file);
          _wordsBadge = true;
        }
      });
      // Saving a word is the last tip's step.
      if (!widget.settings.tipsDone) _skipTips();
    } catch (e) {
      debugPrint('NOMEO could not save word: $e');
    }
  }

  /// Adds the translation to a word that was saved before [second] was done.
  Future<void> _translateLater(WordStore store, SecondScan second,
      MirageObject object, Language language, String photoId) async {
    try {
      await second.done;
      final translation = _savedTranslation(second, object);
      if (translation == null) return;
      await store.addTranslation(
        language: language.code,
        name: object.name,
        photo: photoId,
        translation: translation,
      );
    } catch (e) {
      debugPrint('NOMEO could not save translation: $e');
    }
  }

  /// Roughly the word card's height above the bottom inset.
  static const _cardHeight = 230.0;

  /// The top bar's height below the status bar (48 dp buttons, 8 dp padding).
  static const _topBarHeight = 64.0;

  /// The shutter row's height above the bottom inset: padding, the 76 dp
  /// shutter, and up to two lines of scan timings.
  static const _bottomBarHeight = 152.0;

  /// Pans and zooms (up to 1.6×) the frozen photo so the selected object
  /// sits centred between the top bar and the word card, never pulling the
  /// photo's edge inside the screen.
  Matrix4 _zoom(Rect view) {
    final sel = _selected, frame = _frameSize;
    if (sel == null || frame == null) return Matrix4.identity();
    final screen = MediaQuery.sizeOf(context);
    final r = CoverMapping(frame, screen).rect(_labels[sel].box);
    final s = math.min(
        1.6,
        math.max(1.0,
            math.min(view.width * 0.85 / r.width, view.height * 0.8 / r.height)));
    final double tx = (view.center.dx - r.center.dx * s)
        .clamp(screen.width - screen.width * s, 0.0);
    final double ty = (view.center.dy - r.center.dy * s)
        .clamp(math.min(0.0, view.bottom + 28 - screen.height * s), 0.0);
    return Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(s, s, 1, 1);
  }

  /// Indexes of stickers whose word is in the deck.
  Set<int> get _savedLabels {
    final store = _store, language = _labelsLanguage;
    if (store == null || language == null) return const {};
    return {
      for (var i = 0; i < _labels.length; i++)
        if (store.has(language.code, _labels[i].name)) i,
    };
  }

  Future<void> _changeLanguage() async {
    final main = _mainCode;
    await showLanguagePage(context, widget.settings);
    if (!mounted) return;
    // Not only on "Done": "I speak" is saved even when the page is left with
    // the back button.
    final learning = widget.settings.learning;
    if (learning != _language || _mainCode != main) _setLanguage(learning);
  }

  Future<void> _openWords() async {
    final store = _store;
    if (store == null) return;
    setState(() => _wordsBadge = false);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            WordsScreen(store: store, language: _language, speech: _speech),
      ),
    );
    if (mounted) setState(() {});
  }

  // --- UI -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final sel = _selected;
    final saved = _savedLabels;
    final choice = sel == null ? null : _choose(_scans.second, _labels[sel]);
    final translation = choice?.translation;
    final screen = MediaQuery.sizeOf(context);
    final inset = MediaQuery.paddingOf(context);
    // The space between the top bar and the word card.
    final view = Rect.fromLTRB(
      0,
      inset.top + 56,
      screen.width,
      screen.height - inset.bottom - _cardHeight,
    );
    final tip = _tip;
    final firstWord = _firstWord;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // The photo and the stickers move together onto the selected object.
          TweenAnimationBuilder<Matrix4>(
            tween: Matrix4Tween(end: _zoom(view)),
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            builder: (context, zoom, _) => Stack(
              fit: StackFit.expand,
              children: [
                _frozen
                    ? Transform(transform: zoom, child: _imageLayer())
                    : _imageLayer(),
                if (_frameSize != null && _labels.isNotEmpty)
                  LabelOverlay(
                    labels: _labels,
                    frameSize: _frameSize!,
                    selected: sel,
                    saved: saved,
                    onTap: _onStickerTap,
                    showAllAreas: _flashAreas,
                    zoom: zoom.isIdentity() ? null : zoom,
                    // Stickers stay clear of the bars, so taps reach them.
                    stickerArea: sel == null
                        ? Rect.fromLTRB(
                            0,
                            inset.top + _topBarHeight,
                            screen.width,
                            screen.height - inset.bottom - _bottomBarHeight,
                          )
                        : view.deflate(10),
                    onMiss: _closeCard,
                    target: _tipSticker,
                    targetKey: _stickerKey,
                  ),
              ],
            ),
          ),
          SafeArea(
            child: Align(alignment: Alignment.topCenter, child: _topBar()),
          ),
          // The word's card replaces the shutter row while it is open.
          Align(
            alignment: Alignment.bottomCenter,
            child: sel == null
                ? _bottomBar()
                : WordSheet(
                    key: ValueKey(sel),
                    measureKey: _sheetKey,
                    saveKey: _saveKey,
                    name: _labels[sel].name,
                    translation: translation,
                    translating: choice == null,
                    // Only once the answer is in: no flash of the button
                    // while the second scan runs.
                    onLookUp:
                        choice != null &&
                            (translation == null ||
                                translation.english ||
                                translation.partial)
                        ? () => _lookUp(sel)
                        : null,
                    details: _labels[sel].details,
                    saved: saved.contains(sel),
                    onSpeak: () => _speak(sel),
                    onSave: _store == null
                        ? null
                        : () => _saveWord(
                            _labels[sel], _labelsLanguage ?? _language),
                    onClose: _closeCard,
                  ),
          ),
          if (sel != null && firstWord != null)
            _aboveCard(
              FirstWordCard(
                word: firstWord,
                picture: _firstPicture,
                onClose: () => setState(() => _firstWord = null),
              ),
            ),
          if (sel == null && _nothingFound)
            _aboveShutter(NothingFoundCard(onSample: _trySample)),
          if (sel == null && _waitingForMirage)
            CoachMark(
              key: const ValueKey('loading'),
              target: _shutterKey,
              haloed: false,
              text: 'Getting ready… a few seconds',
              sub: 'Your photo is kept. Its words appear by themselves.',
            ),
          if (tip != null) _tipMark(tip),
        ],
      ),
    );
  }

  /// The tip that shows now, if any.
  Tip? get _tip => tipFor(
    tipsDone: widget.settings.tipsDone,
    cameraOn: _camera != null,
    frozen: _frozen,
    busy: _scanning || _waitingForMirage,
    stickers: _labels.length,
    cardOpen: _selected != null,
  );

  bool get _nothingFound => nothingFound(
    frozen: _frozen,
    busy: _scanning || _waitingForMirage,
    scanned: _scanned,
    stickers: _labels.length,
  );

  /// The sticker tip 2 points at: the biggest object's, so it's easy to hit.
  int? get _tipSticker {
    if (_labels.isEmpty) return null;
    var best = 0;
    double area(int i) => _labels[i].box.width * _labels[i].box.height;
    for (var i = 1; i < _labels.length; i++) {
      if (area(i) > area(best)) best = i;
    }
    // Background things (a wall, a floor) make a poor first word; the
    // biggest object under half the photo is better when there is one.
    for (final i in [
      for (var i = 0; i < _labels.length; i++) i,
    ]..sort((a, b) => area(b).compareTo(area(a)))) {
      if (area(i) < 0.5) return i;
    }
    return best;
  }

  Widget _tipMark(Tip tip) {
    final (target, text, sub, n) = switch (tip) {
      Tip.shutter => (
        _shutterKey,
        'Point at something and tap the shutter',
        'Nomeo names what it sees in ${_language.english}.',
        1,
      ),
      Tip.sticker => (_stickerKey, 'Tap a word to hear it', null, 2),
      Tip.save => (_saveKey, 'Save it to keep it', null, 3),
    };
    return CoachMark(
      key: ValueKey(tip),
      target: tip == Tip.save ? _sheetKey : target,
      halo: target,
      circle: tip == Tip.shutter,
      text: text,
      sub: sub,
      step: 'Tip $n of 3',
      onSkip: _skipTips,
      width: tip == Tip.sticker ? 240 : 290,
    );
  }

  /// [child] just above the shutter row.
  Widget _aboveShutter(Widget child) => Positioned(
    left: 16,
    right: 16,
    bottom: MediaQuery.paddingOf(context).bottom + 120,
    child: child,
  );

  /// [child] just above the word card.
  Widget _aboveCard(Widget child) => Positioned(
    left: 16,
    right: 16,
    bottom: MediaQuery.paddingOf(context).bottom + _cardHeight + 12,
    child: child,
  );

  Widget _imageLayer() {
    final photo = _photo;
    if (photo != null) {
      return GestureDetector(
        onTap: _closeCard,
        child: Image.memory(photo, fit: BoxFit.cover, gaplessPlayback: true),
      );
    }
    if (_cameraOff) {
      return CameraOffPanel(onPickPhoto: _pickPhoto);
    }
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _cameraError ?? 'Starting camera…',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
        ),
      );
    }
    final preview = camera.value.previewSize!;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          // previewSize is landscape; the app is portrait.
          width: preview.height,
          height: preview.width,
          child: CameraPreview(camera),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // The one language for scans, speech and My words; set in
          // onboarding and changed here.
          GlassIconButton(
            tooltip: 'Language: ${_language.name}',
            icon: const Icon(Icons.translate),
            onPressed: _changeLanguage,
          ),
          const Spacer(),
          Badge(
            isLabelVisible: _wordsBadge,
            label: Text('${_store?.cards(_language.code).length ?? 0}'),
            offset: const Offset(-2, 2),
            child: GlassIconButton(
              tooltip: 'My words',
              icon: const Icon(Icons.collections_bookmark_outlined),
              onPressed: _store == null ? null : _openWords,
            ),
          ),
          if (_frozen) const SizedBox(width: 8),
          if (_frozen)
            GlassIconButton(
              tooltip: 'Back to camera',
              icon: const Icon(Icons.close),
              onPressed: _unfreeze,
            ),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black87],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The gallery sits right of the shutter; an empty slot on the
              // left keeps the shutter centred.
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox.square(dimension: _sideButtonSize),
                  const SizedBox(width: 32),
                  _shutter(),
                  const SizedBox(width: 32),
                  _galleryButton(),
                ],
              ),
              // The scan timings would distract from the tips; release
              // builds show only errors there.
              if (_tip == null && (!kReleaseMode || _hasError)) ...[
                const SizedBox(height: 12),
                _debugLine(),
              ] else
                const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  static const _sideButtonSize = 48.0;

  /// Picks a photo from the gallery instead of taking one.
  Widget _galleryButton() {
    return GlassIconButton(
      tooltip: 'Pick from gallery',
      size: _sideButtonSize,
      icon: const Icon(Icons.photo_library_outlined),
      onPressed: _scanning ? null : _pickPhoto,
    );
  }

  /// Takes a photo, or goes back to the live camera from a frozen one.
  /// With the camera off it starts it (Android asks first).
  void _onShutter() {
    if (_frozen) return _unfreeze();
    if (_cameraOff) {
      if (_cameraDenied) {
        System.openAppSettings();
      } else {
        _initCamera();
      }
      return;
    }
    _freeze();
  }

  Widget _shutter() {
    final off = _cameraOff && !_frozen;
    final waiting = _waitingForMirage;
    return GestureDetector(
      key: _shutterKey,
      onTap: _onShutter,
      child: Stack(
        children: [
          _shutterFace(off, waiting),
          // Mirage is still loading: an indefinite ring, as its load gives
          // no progress.
          if (waiting)
            SizedBox.square(
              dimension: 76,
              child: CircularProgressIndicator(
                strokeWidth: 4,
                color: Colors.white,
              ),
            ),
        ],
      ),
    );
  }

  Widget _shutterFace(bool off, bool waiting) {
    final Widget inner;
    if (waiting) {
      inner = const SizedBox.shrink();
    } else if (_scanning) {
      inner = const SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
      );
    } else if (off) {
      inner = const Icon(Icons.no_photography_outlined, color: Colors.white38);
    } else {
      inner = Icon(
        _frozen ? Icons.refresh : Icons.center_focus_strong,
        color: _frozen ? Colors.white : Colors.black87,
      );
    }
    return Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: off || waiting ? Colors.white38 : Colors.white,
          width: 4,
        ),
      ),
      padding: const EdgeInsets.all(5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: waiting
              ? Colors.white70
              : (_frozen || off ? Colors.white24 : Colors.white),
        ),
        child: Center(child: inner),
      ),
    );
  }

  bool get _hasError => (_scanError ?? _engineError ?? _cameraError) != null;

  /// "scan 143 ms (frame 12 + Mirage 131) · 6 objects", or the error.
  /// Tapping it opens the debug sheet.
  Widget _debugLine() {
    final error = _scanError ?? _engineError ?? _cameraError;
    final r = _last;
    String text;
    if (error != null) {
      text = error;
    } else if (r == null) {
      final engine = _engine;
      text = engine == null
          ? 'Loading Mirage…'
          : 'Mirage loaded in ${engine.loadMs} ms · tap the button to scan';
    } else {
      final found = r.scan.objects.length;
      text = 'scan ${r.totalMs} ms (frame ${r.convertMs} + Mirage ${r.modelMs})'
          ' · $found object${found == 1 ? '' : 's'}';
    }
    return GestureDetector(
      onTap: () => showDebugSheet(
        context,
        last: _last,
        error: error,
        options: _options,
        onOptions: (o) => setState(() => _options = o),
        onReplayOnboarding: widget.onReplayOnboarding,
      ),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: error != null ? Lume.errorOnDark : Colors.white70,
          fontSize: 12,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// The objects of a second scan of [jpeg] in [language] (English is
/// Mirage's default, so it sends none).
Future<List<Named>> secondScan(
  MirageEngine engine,
  Uint8List jpeg,
  String language,
) async {
  final r = await engine.describeJpeg(
    jpeg,
    options: secondScanOptions,
    language: language == 'en' ? null : language,
  );
  return [
    for (final o in r.scan.objects)
      (
        name: o.name,
        box: (
          left: o.box.left,
          top: o.box.top,
          right: o.box.right,
          bottom: o.box.bottom,
        ),
      ),
  ];
}
