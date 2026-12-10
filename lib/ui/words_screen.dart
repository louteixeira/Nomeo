import 'package:material_ui/material_ui.dart';

import '../languages.dart';
import '../speech.dart';
import '../words/word_store.dart';

/// Saved words in one language, as a grid of cut-outs. Icons only: the
/// only text is the target-language words themselves.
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
    final deleted = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => WordScreen(
          store: widget.store, card: card, language: widget.language,
          speech: widget.speech),
    ));
    if (deleted == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.store.cards(widget.language.code);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.language.name),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: Text('${cards.length}')),
          ),
        ],
      ),
      body: cards.isEmpty
          ? Center(
              child: Icon(Icons.collections_bookmark_outlined,
                  size: 64, color: Theme.of(context).colorScheme.outline),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 140,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.8,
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

class _Tile extends StatelessWidget {
  const _Tile({required this.card, required this.store, required this.onTap});

  final WordCard card;
  final WordStore store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: _Picture(store: store, card: card, index: 0),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
              child: Text(
                card.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One cut-out, or a quiet placeholder if the word has none.
class _Picture extends StatelessWidget {
  const _Picture({required this.store, required this.card, required this.index});

  final WordStore store;
  final WordCard card;
  final int index;

  @override
  Widget build(BuildContext context) {
    if (index >= card.pictures.length) {
      return Icon(Icons.image_not_supported_outlined,
          color: Theme.of(context).colorScheme.outline);
    }
    return Image.file(
      store.file(card.pictures[index].file),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, _, _) => Icon(Icons.broken_image_outlined,
          color: Theme.of(context).colorScheme.outline),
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
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        content: Text(widget.card.name, textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          IconButton(
            tooltip: 'Keep',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context, false),
          ),
          IconButton.filled(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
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
    final details =
        pictures.isEmpty ? const <String>[] : pictures[_page].details;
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
                      child: _Picture(store: widget.store, card: card, index: 0),
                    )
                  : PageView.builder(
                      itemCount: pictures.length,
                      onPageChanged: (p) => setState(() => _page = p),
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.all(24),
                        child:
                            _Picture(store: widget.store, card: card, index: i),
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
                        color: i == _page ? scheme.primary : scheme.outline,
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 16),
            Text(card.name, style: Theme.of(context).textTheme.displaySmall),
            if (details.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final d in details)
                      Chip(label: Text(d), visualDensity: VisualDensity.compact),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            IconButton.filled(
              iconSize: 32,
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
