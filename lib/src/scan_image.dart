import 'dart:typed_data';

/// An 8-bit RGBA raster image stored row by row.
///
/// Every algorithm in this package works on a [ScanImage]; decoding and
/// encoding live in a separate file so the processing core stays independent
/// of the Flutter engine and can be unit tested on the Dart VM.
class ScanImage {
  /// Creates an image from a raw RGBA buffer.
  ///
  /// [pixels] must contain exactly four bytes per pixel, row-major, with the
  /// channels in red, green, blue, alpha order.
  ScanImage({
    required this.width,
    required this.height,
    required this.pixels,
  })  : assert(width > 0),
        assert(height > 0),
        assert(pixels.length == width * height * 4);

  /// Image width in pixels.
  final int width;

  /// Image height in pixels.
  final int height;

  /// Row-major RGBA bytes, four per pixel.
  final Uint8List pixels;

  /// Number of pixels in the image.
  int get pixelCount => width * height;

  /// Whether ([x], [y]) lies inside the image.
  bool contains(int x, int y) => x >= 0 && y >= 0 && x < width && y < height;

  /// Byte offset of the pixel at ([x], [y]).
  int indexOf(int x, int y) => (y * width + x) * 4;

  /// Rec. 601 luminance of the pixel at ([x], [y]) in the 0..255 range.
  int luminanceAt(int x, int y) {
    final i = indexOf(x, y);
    return (0.299 * pixels[i] +
            0.587 * pixels[i + 1] +
            0.114 * pixels[i + 2])
        .round();
  }

  /// Writes one RGBA pixel.
  void setPixel(int x, int y, int r, int g, int b, int a) {
    final i = indexOf(x, y);
    pixels[i] = r;
    pixels[i + 1] = g;
    pixels[i + 2] = b;
    pixels[i + 3] = a;
  }

  /// Returns an independent copy of this image.
  ScanImage clone() => ScanImage(
        width: width,
        height: height,
        pixels: Uint8List.fromList(pixels),
      );
}
