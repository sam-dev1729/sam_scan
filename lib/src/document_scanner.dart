import 'dart:typed_data';

import 'edge_detection.dart';
import 'enhance.dart';
import 'geometry.dart';
import 'image_codec.dart';
import 'perspective.dart';
import 'scan_image.dart';

/// The result of scanning one photo.
class ScanResult {
  /// Creates a scan result.
  const ScanResult({
    required this.image,
    required this.quad,
    required this.edgesDetected,
  });

  /// The flat, enhanced page.
  final ScanImage image;

  /// The document corners found in the source photo.
  final DocumentQuad quad;

  /// Whether the corners were detected (or supplied) rather than falling back
  /// to the whole photo.
  final bool edgesDetected;
}

/// Finds the document in a photo, flattens it and improves its readability.
///
/// Everything runs on plain pixel buffers; there is no dependency on Google
/// services, native libraries or platform channels, so the same logic works on
/// every device.
class DocumentScanner {
  /// Creates a scanner with the given defaults.
  const DocumentScanner({
    this.edgeOptions = const EdgeDetectionOptions(),
    this.maxOutputDimension = 2000,
    this.defaultFilter = ScanFilter.enhancedColor,
  });

  /// Detection tuning used when no manual corners are supplied.
  final EdgeDetectionOptions edgeOptions;

  /// Longest side of the output image. Larger inputs are scaled down.
  final int maxOutputDimension;

  /// Filter applied when the caller does not pass one.
  final ScanFilter defaultFilter;

  /// Processes a raw image.
  ///
  /// [manualQuad] overrides edge detection when the user adjusted the corners
  /// by hand. [filter] overrides [defaultFilter] for this call.
  ScanResult processImage(
    ScanImage source, {
    DocumentQuad? manualQuad,
    ScanFilter? filter,
  }) {
    final quad = manualQuad ?? detectDocumentQuad(source, options: edgeOptions);
    final detected = manualQuad != null ||
        !_isSameQuad(quad, DocumentQuad.fullImage(source));
    final warped =
        warpPerspective(source, quad, maxDimension: maxOutputDimension);
    final enhanced = enhanceImage(warped, filter ?? defaultFilter);
    return ScanResult(
      image: enhanced,
      quad: quad,
      edgesDetected: detected,
    );
  }

  /// Decodes [input] (JPEG, PNG, ...) and processes it.
  Future<ScanResult> processBytes(
    Uint8List input, {
    DocumentQuad? manualQuad,
    ScanFilter? filter,
  }) async {
    final source = await decodeScanImage(input);
    return processImage(source, manualQuad: manualQuad, filter: filter);
  }

  /// Decodes [input], processes it and returns a PNG.
  Future<Uint8List> processToPng(
    Uint8List input, {
    DocumentQuad? manualQuad,
    ScanFilter? filter,
  }) async {
    final result = await processBytes(
      input,
      manualQuad: manualQuad,
      filter: filter,
    );
    return encodePng(result.image);
  }

  /// Whether both quads have the same corners, within rounding distance.
  bool _isSameQuad(DocumentQuad a, DocumentQuad b) {
    for (var i = 0; i < 4; i++) {
      if (a.corners[i].distanceTo(b.corners[i]) > 1.5) return false;
    }
    return true;
  }
}
