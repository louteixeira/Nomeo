import 'dart:math' as math;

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
    offset = Offset(
      (view.width - shown.width) / 2,
      (view.height - shown.height) / 2,
    );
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

  /// The inverse of [point]: where on the image a screen point falls.
  Offset normal(Offset p) {
    final z = zoom;
    if (z != null) p = MatrixUtils.transformPoint(Matrix4.inverted(z), p);
    return Offset(
      (p.dx - offset.dx) / shown.width,
      (p.dy - offset.dy) / shown.height,
    );
  }
}

/// Where one sticker sits: its pill, and the ring on its object below it.
class StickerPlace {
  const StickerPlace(this.pill, this.ring);

  final Rect pill;
  final Offset ring;

  static const ringSize = 12.0, gap = 4.0;

  /// Pill and ring together.
  Rect get bounds =>
      pill.expandToInclude(Rect.fromCircle(center: ring, radius: ringSize / 2));

  /// Where a tap picks this sticker: [bounds] plus 8 dp, at least 48×48.
  Rect get target {
    final r = bounds.inflate(8);
    return Rect.fromCenter(
      center: r.center,
      width: math.max(r.width, 48),
      height: math.max(r.height, 48),
    );
  }
}

/// Places a [pill]-sized sticker over the ring at [anchor], keeping both
/// inside [area] (the space the top and bottom bars leave free). An anchor
/// under a bar moves its ring to the area's edge, nearest the object.
StickerPlace placeSticker(Offset anchor, Size pill, Rect area) {
  double clamp(double v, double lo, double hi) =>
      hi < lo ? (lo + hi) / 2 : v.clamp(lo, hi);
  const r = StickerPlace.ringSize / 2;
  final ring = Offset(
    clamp(anchor.dx, area.left + r, area.right - r),
    clamp(
      anchor.dy,
      area.top + pill.height + StickerPlace.gap + 2 * r,
      area.bottom - r,
    ),
  );
  final cx = clamp(
    ring.dx,
    area.left + pill.width / 2,
    area.right - pill.width / 2,
  );
  final bottom = ring.dy - r - StickerPlace.gap;
  return StickerPlace(
    Rect.fromLTRB(
      cx - pill.width / 2,
      bottom - pill.height,
      cx + pill.width / 2,
      bottom,
    ),
    ring,
  );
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
    this.onMiss,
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

  /// The free space between the bars, where stickers and their rings stay
  /// (defaults to below the status bar). While zoomed, stickers whose
  /// object the zoom pushes outside it hide, except the selected one.
  final Rect? stickerArea;

  /// A tap that hit no sticker and no object.
  final VoidCallback? onMiss;

  /// Indexes into [labels] of words already in the deck; they get a dot.
  final Set<int> saved;

  /// Briefly true after a scan: outlines every labelled object, then fades.
  final bool showAllAreas;
  final List<MirageObject> labels;
  final Size frameSize;

  /// Index into [labels] of the tapped sticker, if any.
  final int? selected;

  /// A tap picked this object: on or near its sticker (the nearest one
  /// wins), else inside its outline (the smallest one wins).
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(WordSticker.text);
    final scaler = MediaQuery.textScalerOf(context);
    final top = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final map = CoverMapping(frameSize, size, zoom: zoom);
        final area =
            (stickerArea ?? Rect.fromLTRB(0, top, size.width, size.height))
                .deflate(4);
        final anchors = stickerAnchors(labels, frameSize);
        double areaOf(int i) => labels[i].box.width * labels[i].box.height;
        // Draw small objects last so their stickers sit on top.
        final ordered = [for (var i = 0; i < labels.length; i++) i]
          ..sort((a, b) => areaOf(b).compareTo(areaOf(a)));
        final sel = selected;
        // The selected sticker goes last, so it sits on top.
        if (sel != null && ordered.remove(sel)) ordered.add(sel);
        final places = <int, StickerPlace>{
          for (final i in ordered)
            if (zoom == null ||
                i == sel ||
                area.contains(map.point(anchors[i])))
              i: placeSticker(
                map.point(anchors[i]),
                WordSticker.measure(
                  labels[i].name,
                  saved: saved.contains(i),
                  style: base,
                  scaler: scaler,
                ),
                area,
              ),
        };
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final i = _hit(d.localPosition, places, map, areaOf);
            if (i != null) {
              onTap(i);
            } else {
              onMiss?.call();
            }
          },
          child: Stack(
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
              for (final MapEntry(key: i, value: p) in places.entries)
                ..._sticker(i, p, area.width),
            ],
          ),
        );
      },
    );
  }

  /// The sticker whose target holds [p] and whose sticker is nearest (the
  /// top one on a tie); else the smallest object whose outline holds it.
  int? _hit(
    Offset p,
    Map<int, StickerPlace> places,
    CoverMapping map,
    double Function(int) area,
  ) {
    int? best;
    var bestDistance = double.infinity;
    for (final MapEntry(key: i, value: s) in places.entries.toList().reversed) {
      if (!s.target.contains(p)) continue;
      final b = s.bounds;
      final d =
          (p - Offset(p.dx.clamp(b.left, b.right), p.dy.clamp(b.top, b.bottom)))
              .distance;
      if (d < bestDistance) {
        bestDistance = d;
        best = i;
      }
    }
    if (best != null) return best;
    final n = map.normal(p);
    for (var i = 0; i < labels.length; i++) {
      if (objectContains(labels[i], n, frameSize) &&
          (best == null || area(i) < area(best))) {
        best = i;
      }
    }
    return best;
  }

  /// The ring on the object and the pill above it, which shrinks to
  /// [maxWidth]. Taps go to the overlay.
  List<Widget> _sticker(int i, StickerPlace p, double maxWidth) {
    final selected = i == this.selected;
    return [
      Positioned(
        key: ValueKey('ring$i'),
        left: p.ring.dx - StickerPlace.ringSize / 2,
        top: p.ring.dy - StickerPlace.ringSize / 2,
        child: _AnchorRing(selected: selected),
      ),
      Positioned(
        key: ValueKey(i),
        left: p.pill.center.dx,
        top: p.pill.bottom,
        child: FractionalTranslation(
          translation: const Offset(-0.5, -1),
          child: IgnorePointer(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: math.max(0, maxWidth)),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: WordSticker(
                  key: i == target ? targetKey : null,
                  name: labels[i].name,
                  selected: selected,
                  saved: saved.contains(i),
                  onTap: () => onTap(i),
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

/// A word on dark glass. A saved word gets a yellow dot before it.
class WordSticker extends StatelessWidget {
  const WordSticker({
    super.key,
    required this.name,
    required this.selected,
    required this.onTap,
    this.saved = false,
  });

  final String name;

  /// Shows the yellow saved dot: the word is in the deck.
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

  /// The sticker's size: its padding around [name], plus the saved dot.
  static Size measure(
    String name, {
    required bool saved,
    required TextStyle style,
    required TextScaler scaler,
  }) {
    final t = TextPainter(
      text: TextSpan(text: name, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final size = Size(t.width + 24 + (saved ? 12 : 0), t.height + 13);
    t.dispose();
    return size;
  }

  @override
  Widget build(BuildContext context) {
    // Selected: the sticker turns paper, ink text, like the card it opens.
    final fg = selected ? Lume.ink : Colors.white;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(saved ? 10 : 12, 6, 12, 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (saved) ...[const SavedDot(), const SizedBox(width: 7)],
          Text(name, style: text.copyWith(color: fg)),
        ],
      ),
    );
    final ink = Material(
      type: MaterialType.transparency,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: content,
      ),
    );
    if (selected) {
      return DecoratedBox(
        decoration: const ShapeDecoration(
          color: Lume.paper,
          shape: StadiumBorder(),
          shadows: [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: ink,
      );
    }
    return Glass(child: ink);
  }
}

/// The spot on the object: a small white ring, or one that
/// closes in on the selected object.
class _AnchorRing extends StatelessWidget {
  const _AnchorRing({required this.selected});

  final bool selected;

  static const size = StickerPlace.ringSize;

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
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 3 : 2,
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
  return Path()..addRRect(
    RRect.fromRectAndRadius(map.rect(o.box), const Radius.circular(12)),
  );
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
