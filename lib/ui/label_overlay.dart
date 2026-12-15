import 'package:material_ui/material_ui.dart';

import '../engine/anchor.dart';
import '../engine/mirage_result.dart';
import 'theme.dart';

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

/// Word stickers on top of the camera image, each over a ring on its object;
/// the selected object stays lit while the rest of the photo dims.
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

  /// Indexes into [labels] of words already in the deck; they get a dot.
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
    final selected = i == this.selected;
    // The ring marks the spot on the object; the sticker sits just above it.
    return Positioned(
      key: ValueKey(i),
      left: c.dx.clamp(pad, view.width - pad),
      top: c.dy.clamp(pad, view.height - pad),
      child: FractionalTranslation(
        translation: const Offset(-0.5, -1),
        child: Transform.translate(
          offset: const Offset(0, _AnchorRing.size / 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              WordSticker(
                key: i == target ? targetKey : null,
                name: labels[i].name,
                selected: selected,
                saved: saved.contains(i),
                onTap: () => onTap(i),
              ),
              const SizedBox(height: 4),
              _AnchorRing(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

/// A word on dark glass. A saved word gets a daylight dot before it.
class WordSticker extends StatelessWidget {
  const WordSticker({
    super.key,
    required this.name,
    required this.selected,
    required this.onTap,
    this.saved = false,
  });

  final String name;

  /// Shows a daylight dot: the word is in the deck.
  final bool saved;

  /// The selected object is marked by its ring (see LabelOverlay), not here.
  final bool selected;
  final VoidCallback onTap;

  static const text = TextStyle(
    color: Colors.white,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.15,
  );

  @override
  Widget build(BuildContext context) {
    return Glass(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(saved ? 10 : 12, 6, 12, 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (saved) ...[const SavedDot(), const SizedBox(width: 7)],
                Text(name, style: text),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The spot on the object: a small white ring, or a daylight one that
/// closes in on the selected object.
class _AnchorRing extends StatelessWidget {
  const _AnchorRing({required this.selected});

  final bool selected;

  static const size = 12.0;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(selected),
        tween: Tween(begin: selected ? 18 : 4, end: selected ? 6 : 4),
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        builder: (context, r, _) => CustomPaint(
          size: const Size.square(size),
          painter: _RingPainter(radius: r, selected: selected),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.radius, required this.selected});

  final double radius;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    // A soft dark edge keeps it visible on white things.
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..color = Colors.black38
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..color = selected ? Lume.daylight : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2.5 : 2,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.radius != radius || old.selected != selected;
}

Path _areaPath(MirageObject o, CoverMapping map) {
  if (o.outline.length >= 3) {
    return Path()..addPolygon(o.outline.map(map.point).toList(), true);
  }
  return Path()
    ..addRRect(
        RRect.fromRectAndRadius(map.rect(o.box), const Radius.circular(12)));
}

/// Every labelled object's outline, in white.
class _AllAreasPainter extends CustomPainter {
  _AllAreasPainter({required this.labels, required this.map});

  final List<MirageObject> labels;
  final CoverMapping map;

  @override
  void paint(Canvas canvas, Size size) {
    for (final label in labels) {
      final path = _areaPath(label, map);
      canvas.drawPath(
        path,
        Paint()..color = Colors.white.withValues(alpha: 0.12),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white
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

/// The tapped object stays lit; everything around it is dimmed, so it shows
/// on any background (a white outline alone vanished on white walls).
class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter({required this.label, required this.map});

  final MirageObject label;
  final CoverMapping map;

  @override
  void paint(Canvas canvas, Size size) {
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      _areaPath(label, map),
    );
    canvas.drawPath(outside, Paint()..color = Lume.dimPhoto);
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.label != label ||
      old.map.view != map.view ||
      old.map.zoom != map.zoom;
}
