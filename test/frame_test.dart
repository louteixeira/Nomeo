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

  test('uprightJpeg bakes EXIF rotation and caps the long side', () {
    final photo = img.Image(width: 4000, height: 3000)
      ..exif.imageIfd.orientation = 6; // stored sideways, shown portrait
    final f = frameFromJpeg(uprightJpeg(img.encodeJpg(photo)));
    expect([f.width, f.height], [1440, 1920]);
  });

  test('uprightJpeg turns a PNG screenshot into a JPEG', () {
    final png = img.encodePng(
        img.Image(width: 1080, height: 2400, numChannels: 4));
    final jpeg = uprightJpeg(png);
    expect(img.JpegDecoder().isValidFile(jpeg), isTrue);
    final f = frameFromJpeg(jpeg);
    expect([f.width, f.height], [864, 1920]);
  });
}
