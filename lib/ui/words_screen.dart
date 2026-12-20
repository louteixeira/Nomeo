import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../languages.dart';
import '../speech.dart';
import '../words/word_store.dart';
import 'theme.dart';

/// "My words": the saved words in one language, as a grid of cut-outs.
class WordsScreen extends StatefulWidget {
  const WordsScreen({
    super.key,
    required this.store,
    required this.language,
    required this.speech,
  });

  final WordStore store;
  final Language language;
  final Speech speech;

  @override
  State<WordsScreen> createState() => _WordsScreenState();
}

class _WordsScreenState extends State<WordsScreen> {
  Future<void> _open(WordCard card) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WordScreen(
          store: widget.store,
          card: card,
          language: widget.language,
          speech: widget.speech,
        ),
      ),
    );
    if (deleted == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.store.cards(widget.language.code);
    final n = cards.length;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        toolbarHeight: 72,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'My words',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
            ),
            Text(
              '$n ${n == 1 ? 'word' : 'words'} · ${widget.language.name}',
              style: const TextStyle(
                color: Lume.graphite,
                fontSize: 15,
                fontWeight: FontWeight.w500,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
      body: cards.isEmpty
          ? _Empty(language: widget.language)
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                mainAxisSpacing: 16,
                crossAxisSpacing: 12,
                childAspectRatio: 0.86,
              ),
              itemCount: cards.length,
              itemBuilder: (_, i) => _Tile(
                card: cards[i],
                store: widget.store,
                onTap: () => _open(cards[i]),
              ),
            ),
    );
  }
}

/// No words yet in this language: what to do, and the way back to it.
class _Empty extends StatelessWidget {
  const _Empty({required this.language});

  final Language language;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.collections_bookmark_outlined,
              size: 48,
              color: Lume.ink,
            ),
            const SizedBox(height: 20),
            const Text(
              'No words yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Lume.ink,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Take a photo, tap a word and save it. It shows up here with its picture.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Lume.graphite,
                fontSize: 16,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Back to the camera'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A saved word: its cut-out on a white mount, the word under it.
class _Tile extends StatelessWidget {
  const _Tile({required this.card, required this.store, required this.onTap});

  final WordCard card;
  final WordStore store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Lume.radius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(Lume.radius),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: _Picture(store: store, card: card, index: 0),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                card.name,
                maxLines: 1,
                style: const TextStyle(
                  color: Lume.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One cut-out, or a quiet placeholder if the word has none.
class _Picture extends StatelessWidget {
  const _Picture({
    required this.store,
    required this.card,
    required this.index,
  });

  final WordStore store;
  final WordCard card;
  final int index;

  @override
  Widget build(BuildContext context) {
    if (index >= card.pictures.length) {
      return Icon(
        Icons.image_not_supported_outlined,
        color: Theme.of(context).colorScheme.outline,
      );
    }
    Widget image({Color? tint}) => Image.file(
      store.file(card.pictures[index].file),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      color: tint,
      colorBlendMode: tint == null ? null : BlendMode.srcIn,
      errorBuilder: (context, _, _) => tint != null
          ? const SizedBox.shrink()
          : Icon(
              Icons.broken_image_outlined,
              color: Theme.of(context).colorScheme.outline,
            ),
    );
    // A soft shadow the shape of the cut-out, so it sits on the paper like
    // a sticker, and white things (a wall) don't vanish into it.
    return Stack(
      fit: StackFit.expand,
      children: [
        Transform.translate(
          offset: const Offset(0, 2),
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
            child: image(tint: const Color(0x47000000)),
          ),
        ),
        image(),
      ],
    );
  }
}

/// One saved word: its cut-outs (swipe between photos), the word, a
/// speaker and delete.
class WordScreen extends StatefulWidget {
  const WordScreen({
    super.key,
    required this.store,
    required this.card,
    required this.language,
    required this.speech,
  });

  final WordStore store;
  final WordCard card;
  final Language language;
  final Speech speech;

  @override
  State<WordScreen> createState() => _WordScreenState();
}

class _WordScreenState extends State<WordScreen> {
  int _page = 0;

  @override
  void initState() {
    super.initState();
    widget.speech.say(widget.card.name, widget.language);
  }

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _DeleteDialog(card: widget.card, store: widget.store),
    );
    if (sure != true) return;
    try {
      await widget.store.delete(widget.card);
    } catch (e) {
      debugPrint('NOMEO could not delete word: $e');
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final pictures = card.pictures;
    final details = pictures.isEmpty
        ? const <String>[]
        : pictures[_page].details;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: pictures.length <= 1
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: _Picture(
                        store: widget.store,
                        card: card,
                        index: 0,
                      ),
                    )
                  : PageView.builder(
                      itemCount: pictures.length,
                      onPageChanged: (p) => setState(() => _page = p),
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.all(24),
                        child: _Picture(
                          store: widget.store,
                          card: card,
                          index: i,
                        ),
                      ),
                    ),
            ),
            if (pictures.length > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < pictures.length; i++)
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == _page ? Lume.ink : scheme.outline,
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 16),
            Text(
              card.name,
              style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w700),
            ),
            if (details.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final d in details)
                      Chip(
                        label: Text(d),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: Colors.transparent,
                        side: const BorderSide(color: Lume.line),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        labelStyle: const TextStyle(color: Lume.graphite),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            IconButton.outlined(
              iconSize: 30,
              style: IconButton.styleFrom(
                foregroundColor: Lume.ink,
                side: const BorderSide(color: Lume.ink, width: 1.5),
                minimumSize: const Size.square(64),
              ),
              tooltip: 'Say it',
              icon: const Icon(Icons.volume_up),
              onPressed: () => widget.speech.say(card.name, widget.language),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

/// "Delete Katze?": the word's cut-out and name, what goes with it, and two
/// labelled buttons, so nobody has to guess what ✕ and the bin mean.
class _DeleteDialog extends StatelessWidget {
  const _DeleteDialog({required this.card, required this.store});

  final WordCard card;
  final WordStore store;

  @override
  Widget build(BuildContext context) {
    final n = card.pictures.length;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  child: _Picture(store: store, card: card, index: 0),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Delete '),
                        TextSpan(
                          text: card.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const TextSpan(text: '?'),
                      ],
                    ),
                    style: const TextStyle(
                      color: Lume.ink,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              n > 1
                  ? 'It leaves My words with its $n pictures. You can save it again from any photo.'
                  : 'It leaves My words with its picture. You can save it again from any photo.',
              style: const TextStyle(
                color: Lume.graphite,
                fontSize: 16,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Keep'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    icon: const Icon(Icons.delete_outline, size: 20),
                    label: const Text('Delete'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
