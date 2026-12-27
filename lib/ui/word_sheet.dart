import 'package:material_ui/material_ui.dart';

import '../glossary.dart';
import 'theme.dart';

/// The card at the bottom of the frozen photo for the tapped sticker: the
/// word, a speaker, its details and the one button that saves it.
/// Swiping it down calls [onClose].
class WordSheet extends StatefulWidget {
  const WordSheet({
    super.key,
    required this.name,
    required this.onSpeak,
    required this.onClose,
    this.onSave,
    this.saved = false,
    this.translation,
    this.translating = false,
    this.onLookUp,
    this.details = const [],
    this.saveKey,
    this.measureKey,
  });

  /// Put on the save button and the card, so a tip can point at them.
  final GlobalKey? saveKey, measureKey;

  final String name;

  /// Shown in graphite under the word; an English stand-in carries a small
  /// "EN" tag. Nothing while the glossary loads.
  final Translation? translation;

  /// The translation is still being worked out (the second scan runs): the
  /// line shows a quiet placeholder instead.
  final bool translating;

  /// Opens the word on Wiktionary: a "Look up" button on the translation
  /// line, offered when the glossary has no word in the main language.
  final VoidCallback? onLookUp;

  /// Mirage's description words and the position (`gefleckt`, `links`).
  final List<String> details;

  /// The word is in the deck: the button turns into "Saved to My words".
  final bool saved;

  final VoidCallback onSpeak;

  /// Null while the deck is not open yet (the button shows disabled).
  final VoidCallback? onSave;
  final VoidCallback onClose;

  @override
  State<WordSheet> createState() => _WordSheetState();
}

class _WordSheetState extends State<WordSheet> {
  /// How far the card has been dragged down.
  double _drag = 0;

  void _dragEnd(DragEndDetails d) {
    if (_drag > 60 || (d.primaryVelocity ?? 0) > 600) {
      widget.onClose();
    } else {
      setState(() => _drag = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final translation = widget.translation;
    const fg = Lume.ink, muted = Lume.graphite, line = Lume.line;
    return GestureDetector(
      onVerticalDragUpdate: (d) =>
          setState(() => _drag = (_drag + d.delta.dy).clamp(0, 400)),
      onVerticalDragEnd: _dragEnd,
      child: AnimatedContainer(
        key: widget.measureKey,
        duration: Duration(milliseconds: _drag == 0 ? 150 : 0),
        transform: Matrix4.translationValues(0, _drag, 0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Lume.paper,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(Lume.sheetRadius),
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x40000000), blurRadius: 24),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: widget.onSpeak,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // A long compound shrinks to one line.
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  widget.name,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: fg,
                                    fontSize: 34,
                                    fontWeight: FontWeight.w700,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                              if (widget.translating) ...[
                                const SizedBox(height: 2),
                                const _Translating(),
                              ] else if (translation != null ||
                                  widget.onLookUp != null) ...[
                                const SizedBox(height: 2),
                                _TranslationLine(
                                  translation,
                                  onLookUp: widget.onLookUp,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton.outlined(
                        tooltip: 'Say it',
                        style: IconButton.styleFrom(
                          foregroundColor: fg,
                          side: BorderSide(color: fg, width: 1.5),
                          minimumSize: const Size.square(52),
                        ),
                        onPressed: widget.onSpeak,
                        icon: const Icon(Icons.volume_up_rounded),
                      ),
                    ],
                  ),
                  if (widget.details.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final d in widget.details)
                          _Tag(d, color: muted, line: line),
                      ],
                    ),
                  ],
                  const SizedBox(height: 22),
                  Padding(
                    key: widget.saveKey,
                    padding: EdgeInsets.zero,
                    child: _SaveButton(
                      saved: widget.saved,
                      onPressed: widget.onSave,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The word's meaning in graphite: "≈ rouleau" when only part of the name was
/// found, an "EN" tag when only the English is known, and "Look up" when
/// offered.
class _TranslationLine extends StatelessWidget {
  const _TranslationLine(this.translation, {this.onLookUp});

  final Translation? translation;
  final VoidCallback? onLookUp;

  @override
  Widget build(BuildContext context) {
    final t = translation;
    final lookUp = onLookUp;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        if (t != null && t.english) const _EnTag(),
        if (t != null)
          Text(
            t.partial ? '≈ ${t.text}' : t.text,
            style: const TextStyle(
              color: Lume.graphite,
              fontSize: 18,
              height: 1.25,
            ),
          ),
        if (lookUp != null)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Lume.ink,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontFamily: Lume.font,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: lookUp,
            child: const Text('Look up'),
          ),
      ],
    );
  }
}

/// The translation line while the second scan runs: a soft hairline bar
/// where the word will be, at the line's height, so the card doesn't jump.
class _Translating extends StatelessWidget {
  const _Translating();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Translating',
    child: SizedBox(
      height: 22.5,
      child: Align(
        alignment: Alignment.centerLeft,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: const SizedBox(
            width: 96,
            height: 6,
            child: LinearProgressIndicator(
              backgroundColor: Lume.line,
              color: Lume.graphite,
            ),
          ),
        ),
      ),
    ),
  );
}

/// "EN": the meaning shown is English, not the reader's language.
class _EnTag extends StatelessWidget {
  const _EnTag();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: Lume.ink,
      borderRadius: BorderRadius.circular(4),
    ),
    child: const Text(
      'EN',
      semanticsLabel: 'In English',
      style: TextStyle(
        color: Lume.paper,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        height: 1.3,
      ),
    ),
  );
}

/// One detail word as a quiet outlined tag.
class _Tag extends StatelessWidget {
  const _Tag(this.word, {required this.color, required this.line});

  final String word;
  final Color color, line;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          word,
          style: TextStyle(color: color, fontSize: 15, height: 1.2),
        ),
      ),
    );
  }
}

/// Full-width "Save word" in the primary style; once saved, the secondary
/// (outlined) "Saved to My words". Saving again only adds this photo's
/// picture (up to the limit).
class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.saved, required this.onPressed});

  final bool saved;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    const size = Size.fromHeight(52);
    if (saved) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: size),
        onPressed: onPressed,
        icon: const SavedDot(size: 10),
        label: const Text('Saved to My words'),
      );
    }
    return FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: size),
      onPressed: onPressed,
      icon: const Icon(Icons.bookmark_add_outlined, size: 22),
      label: const Text('Save word'),
    );
  }
}
