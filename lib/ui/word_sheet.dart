import 'package:material_ui/material_ui.dart';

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
  });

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

  /// Colours for content on the white card, from the app's seed in light
  /// mode (the app's dark-mode primary is too pale on white).
  static final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF10B981));

  @override
  State<WordSheet> createState() => _WordSheetState();
}

class _WordSheetState extends State<WordSheet> {
  static const _ink = Color(0xFF111827), _muted = Color(0xFF6B7280);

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
    final scheme = WordSheet.scheme;
    final translation = widget.translation;
    return GestureDetector(
      onVerticalDragUpdate: (d) =>
          setState(() => _drag = (_drag + d.delta.dy).clamp(0, 400)),
      onVerticalDragEnd: _dragEnd,
      child: AnimatedContainer(
        key: widget.measureKey,
        duration: Duration(milliseconds: _drag == 0 ? 150 : 0),
        transform: Matrix4.translationValues(0, _drag, 0),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 24)],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1D5DB),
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
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                            if (translation != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                translation,
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 17,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton.filledTonal(
                      tooltip: 'Say it',
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.primaryContainer,
                        foregroundColor: scheme.onPrimaryContainer,
                        minimumSize: const Size.square(48),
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
                    children: [for (final d in widget.details) _Tag(d)],
                  ),
                ],
                const SizedBox(height: 18),
                Padding(
                  key: widget.saveKey,
                  padding: const EdgeInsets.only(right: 4),
                  child: _SaveButton(saved: widget.saved, onPressed: widget.onSave),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One detail word as a quiet grey tag.
class _Tag extends StatelessWidget {
  const _Tag(this.word);

  final String word;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          word,
          style: const TextStyle(
            color: Color(0xFF374151),
            fontSize: 15,
            fontWeight: FontWeight.w500,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

/// Full-width "Save word"; pale "Saved to My words" once saved. Saving again
/// only adds this photo's picture (up to the limit).
class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.saved, required this.onPressed});

  final bool saved;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = WordSheet.scheme;
    final label = Theme.of(context).textTheme.labelLarge!.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    );
    const size = Size.fromHeight(52);
    if (saved) {
      return FilledButton.tonalIcon(
        style: FilledButton.styleFrom(
          minimumSize: size,
          backgroundColor: scheme.primaryContainer.withValues(alpha: 0.6),
          foregroundColor: scheme.onPrimaryContainer,
          textStyle: label,
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.bookmark_added, size: 22),
        label: const Text('Saved to My words'),
      );
    }
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: size,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        textStyle: label,
      ),
      onPressed: onPressed,
      icon: const Icon(Icons.bookmark_add_outlined, size: 22),
      label: const Text('Save word'),
    );
  }
}
