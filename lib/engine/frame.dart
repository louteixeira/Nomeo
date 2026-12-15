import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Packed RGB8 pixels, upright, ready for `cactus_describe`.
class RgbFrame {
  RgbFrame(this.rgb, this.width, this.height)
      : assert(rgb.length == width * height * 3);

  final Uint8List rgb;
  final int width;
  final int height;
}

/// Decodes a JPEG photo and applies its EXIF rotation, at full resolution.
/// Cactus's own Python wrapper sends photos unresized and lets Mirage scale
/// them, so we do the same.
RgbFrame frameFromJpeg(Uint8List bytes) {
  final decoded = img.decodeJpg(bytes);
  if (decoded == null) throw const FormatException('Could not decode photo');
  var image = img.bakeOrientation(decoded);
  if (image.numChannels != 3 || image.format != img.Format.uint8) {
    image = image.convert(format: img.Format.uint8, numChannels: 3);
  }
  final rgb = image.getBytes(order: img.ChannelOrder.rgb);
  return RgbFrame(Uint8List.fromList(rgb), image.width, image.height);
}

/// Turns a picked gallery image (JPEG, PNG, WebP…) into an upright JPEG at
/// most [maxSide] on its long side, so it takes the camera photo's path:
/// [frameFromJpeg], cut-outs and saved scenes all expect JPEG.
Uint8List uprightJpeg(Uint8List bytes, {int maxSide = 1920}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Could not read this image');
  var image = img.bakeOrientation(decoded);
  if (image.width > maxSide || image.height > maxSide) {
    image = image.width >= image.height
        ? img.copyResize(image, width: maxSide)
        : img.copyResize(image, height: maxSide);
  }
  if (image.numChannels != 3 || image.format != img.Format.uint8) {
    image = image.convert(format: img.Format.uint8, numChannels: 3);
  }
  return img.encodeJpg(image, quality: 92);
}
