import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nomeo/engine/frame.dart';

void main() {
  test('frameFromJpeg keeps full resolution', () {
    final jpeg = img.encodeJpg(img.Image(width: 1000, height: 600));
    final f = frameFromJpeg(jpeg);
    expect([f.width, f.height], [1000, 600]);
    expect(f.rgb.length, 1000 * 600 * 3);
  });
}
