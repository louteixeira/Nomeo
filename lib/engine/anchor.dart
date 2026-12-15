import 'dart:math' as math;
import 'dart:ui';

import 'mirage_result.dart';

/// Where to put each object's sticker, in normalised image coordinates.
///
/// The centre of a box is often not on the object (a desk's box centre lands
/// on the mouse sitting on it). So for each object this picks, from a grid
/// over its box, the point inside its own outline that is not covered by a
/// smaller object and is farthest from those edges. [frame] is the image
/// size in pixels, so distances aren't skewed by the aspect ratio.
List<Offset> stickerAnchors(List<MirageObject> objects, Size frame) {
  final shapes = [for (final o in objects) _shape(o, frame)];
  final areas = [for (final o in objects) o.box.width * o.box.height];
  return [
    for (var i = 0; i < objects.length; i++)
      _anchor(i, objects, shapes, areas, frame),
  ];
}

Offset _anchor(int i, List<MirageObject> objects, List<List<Offset>> shapes,
    List<double> areas, Size frame) {
  final box = objects[i].box;
  final own = shapes[i];
  final covering = [
    for (var j = 0; j < objects.length; j++)
      if (j != i &&
          areas[j] < areas[i] &&
          objects[j].box.overlaps(box))
        shapes[j],
  ];

  const steps = 14;
  Offset? best;
  var bestScore = -1.0;
  Offset? fallback;
  var fallbackScore = -1.0;
  for (var gy = 0; gy < steps; gy++) {
    for (var gx = 0; gx < steps; gx++) {
      final n = Offset(
        box.left + box.width * (gx + 0.5) / steps,
        box.top + box.height * (gy + 0.5) / steps,
      );
      final p = Offset(n.dx * frame.width, n.dy * frame.height);
      if (!_inside(own, p)) continue;
      final edge = _edgeDistance(own, p);
      if (edge > fallbackScore) {
        fallbackScore = edge;
        fallback = n;
      }
      if (covering.any((s) => _inside(s, p))) continue;
      var score = edge;
      for (final s in covering) {
        score = math.min(score, _edgeDistance(s, p));
      }
      if (score > bestScore) {
        bestScore = score;
        best = n;
      }
    }
  }
  return best ?? fallback ?? box.center;
}

/// The object's outline in pixels, or its box when Mirage sent no outline.
List<Offset> _shape(MirageObject o, Size frame) {
  final pts = o.outline.length >= 3
      ? o.outline
      : [o.box.topLeft, o.box.topRight, o.box.bottomRight, o.box.bottomLeft];
  return [for (final p in pts) Offset(p.dx * frame.width, p.dy * frame.height)];
}

/// Whether [n] (normalised image coordinates) is inside [o]'s outline, or
/// its box when it has none. [frame] is the image size in pixels.
bool objectContains(MirageObject o, Offset n, Size frame) =>
    _inside(_shape(o, frame), Offset(n.dx * frame.width, n.dy * frame.height));

bool _inside(List<Offset> poly, Offset p) {
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final a = poly[i], b = poly[j];
    if ((a.dy > p.dy) != (b.dy > p.dy) &&
        p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
      inside = !inside;
    }
  }
  return inside;
}

double _edgeDistance(List<Offset> poly, Offset p) {
  var best = double.infinity;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    best = math.min(best, _segmentDistance(p, poly[j], poly[i]));
  }
  return best;
}

double _segmentDistance(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 == 0) return (p - a).distance;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}
