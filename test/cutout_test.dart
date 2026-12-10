import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nomeo/engine/cutout.dart';

void main() {
  final photo = img.encodeJpg(
      img.Image(width: 2000, height: 1000)..clear(img.ColorRgb8(200, 50, 50)));
  const box = Rect.fromLTRB(0.1, 0.1, 0.9, 0.9);

  test('cut-out is at most 320 px, transparent outside the outline', () {
    // A diamond touching the middle of each box edge.
    const outline = [
      Offset(0.5, 0.1), Offset(0.9, 0.5), Offset(0.5, 0.9), Offset(0.1, 0.5),
    ];
    final c = cutoutSync(photo, box, outline);
    final png = img.decodePng(c.png)!;
    expect(png.width, 320);
    expect(png.height, 160);
    expect(png.numChannels, 4);
    expect(png.getPixel(2, 2).a, 0, reason: 'corner is outside');
    expect(png.getPixel(160, 80).a, 255, reason: 'centre is inside');
    expect(png.getPixel(160, 80).r, closeTo(200, 8));
    expect(c.scene, isNull);
  });

  test('without an outline it is a plain box crop, and keeps a scene', () {
    final c = cutoutSync(photo, box, const [], withScene: true);
    final png = img.decodePng(c.png)!;
    expect(png.getPixel(2, 2).a, 255);
    final scene = img.decodeJpg(c.scene!)!;
    expect([scene.width, scene.height], [1280, 640]);
  });

  test('small boxes are not upscaled', () {
    final c = cutoutSync(photo, const Rect.fromLTRB(0, 0, 0.05, 0.1), const []);
    final png = img.decodePng(c.png)!;
    expect([png.width, png.height], [100, 100]);
  });
}
