import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../languages.dart';
import '../speech.dart';
import '../words/word_store.dart';
import 'cut_out.dart';
import 'object_in_photo.dart';
import 'theme.dart';
import 'word_sheet.dart';

/// Words in one review session.
const int kSessionWords = 10;

/// What the bottom of the screen shows.
enum _Step { question, answer, wrong, change }

/// Reviews up to [kSessionWords] due words, each in the photo it was saved
/// from: recall the word, see and hear it, say whether you knew it.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.store,
    required this.language,
    required this.mainCode,
    required this.speech,
  });

  final WordStore store;
  final Language language;

  /// The language the person speaks; other translations name theirs.
  final String mainCode;
  final Speech speech;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late List<WordCard> _words;
  late int _at;
  late int _known;
  late List<WordCard> _missed;

  _Step _step = _Step.question;

  /// The word's photo turned out to be no picture: show its cut-out.
  bool _noPhoto = false;

  /// An answer is being stored; taps wait.
  bool _busy = false;
  bool _failed = false;

  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _stopSpeech();
    _name.dispose();
    super.dispose();
  }

  void _start() {
    _words = widget.store
        .due(widget.language.code)
        .take(kSessionWords)
        .toList();
    _at = 0;
    _known = 0;
    _missed = [];
  }

  /// As stored now: a word changed into this one brought its pictures.
  WordCard get _word => widget.store.current(_words[_at]) ?? _words[_at];

  // Without a voice the review goes on in silence.
  void _say(String word) => widget.speech
      .say(word, widget.language)
      .catchError((Object e) => debugPrint('NOMEO could not speak: $e'));

  void _stopSpeech() => widget.speech
      .stop()
      .catchError((Object e) => debugPrint('NOMEO could not stop: $e'));

  void _show() {
    if (_step != _Step.question) return;
    setState(() => _step = _Step.answer);
    _say(_word.name);
  }

  void _go(_Step step) => setState(() {
    _step = step;
    _failed = false;
  });

  /// Stores an answer, then shows the next word. When that fails the word
  /// stays, as nothing changed.
  Future<void> _store(Future<void> Function() write, {VoidCallback? then}) async {
    if (_busy) return;
    _busy = true;
    try {
      await write();
    } catch (e) {
      debugPrint('NOMEO could not store the review: $e');
      _busy = false;
      if (mounted) setState(() => _failed = true);
      return;
    }
    _busy = false;
    if (!mounted) return;
    _stopSpeech();
    setState(() {
      then?.call();
      _at++;
      // Words that were changed into one of the others are gone.
      while (_at < _words.length && widget.store.current(_words[_at]) == null) {
        _at++;
      }
      _step = _Step.question;
      _noPhoto = false;
      _failed = false;
    });
  }

  void _rate(bool knew) {
    final word = _word;
    _store(
      () => widget.store.review(word, knew: knew),
      then: () => knew ? _known++ : _missed.add(word),
    );
  }

  void _change() {
    _name.value = TextEditingValue(
      text: _word.name,
      selection: TextSelection(
        baseOffset: 0,
        extentOffset: _word.name.length,
      ),
    );
    _go(_Step.change);
  }

  bool get _canSave {
    final name = _name.text.trim();
    return name.isNotEmpty && name != _word.name;
  }

  void _saveChange() {
    if (!_canSave) return;
    final name = _name.text;
    _store(() => widget.store.rename(_word, name));
  }

  @override
  Widget build(BuildContext context) {
    final paper = _at >= _words.length;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: paper || _photo == null
          ? SystemUiOverlayStyle.dark
          : SystemUiOverlayStyle.light,
      child: paper ? _end() : _review(),
    );
  }

  WordInPhoto? get _photo => _noPhoto ? null : widget.store.inPhoto(_word);

  // --- One word -----------------------------------------------------------

  Widget _review() {
    final store = widget.store, word = _word, photo = _photo;
    final shown = _step != _Step.question;
    final top = MediaQuery.paddingOf(context).top + 64;
    return PopScope(
      // Back leaves "Wrong word?" first.
      canPop: _step == _Step.question || _step == _Step.answer,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _go(_Step.answer);
      },
      child: Scaffold(
        backgroundColor: photo == null ? Lume.paper : Colors.black,
        // The sheet stands on the keyboard by itself; the photo stays.
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            CustomMultiChildLayout(
              delegate: _PanelOverPhoto(top),
              children: [
                LayoutId(
                  id: _Part.photo,
                  child: LayoutBuilder(
                    builder: (context, c) {
                      // What _PanelOverPhoto leaves free.
                      final bottom = c.maxHeight - c.minHeight;
                      return Semantics(
                        container: true,
                        excludeSemantics: true,
                        label: shown
                            ? 'Your photo: ${word.name}'
                            : 'Your photo, with the thing to name lit up',
                        child: SizedBox(
                          height: c.maxHeight,
                          child: photo == null
                              ? _cutOut(top, bottom)
                              : ObjectInPhoto(
                                  key: ValueKey((_at, photo.scene.file)),
                                  file: store.file(photo.scene.file),
                                  object: photo.object,
                                  sticker: shown ? word.name : '?',
                                  top: top,
                                  bottom: bottom,
                                  onTap: _show,
                                  onUnreadable: () =>
                                      setState(() => _noPhoto = true),
                                ),
                        ),
                      );
                    },
                  ),
                ),
                LayoutId(
                  id: _Part.panel,
                  child: _Settling(
                    key: ValueKey((_at, _step)),
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      child: switch (_step) {
                        _Step.question => _question(onPaper: photo == null),
                        _Step.answer => _answer(photo?.picture),
                        _Step.wrong => _wrong(photo?.picture),
                        _Step.change => _changeWord(),
                      },
                    ),
                  ),
                ),
              ],
            ),
            SafeArea(
              child: Align(alignment: Alignment.topCenter, child: _topBar()),
            ),
          ],
        ),
      ),
    );
  }

  /// Without its photo: the cut-out on a white mount.
  Widget _cutOut(double top, double bottom) => Padding(
    padding: EdgeInsets.fromLTRB(24, top + 8, 24, bottom + 24),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Lume.sheetRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: CutOut(
          store: widget.store,
          picture: widget.store.cutout(_word),
        ),
      ),
    ),
  );

  Widget _topBar() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      children: [
        GlassIconButton(
          tooltip: 'Stop',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        Expanded(
          child: Center(
            heightFactor: 1,
            child: Glass(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                child: Text(
                  '${_at + 1} of ${_words.length}',
                  maxLines: 1,
                  // The bar keeps its height, as the photo starts below it.
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.4),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
        // As wide as the close button, so the count is centred.
        const SizedBox(width: 48),
      ],
    ),
  );

  Widget _question({required bool onPaper}) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onPaper) ...[
            Text(
              'What is this in ${widget.language.english}?',
              textAlign: TextAlign.center,
              style: _title,
            ),
            const SizedBox(height: 20),
          ],
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: onPaper ? Lume.ink : Lume.paper,
              foregroundColor: onPaper ? Lume.paper : Lume.ink,
              minimumSize: const Size.fromHeight(64),
            ),
            onPressed: _show,
            child: const Text('Show the word'),
          ),
        ],
      ),
    ),
  );

  Widget _answer(WordPicture? picture) => PaperSheet(
    bottom: 8,
    children: [
      WordHeading(
        name: _word.name,
        onSpeak: () => _say(_word.name),
        below: _translation(picture),
      ),
      const SizedBox(height: 20),
      if (_failed) _failure(),
      _SideBySide(
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(64),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: () => _rate(false),
          icon: const Icon(Icons.replay, size: 22),
          label: const Text('Missed it'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(64),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: () => _rate(true),
          icon: const Icon(Icons.check, size: 22),
          label: const Text('Knew it'),
        ),
      ),
      Center(
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: Lume.graphite,
            minimumSize: const Size(0, 48),
          ),
          onPressed: () => _go(_Step.wrong),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Wrong word?'),
        ),
      ),
    ],
  );

  /// What the word means, best in [picture]: one word can be two things
  /// (Decke: ceiling, blanket). In another language than the person's it says
  /// which, and offers "Look up" too.
  Widget _translation(WordPicture? picture) {
    final known = [?picture?.translation, ?_word.translation];
    final own = known.where((t) => t.language == widget.mainCode).firstOrNull;
    final t = own ?? known.firstOrNull;
    final language = languages
        .where((l) => l.code == t?.language)
        .firstOrNull
        ?.english;
    return TranslationLine(
      own?.text ?? (t == null ? null : '${t.text} · ${language ?? t.language}'),
      onLookUp: own == null ? () => lookUp(_word.name, widget.language) : null,
    );
  }

  Widget _wrong(WordPicture? picture) => PaperSheet(
    bottom: 8,
    children: [
      Row(
        children: [
          Container(
            width: 64,
            height: 64,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Lume.line),
            ),
            child: CutOut(
              store: widget.store,
              picture: picture ?? widget.store.cutout(_word),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(child: Text('“${_word.name}” isn’t right?', style: _title)),
        ],
      ),
      const SizedBox(height: 20),
      if (_failed) _failure(),
      FilledButton.icon(
        onPressed: _change,
        icon: const Icon(Icons.edit_outlined, size: 20),
        label: const Text('Change the word'),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => _store(() => widget.store.delete(_word)),
        icon: const Icon(Icons.delete_outline, size: 20),
        label: const Text('Delete it from My words'),
      ),
      const SizedBox(height: 4),
      TextButton(
        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: () => _go(_Step.answer),
        child: const Text('Keep it'),
      ),
    ],
  );

  Widget _changeWord() {
    final question = 'What is it in ${widget.language.english}?';
    OutlineInputBorder border(double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Lume.radius),
      borderSide: BorderSide(color: Lume.ink, width: width),
    );
    return PaperSheet(
      bottom: 16,
      children: [
        ExcludeSemantics(child: Text(question, style: _title)),
        const SizedBox(height: 14),
        Semantics(
          label: question,
          child: TextField(
            controller: _name,
            autofocus: true,
            // The phone corrects towards its own language, not this one.
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _saveChange(),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.all(16),
              enabledBorder: border(1.5),
              focusedBorder: border(2),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (_failed) _failure(),
        ListenableBuilder(
          listenable: _name,
          builder: (_, _) => FilledButton(
            onPressed: _canSave ? _saveChange : null,
            child: const Text('Save'),
          ),
        ),
      ],
    );
  }

  Widget _failure() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      liveRegion: true,
      child: const Text(
        'That couldn’t be stored. Is the phone’s storage full?',
        style: TextStyle(color: Lume.error, fontSize: 16, height: 1.35),
      ),
    ),
  );

  // --- The end ------------------------------------------------------------

  Widget _end() {
    final rated = _known + _missed.length, missed = _missed.length;
    final waiting = widget.store.due(widget.language.code).length;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 48, bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        // All were changed or deleted.
                        rated == 0
                            ? 'Done for now'
                            : 'You knew $_known of $rated',
                        style: const TextStyle(
                          color: Lume.ink,
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ),
                    if (missed > 0) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                        child: Text(
                          missed == 1
                              ? '1 comes back tomorrow'
                              : '$missed come back tomorrow',
                          style: const TextStyle(
                            color: Lume.ink,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 292,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          itemCount: missed,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (_, i) => _missedWord(_missed[i]),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            _Settling(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Done'),
                    ),
                    if (waiting > 0) ...[
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => setState(_start),
                        child: Text(
                          'Review ${math.min(waiting, kSessionWords)} more',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        waiting == 1
                            ? '1 word is still waiting'
                            : '$waiting words are still waiting',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Lume.graphite,
                          fontSize: 16,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _missedWord(WordCard word) => ClipRRect(
    borderRadius: BorderRadius.circular(Lume.radius),
    child: SizedBox(
      width: 200,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            label: word.name,
            excludeSemantics: true,
            child: SmallPhoto(
              store: widget.store,
              card: word,
              sticker: word.name,
              onTap: () => _say(word.name),
            ),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: GlassIconButton(
                tooltip: 'Say ${word.name}',
                icon: const Icon(Icons.volume_up_rounded),
                onPressed: () => _say(word.name),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  static const _title = TextStyle(
    color: Lume.ink,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
}

enum _Part { photo, panel }

/// The photo over the whole screen and the panel at its bottom, as tall as it
/// needs. The photo gets the height left above the panel as its minimum, so
/// it can keep the object in view.
class _PanelOverPhoto extends MultiChildLayoutDelegate {
  _PanelOverPhoto(this.top);

  /// Height of the bar the panel stays below.
  final double top;

  @override
  void performLayout(Size size) {
    final panel = layoutChild(
      _Part.panel,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        maxHeight: math.max(0, size.height - top),
      ),
    );
    final free = size.height - panel.height;
    positionChild(_Part.panel, Offset(0, free));
    layoutChild(
      _Part.photo,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        minHeight: free,
        maxHeight: size.height,
      ),
    );
  }

  @override
  bool shouldRelayout(_PanelOverPhoto old) => old.top != top;
}

/// Fades [child] in and ignores taps until it is there: the next buttons
/// appear about where the last one was, so a double tap would press both.
class _Settling extends StatefulWidget {
  const _Settling({super.key, required this.child});

  final Widget child;

  @override
  State<_Settling> createState() => _SettlingState();
}

class _SettlingState extends State<_Settling> {
  bool _settled = false;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeOutCubic,
    onEnd: () => setState(() => _settled = true),
    builder: (_, t, child) => Opacity(opacity: t, child: child),
    child: AbsorbPointer(absorbing: !_settled, child: widget.child),
  );
}

/// Two buttons of one size next to each other, or with large text, where
/// their labels wouldn't fit, on top of each other.
class _SideBySide extends StatelessWidget {
  const _SideBySide(this.first, this.second);

  final Widget first, second;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(17) > 24) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: 12), second],
      );
    }
    return Row(
      children: [
        Expanded(child: first),
        const SizedBox(width: 12),
        Expanded(child: second),
      ],
    );
  }
}
