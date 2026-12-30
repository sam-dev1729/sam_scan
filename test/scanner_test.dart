import 'dart:typed_data';

import 'package:sam_scan/sam_scan.dart';
import 'package:flutter_test/flutter_test.dart';

import 'synthetic.dart';

void main() {
  group('detectDocumentQuad', () {
    test('finds the four corners of a bright page', () {
      final image = syntheticPage();
      final quad = detectDocumentQuad(image);

      expect(quad.topLeft.x, closeTo(60, 6));
      expect(quad.topLeft.y, closeTo(40, 6));
      expect(quad.topRight.x, closeTo(240, 6));
      expect(quad.topRight.y, closeTo(40, 6));
      expect(quad.bottomRight.x, closeTo(240, 6));
      expect(quad.bottomRight.y, closeTo(180, 6));
      expect(quad.bottomLeft.x, closeTo(60, 6));
      expect(quad.bottomLeft.y, closeTo(180, 6));
    });

    test('returns the full image when there is no page', () {
      final width = 200;
      final height = 150;
      final pixels = List<int>.filled(width * height * 4, 120).toList();
      final image = ScanImage(
        width: width,
        height: height,
        pixels: Uint8List.fromList(pixels),
      );

      final quad = detectDocumentQuad(image);

      expect(quad.topLeft, const ScanPoint(0, 0));
      expect(quad.bottomRight, const ScanPoint(200, 150));
    });

    test('rejects a page hidden in a tiny corner', () {
      final image = syntheticPage(
        width: 600,
        height: 600,
        pageLeft: 10,
        pageTop: 10,
        pageRight: 70,
        pageBottom: 70,
      );

      final quad = detectDocumentQuad(image);

      // The page is only ~1% of the image, below the 15% acceptance ratio.
      expect(quad.topLeft, const ScanPoint(0, 0));
      expect(quad.bottomRight, const ScanPoint(600, 600));
    });
  });

  group('warpPerspective', () {
    test('flattens the page to its own size', () {
      final image = syntheticPage();
      final quad = detectDocumentQuad(image);

      final flat = warpPerspective(image, quad);

      expect(flat.width, closeTo(180, 8));
      expect(flat.height, closeTo(140, 8));
      final corner = flat.luminanceAt(0, 0);
      expect(corner, greaterThan(180));
    });

    test('keeps dark text lines on a bright page', () {
      final image = syntheticPage();
      final quad = detectDocumentQuad(image);
      final flat = warpPerspective(image, quad);

      var dark = 0;
      var bright = 0;
      for (var y = 0; y < flat.height; y++) {
        for (var x = 0; x < flat.width; x++) {
          final luminance = flat.luminanceAt(x, y);
          if (luminance < 80) dark++;
          if (luminance > 180) bright++;
        }
      }

      expect(dark, greaterThan(flat.pixelCount ~/ 20));
      expect(bright, greaterThan(flat.pixelCount ~/ 2));
    });

    test('scales down when the output exceeds the limit', () {
      final image = syntheticPage(width: 1400, height: 1000, pageLeft: 100,
          pageTop: 100, pageRight: 1300, pageBottom: 900);
      final quad = detectDocumentQuad(image,
          options: const EdgeDetectionOptions(detectionSize: 900));

      final flat = warpPerspective(image, quad, maxDimension: 400);

      expect(flat.width, lessThanOrEqualTo(400));
      expect(flat.height, lessThanOrEqualTo(400));
    });
  });

  group('enhanceImage', () {
    test('black and white output contains only ink and paper', () {
      final flat = warpPerspective(
        syntheticPage(),
        detectDocumentQuad(syntheticPage()),
      );

      final result = enhanceImage(flat, ScanFilter.blackWhite);

      for (var i = 0; i < result.pixels.length; i += 4) {
        expect(result.pixels[i], anyOf(0, 255));
      }
    });

    test('grayscale output has equal channels', () {
      final flat = warpPerspective(
        syntheticPage(),
        detectDocumentQuad(syntheticPage()),
      );

      final result = enhanceImage(flat, ScanFilter.grayscale);

      for (var i = 0; i < result.pixels.length; i += 4) {
        expect(result.pixels[i], result.pixels[i + 1]);
        expect(result.pixels[i + 1], result.pixels[i + 2]);
      }
    });

    test('flattens a lighting gradient across the page', () {
      final image = syntheticPage();
      // Darken the right half, as if a shadow fell on the page.
      for (var y = 0; y < image.height; y++) {
        for (var x = image.width ~/ 2; x < image.width; x++) {
          final i = image.indexOf(x, y);
          image.pixels[i] = (image.pixels[i] * 0.55).round();
          image.pixels[i + 1] = (image.pixels[i + 1] * 0.55).round();
          image.pixels[i + 2] = (image.pixels[i + 2] * 0.55).round();
        }
      }

      final flat = warpPerspective(
        image,
        const DocumentQuad(
          ScanPoint(60, 40),
          ScanPoint(240, 40),
          ScanPoint(240, 180),
          ScanPoint(60, 180),
        ),
      );
      final result = enhanceImage(flat, ScanFilter.grayscale);

      // Paper on both halves should end up close to white.
      final left = result.luminanceAt(flat.width ~/ 8, flat.height ~/ 8);
      final right = result.luminanceAt(flat.width * 7 ~/ 8, flat.height ~/ 8);
      expect(left, greaterThan(200));
      expect(right, greaterThan(200));
    });
  });

  group('DocumentScanner', () {
    test('runs detect, flatten and enhance in one call', () {
      final scanner = const DocumentScanner();
      final result = scanner.processImage(syntheticPage());

      expect(result.edgesDetected, isTrue);
      expect(result.image.width, greaterThan(100));
      expect(result.image.height, greaterThan(100));
      expect(result.quad.isConvex, isTrue);
    });

    test('marks the full-image fallback as not detected', () {
      final width = 200;
      final height = 150;
      final pixels = List<int>.filled(width * height * 4, 100).toList();
      final image = ScanImage(
        width: width,
        height: height,
        pixels: Uint8List.fromList(pixels),
      );

      final result = const DocumentScanner().processImage(image);

      expect(result.edgesDetected, isFalse);
      expect(result.image.width, width);
    });

    test('a manual quad wins over detection', () {
      final image = syntheticPage();
      const manual = DocumentQuad(
        ScanPoint(70, 50),
        ScanPoint(230, 50),
        ScanPoint(230, 170),
        ScanPoint(70, 170),
      );

      final result = const DocumentScanner().processImage(
        image,
        manualQuad: manual,
      );

      expect(result.quad, manual);
      expect(result.image.width, closeTo(160, 4));
      expect(result.edgesDetected, isTrue);
    });
  });

  group('quality improvements', () {
    const page = DocumentQuad(
      ScanPoint(60, 40),
      ScanPoint(240, 40),
      ScanPoint(240, 180),
      ScanPoint(60, 180),
    );

    test('warping the full image reproduces the source pixels', () {
      final image = syntheticPage();

      final flat = warpPerspective(image, DocumentQuad.fullImage(image));

      expect(flat.width, image.width);
      expect(flat.height, image.height);
      for (var i = 0; i < image.pixels.length; i += 4) {
        expect((image.pixels[i] - flat.pixels[i]).abs(), lessThanOrEqualTo(1));
      }
    });

    test('black-and-white keeps text readable under a shadow', () {
      final image = syntheticPage();
      for (var y = 0; y < image.height; y++) {
        for (var x = image.width ~/ 2; x < image.width; x++) {
          final i = image.indexOf(x, y);
          for (var c = 0; c < 3; c++) {
            image.pixels[i + c] = (image.pixels[i + c] * 0.55).round();
          }
        }
      }

      final flat = warpPerspective(image, page);
      final result = enhanceImage(flat, ScanFilter.blackWhite);

      var textDark = 0;
      var textTotal = 0;
      for (var y = 8; y < 12; y++) {
        for (var x = 20; x < flat.width - 20; x++) {
          textTotal++;
          if (result.luminanceAt(x, y) < 128) textDark++;
        }
      }
      expect(textDark / textTotal, greaterThan(0.6));

      var paperDark = 0;
      var paperTotal = 0;
      for (var y = 1; y < 6; y++) {
        for (var x = 20; x < flat.width - 20; x++) {
          paperTotal++;
          if (result.luminanceAt(x, y) < 128) paperDark++;
        }
      }
      expect(paperDark / paperTotal, lessThan(0.05));
    });

    test('enhanced colour removes a colour cast from the paper', () {
      final image = syntheticPage();
      for (var i = 0; i < image.pixels.length; i += 4) {
        image.pixels[i + 2] = (image.pixels[i + 2] * 0.7).round();
      }

      final flat = warpPerspective(image, page);
      final result = enhanceImage(flat, ScanFilter.enhancedColor);

      final i = result.indexOf(40, 3);
      expect(result.pixels[i], greaterThan(220));
      expect(result.pixels[i + 1], greaterThan(220));
      expect(result.pixels[i + 2], greaterThan(220));
      expect((result.pixels[i] - result.pixels[i + 2]).abs(), lessThan(20));
    });

    test('enhanced colour keeps dark text on a bright page', () {
      final flat = warpPerspective(syntheticPage(), page);
      final result = enhanceImage(flat, ScanFilter.enhancedColor);

      final text = result.luminanceAt(60, 9);
      final paper = result.luminanceAt(40, 3);

      expect(text, lessThan(120));
      expect(paper, greaterThan(200));
    });
  });
}
