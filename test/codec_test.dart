import 'dart:typed_data';

import 'package:doc_scanner_kit/doc_scanner_kit.dart';
import 'package:flutter_test/flutter_test.dart';

import 'synthetic.dart';

void main() {
  testWidgets('processToPng round-trips an encoded page', (tester) async {
    await tester.runAsync(() async {
      final source = syntheticPage();
      final encoded = await encodePng(source);
      expect(encoded, isNotEmpty);

      final Uint8List output = await const DocumentScanner()
          .processToPng(encoded);
      expect(output, isNotEmpty);

      final decoded = await decodeScanImage(output);
      expect(decoded.width, closeTo(180, 10));
      expect(decoded.height, closeTo(140, 10));
    });
  });

  testWidgets('processBytes reports the detected corners', (tester) async {
    await tester.runAsync(() async {
      final encoded = await encodePng(syntheticPage());
      final result = await const DocumentScanner().processBytes(encoded);

      expect(result.edgesDetected, isTrue);
      expect(result.image.width, greaterThan(100));
    });
  });
}
