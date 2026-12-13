import 'package:material_ui/material_ui.dart';

import '../engine/anchor.dart';
import '../engine/mirage_result.dart';

/// Maps normalised image coordinates onto a widget showing that image with
/// BoxFit.cover (centred, cropped on the long side), then through [zoom]
/// (the photo panned and zoomed onto the selected object).
class CoverMapping {
  CoverMapping(Size image, this.view, {this.zoom}) {
    final scale = (view.width / image.width) > (view.height / image.height)
        ? view.width / image.width
        : view.height / image.height;
    shown = Size(image.width * scale, image.height * scale);
    offset = Offset((view.width - shown.width) / 2, (view.height - shown.height) / 2);
  }

  final Size view;
  final Matrix4? zoom;
  late final Size shown;
  late final Offset offset;

  Offset point(Offset n) {
    final p = offset + Offset(n.dx * shown.width, n.dy * shown.height);
    final z = zoom;
    return z == null ? p : MatrixUtils.transformPoint(z, p);
  }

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
    this.saved = const {},
    this.showAllAreas = false,
    this.zoom,
    this.stickerArea,
    this.target,
    this.targetKey,
  });

  /// Index into [labels] of the sticker a tip points at; its sticker gets
  /// [targetKey] so the tip can find it on screen.
  final int? target;
  final GlobalKey? targetKey;

  /// How the photo under the stickers is panned and zoomed, if at all.
  /// Stickers follow it but keep their size.
  final Matrix4? zoom;

  /// Where stickers may show while zoomed (between the top bar and the word
  /// card); ones the zoom pushes outside it hide.
  final Rect? stickerArea;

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
      final map = CoverMapping(frameSize, constraints.biggest, zoom: zoom);
      final anchors = stickerAnchors(labels, frameSize);
      double area(int i) => labels[i].box.width * labels[i].box.height;
      // Draw small objects last so their stickers sit on top.
      final ordered = [for (var i = 0; i < labels.length; i++) i]
        ..sort((a, b) => area(b).compareTo(area(a)));
      final sel = selected;
      // The selected sticker goes last, so it sits on top.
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
            if (zoom == null ||
                (stickerArea ?? Offset.zero & constraints.biggest)
                    .contains(map.point(anchors[i])))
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
          key: i == target ? targetKey : null,
          name: labels[i].name,
          selected: i == selected,
          saved: saved.contains(i),
          onTap: () => onTap(i),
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
    this.saved = false,
  });

  final String name;

  /// Shows a small tick: the word is in the deck.
  final bool saved;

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
    return Stack(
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
      old.labels != labels ||
      old.map.view != map.view ||
      old.map.zoom != map.zoom;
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
      old.label != label ||
      old.map.view != map.view ||
      old.map.zoom != map.zoom;
}
