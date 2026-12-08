import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A small centered ESC/POS logo, or an empty list when the picture cannot be used.
List<int> logoRaster(String raw) {
  final bytes = _bytes(raw);
  if (bytes == null) return const [];
  return logoRasterBytes(bytes);
}

List<int> logoRasterBytes(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return const [];
  final small = img.grayscale(img.copyResize(decoded, width: 144));
  return _raster(small);
}

Uint8List? _bytes(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (!text.startsWith('data:image')) return null;
  final comma = text.indexOf(',');
  if (comma < 0) return null;
  try {
    return base64Decode(text.substring(comma + 1));
  } catch (_) {
    return null;
  }
}

List<int> _raster(img.Image image) {
  final widthBytes = (image.width + 7) >> 3;
  final data = <int>[];
  for (var y = 0; y < image.height; y++) {
    for (var xByte = 0; xByte < widthBytes; xByte++) {
      var byte = 0;
      for (var bit = 0; bit < 8; bit++) {
        final x = xByte * 8 + bit;
        if (x >= image.width) continue;
        final pixel = image.getPixel(x, y);
        final black = pixel.a > 128 && pixel.r < 170;
        if (black) byte |= 0x80 >> bit;
      }
      data.add(byte);
    }
  }
  return [
    0x1D,
    0x76,
    0x30,
    0x00,
    widthBytes & 0xFF,
    (widthBytes >> 8) & 0xFF,
    image.height & 0xFF,
    (image.height >> 8) & 0xFF,
    ...data,
  ];
}
