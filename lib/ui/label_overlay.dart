import 'package:material_ui/material_ui.dart';

import '../engine/anchor.dart';
import '../engine/mirage_result.dart';

/// Maps normalised image coordinates onto a widget showing that image with
/// BoxFit.cover (centred, cropped on the long side).
class CoverMapping {
  CoverMapping(Size image, this.view) {
    final scale = (view.width / image.width) > (view.height / image.height)
        ? view.width / image.width
        : view.height / image.height;
    shown = Size(image.width * scale, image.height * scale);
    offset = Offset((view.width - shown.width) / 2, (view.height - shown.height) / 2);
  }

  final Size view;
  late final Size shown;
  late final Offset offset;

  Offset point(Offset n) =>
      offset + Offset(n.dx * shown.width, n.dy * shown.height);

  Rect rect(Rect n) => Rect.fromPoints(point(n.topLeft), point(n.bottomRight));
}

/// Word stickers on top of the camera image, plus the selected outline.
/// Names are shown exactly as Mirage returned them.
class LabelOverlay extends StatelessWidget {
  const LabelOverlay({
    super.key,
    required this.labels,
    required this.frameSize,
    required this.selected,
    required this.onTap,
    this.onSave,
    this.saved = const {},
    this.showAllAreas = false,
  });

  /// Saves the word at this index (the bookmark under the selected sticker).
  final ValueChanged<int>? onSave;

  /// Indexes into [labels] of words already in the deck; they get a tick.
  final Set<int> saved;

  /// Briefly true after a scan: outlines every labelled object, then fades.
  final bool showAllAreas;
  final List<MirageObject> labels;
  final Size frameSize;

  /// Index into [labels] of the tapped sticker, if any.
  final int? selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final map = CoverMapping(frameSize, constraints.biggest);
      final anchors = stickerAnchors(labels, frameSize);
      double area(int i) => labels[i].box.width * labels[i].box.height;
      // Draw small objects last so their stickers sit on top.
      final ordered = [for (var i = 0; i < labels.length; i++) i]
        ..sort((a, b) => area(b).compareTo(area(a)));
      final sel = selected;
      // The selected sticker goes last, so its detail words sit on top.
      if (sel != null && ordered.remove(sel)) ordered.add(sel);
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: showAllAreas && sel == null ? 1 : 0,
              duration: Duration(milliseconds: showAllAreas ? 150 : 700),
              child: CustomPaint(
                painter: _AllAreasPainter(labels: labels, map: map),
              ),
            ),
          ),
          if (sel != null)
            IgnorePointer(
              child: CustomPaint(
                painter: _SpotlightPainter(label: labels[sel], map: map),
              ),
            ),
          for (final i in ordered)
            _positioned(map, i, anchors[i], constraints.biggest),
        ],
      );
    });
  }

  Widget _positioned(CoverMapping map, int i, Offset anchor, Size view) {
    final c = map.point(anchor);
    const pad = 48.0;
    return Positioned(
      key: ValueKey(i),
      left: c.dx.clamp(pad, view.width - pad),
      top: c.dy.clamp(pad, view.height - pad),
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: WordSticker(
          name: labels[i].name,
          details: labels[i].details,
          selected: i == selected,
          saved: saved.contains(i),
          onTap: () => onTap(i),
          onSave: onSave == null ? null : () => onSave!(i),
        ),
      ),
    );
  }
}

class WordSticker extends StatelessWidget {
  const WordSticker({
    super.key,
    required this.name,
    required this.selected,
    required this.onTap,
    this.onSave,
    this.saved = false,
    this.details = const [],
  });

  /// Shown as a bookmark beside the details while selected; filled once saved.
  final VoidCallback? onSave;

  final String name;

  /// Shows a small tick: the word is in the deck.
  final bool saved;

  /// Shown under the sticker while it is selected.
  final List<String> details;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final text = Text(
      name,
      style: const TextStyle(
        color: Color(0xFF111827),
        fontSize: 17,
        fontWeight: FontWeight.w600,
        height: 1.1,
      ),
    );
    final pill = AnimatedScale(
      duration: const Duration(milliseconds: 150),
      scale: selected ? 1.12 : 1,
      child: Material(
        color: Colors.white,
        elevation: selected ? 8 : 3,
        shadowColor: Colors.black54,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? accent : Colors.transparent,
            width: 2.5,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: text,
          ),
        ),
      ),
    );
    // The tick sits on the corner, outside the pill's layout.
    final sticker = Stack(
      clipBehavior: Clip.none,
      children: [
        pill,
        Positioned(
          right: -6,
          top: -6,
          child: IgnorePointer(
            child: AnimatedScale(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutBack,
              scale: saved ? 1 : 0,
              child: _Tick(color: accent),
            ),
          ),
        ),
      ],
    );
    final onSave = this.onSave;
    if (!selected || (details.isEmpty && onSave == null)) return sticker;
    final row = ConstrainedBox(
      key: const ValueKey('details'),
      constraints: const BoxConstraints(maxWidth: 280),
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final d in details) _DetailChip(d),
            if (onSave != null)
              _SaveButton(saved: saved, color: accent, onPressed: onSave),
          ],
        ),
      ),
    );
    // The row hangs below the sticker, inside the layout so the bookmark
    // gets taps; an invisible copy above keeps the sticker on its anchor.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IgnorePointer(
          child: ExcludeSemantics(
            child: Opacity(opacity: 0, child: KeyedSubtree(child: row)),
          ),
        ),
        sticker,
        row,
      ],
    );
  }
}

/// The saved mark on a sticker's corner.
class _Tick extends StatelessWidget {
  const _Tick({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 3)],
      ),
      child: const Icon(Icons.check, size: 12, color: Colors.white),
    );
  }
}

/// The bookmark in a selected sticker's detail row: saves the word.
class _SaveButton extends StatelessWidget {
  const _SaveButton({
    required this.saved,
    required this.color,
    required this.onPressed,
  });

  final bool saved;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: saved ? 'Saved to My words' : 'Save to My words',
      child: Material(
        color: const Color(0xE6FFFFFF),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          // Saving again only adds this photo's picture (up to the limit).
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(
              saved ? Icons.bookmark : Icons.bookmark_border,
              size: 20,
              color: saved ? color : const Color(0xFF374151),
            ),
          ),
        ),
      ),
    );
  }
}

/// One quiet detail word under a selected sticker (`gefleckt`, `links`).
class _DetailChip extends StatelessWidget {
  const _DetailChip(this.word);

  final String word;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: Color(0xE6FFFFFF),
        shape: StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          word,
          style: const TextStyle(
            color: Color(0xFF374151),
            fontSize: 14,
            fontWeight: FontWeight.w500,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

Path _areaPath(MirageObject o, CoverMapping map) {
  if (o.outline.length >= 3) {
    return Path()..addPolygon(o.outline.map(map.point).toList(), true);
  }
  return Path()
    ..addRRect(
        RRect.fromRectAndRadius(map.rect(o.box), const Radius.circular(12)));
}

/// Every labelled object's outline, each in its own colour.
class _AllAreasPainter extends CustomPainter {
  _AllAreasPainter({required this.labels, required this.map});

  final List<MirageObject> labels;
  final CoverMapping map;

  static const _palette = [
    Color(0xFF22D3EE), Color(0xFFF472B6), Color(0xFFA3E635), Color(0xFFFBBF24),
    Color(0xFF818CF8), Color(0xFFFB923C), Color(0xFF34D399), Color(0xFFE879F9),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < labels.length; i++) {
      final color = _palette[i % _palette.length];
      final path = _areaPath(labels[i], map);
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.18));
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_AllAreasPainter old) =>
      old.labels != labels || old.map.view != map.view;
}

/// The tapped object: everything else is dimmed, so the area shows on any
/// background (a white outline alone vanished on white objects and walls).
class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter({required this.label, required this.map});

  final MirageObject label;
  final CoverMapping map;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _areaPath(label, map);
    final outside = Path.combine(
        PathOperation.difference, Path()..addRect(Offset.zero & size), path);
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.5));
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black54
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.label != label || old.map.view != map.view;
}
