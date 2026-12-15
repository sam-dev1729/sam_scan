import 'dart:math';
import 'dart:typed_data';

import 'package:sam_scan/sam_scan.dart';
import 'package:flutter_test/flutter_test.dart';

import 'synthetic.dart';

void main() {
  test('writes a baseline JPEG envelope', () {
    final jpeg = encodeJpeg(syntheticPage());

    expect(jpeg.length, greaterThan(100));
    expect(jpeg.sublist(0, 2), [0xFF, 0xD8]);
    expect(jpeg.sublist(jpeg.length - 2), [0xFF, 0xD9]);
    // SOF0 marker must be present for a baseline image.
    expect(_containsMarker(jpeg, 0xC0), isTrue);
    // SOS starts the entropy-coded data.
    expect(_containsMarker(jpeg, 0xDA), isTrue);
  });

  test('quality changes the file size', () {
    final image = syntheticPage();
    final low = encodeJpeg(image, quality: 30);
    final high = encodeJpeg(image, quality: 95);

    expect(low.length, lessThan(high.length));
  });

  test('clamps out-of-range quality values', () {
    final image = syntheticPage();

    expect(encodeJpeg(image, quality: -10), encodeJpeg(image, quality: 1));
    expect(encodeJpeg(image, quality: 200), encodeJpeg(image, quality: 100));
  });

  testWidgets('decodes back to the same dimensions', (tester) async {
    await tester.runAsync(() async {
      final source = syntheticPage(width: 130, height: 90);
      final jpeg = encodeJpeg(source, quality: 85);

      final decoded = await decodeScanImage(jpeg);

      expect(decoded.width, source.width);
      expect(decoded.height, source.height);
    });
  });

  testWidgets('keeps the page recognisable after decoding', (tester) async {
    await tester.runAsync(() async {
      final source = syntheticPage();
      final jpeg = encodeJpeg(source, quality: 85);
      final decoded = await decodeScanImage(jpeg);

      var error = 0.0;
      for (var i = 0; i < source.pixels.length; i += 4) {
        final expected = source.pixels[i];
        final actual = decoded.pixels[i];
        error += (expected - actual).abs();
      }
      final meanError = error / source.pixelCount;

      // Compression is lossy, but the average channel error stays small.
      expect(meanError, lessThan(12));
    });
  });

  testWidgets('is much smaller than PNG for the same page', (tester) async {
    await tester.runAsync(() async {
      // Smooth gradients plus noise make PNG large, like a real photo.
      final random = Random(7);
      final width = 320;
      final height = 240;
      final pixels = Uint8List(width * height * 4);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final i = (y * width + x) * 4;
          final base = (x * 255 ~/ width + y * 255 ~/ height ~/ 2).clamp(0, 255);
          pixels[i] = (base + random.nextInt(25)).clamp(0, 255);
          pixels[i + 1] = (base + random.nextInt(25)).clamp(0, 255);
          pixels[i + 2] = (base + random.nextInt(25)).clamp(0, 255);
          pixels[i + 3] = 255;
        }
      }
      final image = ScanImage(width: width, height: height, pixels: pixels);

      final png = await encodePng(image);
      final jpeg = encodeJpeg(image, quality: 82);

      expect(jpeg.length, lessThan(png.length));
    });
  });

  testWidgets('processToBytes returns JPEG by default', (tester) async {
    await tester.runAsync(() async {
      final input = await encodePng(syntheticPage());
      final output = await const DocumentScanner().processToBytes(input);

      expect(output.sublist(0, 2), [0xFF, 0xD8]);
      final decoded = await decodeScanImage(output);
      expect(decoded.width, greaterThan(100));
    });
  });

  testWidgets('processToBytes can still produce PNG', (tester) async {
    await tester.runAsync(() async {
      final input = await encodePng(syntheticPage());
      final output = await const DocumentScanner().processToBytes(
        input,
        format: ScanOutputFormat.png,
      );

      expect(output.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    });
  });

  testWidgets('auto format keeps black-and-white pages as PNG', (tester) async {
    await tester.runAsync(() async {
      final input = await encodePng(syntheticPage());
      final output = await const DocumentScanner().processToBytes(
        input,
        filter: ScanFilter.blackWhite,
      );

      expect(output.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });
  });
}

/// Whether the byte stream contains a marker with the given code.
bool _containsMarker(Uint8List bytes, int marker) {
  for (var i = 0; i < bytes.length - 1; i++) {
    if (bytes[i] == 0xFF && bytes[i + 1] == marker) return true;
  }
  return false;
}
