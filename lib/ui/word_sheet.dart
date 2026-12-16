import 'package:material_ui/material_ui.dart';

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
    this.details = const [],
    this.saveKey,
    this.measureKey,
    this.dark = false,
  });

  /// Prototype: the card in ink instead of paper (design/monochrome).
  final bool dark;

  /// Put on the save button and the card, so a tip can point at them.
  final GlobalKey? saveKey, measureKey;

  final String name;

  /// Shown muted under the word once translations exist; nothing until then.
  final String? translation;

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
    final dark = widget.dark;
    final fg = dark ? Colors.white : Lume.ink;
    final muted = dark ? Lume.dim : Lume.graphite;
    final line = dark ? Colors.white24 : Lume.line;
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
            color: dark ? const Color(0xFF161616) : Lume.paper,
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
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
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
                              if (translation != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  translation,
                                  style: TextStyle(
                                    color: muted,
                                    fontSize: 18,
                                    height: 1.25,
                                  ),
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
                      dark: dark,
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
  const _SaveButton({
    required this.saved,
    required this.onPressed,
    this.dark = false,
  });

  final bool saved, dark;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : Lume.ink;
    const size = Size.fromHeight(52);
    if (saved) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: size,
          foregroundColor: fg,
          side: BorderSide(color: fg, width: 1.5),
        ),
        onPressed: onPressed,
        icon: SavedDot(size: 10, color: Lume.accent ?? fg),
        label: const Text('Saved to My words'),
      );
    }
    return FilledButton.icon(
      style: dark
          ? FilledButton.styleFrom(
              minimumSize: size,
              backgroundColor: Lume.paper,
              foregroundColor: Lume.ink,
            )
          : FilledButton.styleFrom(minimumSize: size),
      onPressed: onPressed,
      icon: const Icon(Icons.bookmark_add_outlined, size: 22),
      label: const Text('Save word'),
    );
  }
}
