import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../glossary.dart' show wiktionaryUrl;
import '../languages.dart';
import 'theme.dart';

/// Opens [word] on Wiktionary, in the browser (online, only on press).
void lookUp(String word, Language language) {
  launchUrl(
    wiktionaryUrl(word, language.english),
    mode: LaunchMode.externalApplication,
  ).catchError((Object e) {
    debugPrint('NOMEO could not open Wiktionary: $e');
    return false;
  });
}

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

  /// Shown in graphite under the word. Null while it is worked out, or when
  /// there is none.
  final String? translation;

  /// The translation is still being worked out (the second scan runs): the
  /// line shows a quiet placeholder instead.
  final bool translating;

  /// Opens the word on Wiktionary: a "Look up" button in the translation's
  /// place, offered when there is none.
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
    const muted = Lume.graphite, line = Lume.line;
    return GestureDetector(
      onVerticalDragUpdate: (d) =>
          setState(() => _drag = (_drag + d.delta.dy).clamp(0, 400)),
      onVerticalDragEnd: _dragEnd,
      child: AnimatedContainer(
        key: widget.measureKey,
        duration: Duration(milliseconds: _drag == 0 ? 150 : 0),
        transform: Matrix4.translationValues(0, _drag, 0),
        child: PaperSheet(
          bottom: 24,
          children: [
            WordHeading(
              name: widget.name,
              onSpeak: widget.onSpeak,
              below: widget.translating
                  ? const _Translating()
                  : translation != null || widget.onLookUp != null
                  ? TranslationLine(translation, onLookUp: widget.onLookUp)
                  : null,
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
    );
  }
}

/// The paper sheet at the bottom of a photo: a handle, then [children], with
/// [bottom] free under them. Scrolls when it has less room than it needs.
class PaperSheet extends StatelessWidget {
  const PaperSheet({super.key, required this.bottom, required this.children});

  final double bottom;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Lume.paper,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(Lume.sheetRadius),
      ),
      boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 24)],
    ),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        primary: false,
        padding: EdgeInsets.fromLTRB(24, 8, 24, bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Lume.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// A word in large type with its speaker; [below] it, what it means.
class WordHeading extends StatelessWidget {
  const WordHeading({
    super.key,
    required this.name,
    required this.onSpeak,
    this.below,
  });

  final String name;
  final VoidCallback onSpeak;
  final Widget? below;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: GestureDetector(
          onTap: onSpeak,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A long compound shrinks to one line.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  name,
                  maxLines: 1,
                  style: const TextStyle(
                    color: Lume.ink,
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
              if (below case final below?) ...[
                const SizedBox(height: 2),
                below,
              ],
            ],
          ),
        ),
      ),
      const SizedBox(width: 12),
      IconButton.outlined(
        tooltip: 'Say it',
        style: IconButton.styleFrom(
          foregroundColor: Lume.ink,
          side: const BorderSide(color: Lume.ink, width: 1.5),
          minimumSize: const Size.square(52),
        ),
        onPressed: onSpeak,
        icon: const Icon(Icons.volume_up_rounded),
      ),
    ],
  );
}

/// The word's meaning in graphite, or "Look up" when offered.
class TranslationLine extends StatelessWidget {
  const TranslationLine(this.translation, {super.key, this.onLookUp});

  final String? translation;
  final VoidCallback? onLookUp;

  @override
  Widget build(BuildContext context) {
    final t = translation;
    final lookUp = onLookUp;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        if (t != null)
          Text(
            t,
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
