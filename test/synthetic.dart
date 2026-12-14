import 'dart:typed_data';

import 'package:doc_scanner_kit/doc_scanner_kit.dart';

/// Builds a synthetic photo: a bright page with dark text lines on a darker
/// table. The page spans [pageLeft]..[pageRight] x [pageTop]..[pageBottom].
ScanImage syntheticPage({
  int width = 300,
  int height = 220,
  int pageLeft = 60,
  int pageTop = 40,
  int pageRight = 240,
  int pageBottom = 180,
}) {
  final pixels = Uint8List(width * height * 4);

  void set(int x, int y, int r, int g, int b) {
    final i = (y * width + x) * 4;
    pixels[i] = r;
    pixels[i + 1] = g;
    pixels[i + 2] = b;
    pixels[i + 3] = 255;
  }

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final insidePage =
          x >= pageLeft && x < pageRight && y >= pageTop && y < pageBottom;
      if (!insidePage) {
        set(x, y, 140, 140, 140);
        continue;
      }
      final isTextRow = (y - pageTop) % 20 >= 8 && (y - pageTop) % 20 < 12;
      final isTextSpan = x > pageLeft + 12 && x < pageRight - 12;
      set(x, y, isTextRow && isTextSpan ? 30 : 240, isTextRow && isTextSpan ? 30 : 240,
          isTextRow && isTextSpan ? 30 : 240);
    }
  }

  return ScanImage(width: width, height: height, pixels: pixels);
}
