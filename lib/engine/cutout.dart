import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

/// Longest side of a saved cut-out, in pixels.
const int kCutoutMaxSide = 320;

/// Longest side of a stored scene photo, in pixels.
const int kSceneMaxSide = 1280;

/// What [makeCutout] produced from one frozen photo.
class Cutout {
  const Cutout(this.png, this.scene);

  /// The object alone: its box, transparent outside its outline.
  final Uint8List png;

  /// The whole photo shrunk for later quizzes, when asked for.
  final Uint8List? scene;
}

/// Cuts one object out of a frozen JPEG on a background isolate, so the UI
/// never waits on decoding. [box] and [outline] are normalised to the upright
/// photo, as Mirage returns them. With [withScene] it also returns the photo
/// as a JPEG at most [kSceneMaxSide] on its long side, from the same decode.
Future<Cutout> makeCutout(Uint8List jpeg, Rect box, List<Offset> outline,
        {bool withScene = false}) =>
    Isolate.run(() => cutoutSync(jpeg, box, outline, withScene: withScene));

/// [makeCutout] on the calling isolate.
Cutout cutoutSync(Uint8List jpeg, Rect box, List<Offset> outline,
    {bool withScene = false}) {
  final decoded = img.decodeJpg(jpeg);
  if (decoded == null) throw const FormatException('Could not decode photo');
  final photo = img.bakeOrientation(decoded);
  final w = photo.width, h = photo.height;

  final x0 = (box.left * w).floor().clamp(0, w - 1);
  final y0 = (box.top * h).floor().clamp(0, h - 1);
  final x1 = (box.right * w).ceil().clamp(x0 + 1, w);
  final y1 = (box.bottom * h).ceil().clamp(y0 + 1, h);
  var crop = img.copyCrop(photo, x: x0, y: y0, width: x1 - x0, height: y1 - y0);
  final scale =
      math.min(1.0, kCutoutMaxSide / math.max(crop.width, crop.height));
  if (scale < 1) {
    crop = img.copyResize(crop,
        width: math.max(1, (crop.width * scale).round()),
        height: math.max(1, (crop.height * scale).round()),
        interpolation: img.Interpolation.average);
  }
  crop = crop.convert(format: img.Format.uint8, numChannels: 4, alpha: 255);

  if (outline.length >= 3) {
    // Fill the outline into a one-channel mask in crop pixels, then copy it
    // into the alpha channel.
    final sx = crop.width / (x1 - x0), sy = crop.height / (y1 - y0);
    final mask = img.Image(
        width: crop.width, height: crop.height, numChannels: 1);
    img.fillPolygon(mask,
        vertices: [
          for (final p in outline)
            img.Point((p.dx * w - x0) * sx, (p.dy * h - y0) * sy),
        ],
        color: img.ColorUint8.rgb(255, 255, 255));
    for (final p in crop) {
      p.a = mask.getPixel(p.x, p.y).r;
    }
  }

  Uint8List? scene;
  if (withScene) {
    final s = math.min(1.0, kSceneMaxSide / math.max(w, h));
    final small = s < 1
        ? img.copyResize(photo,
            width: (w * s).round(),
            height: (h * s).round(),
            interpolation: img.Interpolation.average)
        : photo;
    scene = img.encodeJpg(small, quality: 82);
  }
  return Cutout(img.encodePng(crop), scene);
}
