import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

import 'edge_detection.dart';
import 'enhance.dart';
import 'geometry.dart';
import 'image_codec.dart';
import 'jpeg_encoder.dart';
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

/// The encoded file format returned by [DocumentScanner.processToBytes].
enum ScanOutputFormat {
  /// Picks PNG for [ScanFilter.blackWhite] (a binary page compresses far
  /// better losslessly) and JPEG for the other filters.
  auto,

  /// Lossless, but large for colour photos.
  png,

  /// Lossy and much smaller; the usual choice for colour documents.
  jpeg,
}

/// Finds the document in a photo, flattens it and improves its readability.
///
/// Everything runs on plain pixel buffers; there is no dependency on Google
/// services, native libraries or platform channels, so the same logic works on
/// every device.
///
/// [processBytes], [processToBytes] and [processToPng] run the pixel pipeline
/// on a background isolate through Flutter's `compute`, so the UI stays
/// responsive for large photos. On the web, where isolates do not exist, the
/// work runs on the main isolate.
class DocumentScanner {
  /// Creates a scanner with the given defaults.
  const DocumentScanner({
    this.edgeOptions = const EdgeDetectionOptions(),
    this.maxOutputDimension = 2000,
    this.defaultFilter = ScanFilter.enhancedColor,
    this.outputFormat = ScanOutputFormat.auto,
    this.jpegQuality = 85,
  });

  /// Detection tuning used when no manual corners are supplied.
  final EdgeDetectionOptions edgeOptions;

  /// Longest side of the output image. Larger inputs are scaled down.
  final int maxOutputDimension;

  /// Filter applied when the caller does not pass one.
  final ScanFilter defaultFilter;

  /// Format used by [processToBytes] when the caller does not pass one.
  final ScanOutputFormat outputFormat;

  /// JPEG quality (1-100) used when the caller does not pass one.
  final int jpegQuality;

  /// Processes a raw image synchronously on the calling isolate.
  ///
  /// Use [processBytes] instead when the input is encoded data or when the
  /// work should stay off the UI isolate. [manualQuad] overrides edge
  /// detection when the user adjusted the corners by hand. [filter] overrides
  /// [defaultFilter] for this call.
  ScanResult processImage(
    ScanImage source, {
    DocumentQuad? manualQuad,
    ScanFilter? filter,
  }) {
    return _process(
      _ProcessRequest(
        source: source,
        manualQuad: manualQuad,
        filter: filter,
        edgeOptions: edgeOptions,
        maxOutputDimension: maxOutputDimension,
        defaultFilter: defaultFilter,
      ),
    );
  }

  /// Decodes [input] (JPEG, PNG, ...) and processes it on a background
  /// isolate.
  ///
  /// The decode and encode steps stay on the calling isolate because they use
  /// the Flutter engine; only the pixel work is moved off it.
  Future<ScanResult> processBytes(
    Uint8List input, {
    DocumentQuad? manualQuad,
    ScanFilter? filter,
  }) async {
    final source = await decodeScanImage(input);
    return compute(
      _processInBackground,
      _ProcessRequest(
        source: source,
        manualQuad: manualQuad,
        filter: filter,
        edgeOptions: edgeOptions,
        maxOutputDimension: maxOutputDimension,
        defaultFilter: defaultFilter,
      ),
    );
  }

  /// Decodes [input], processes it and returns encoded bytes in [format]
  /// (or [outputFormat] when omitted).
  ///
  /// With the default [ScanOutputFormat.auto] a colour or grayscale page is
  /// encoded as JPEG (several times smaller than PNG), while a
  /// [ScanFilter.blackWhite] page stays PNG because binary images compress far
  /// better losslessly. Pass `format: ScanOutputFormat.png` for a lossless
  /// result, and `quality` (1-100) to override [jpegQuality].
  Future<Uint8List> processToBytes(
    Uint8List input, {
    DocumentQuad? manualQuad,
    ScanFilter? filter,
    ScanOutputFormat? format,
    int? quality,
  }) async {
    final chosenFormat = format ?? outputFormat;
    final chosenFilter = filter ?? defaultFilter;
    final source = await decodeScanImage(input);
    final request = _ProcessRequest(
      source: source,
      manualQuad: manualQuad,
      filter: filter,
      edgeOptions: edgeOptions,
      maxOutputDimension: maxOutputDimension,
      defaultFilter: defaultFilter,
    );
    if (_usesJpeg(chosenFormat, chosenFilter)) {
      return compute(
        _processJpegInBackground,
        _JpegRequest(request, (quality ?? jpegQuality).clamp(1, 100)),
      );
    }
    final result = await compute(_processInBackground, request);
    return encodePng(result.image);
  }

  /// Encodes an already processed [image] using the same format rules as
  /// [processToBytes].
  ///
  /// Useful when the caller wants both the [ScanResult] (for example its
  /// `edgesDetected` flag) and the encoded file.
  Future<Uint8List> encodeImage(
    ScanImage image, {
    ScanFilter? filter,
    ScanOutputFormat? format,
    int? quality,
  }) async {
    final chosenFormat = format ?? outputFormat;
    final chosenFilter = filter ?? defaultFilter;
    if (_usesJpeg(chosenFormat, chosenFilter)) {
      return encodeJpeg(
        image,
        quality: (quality ?? jpegQuality).clamp(1, 100),
      );
    }
    return encodePng(image);
  }

  /// Whether [format] means JPEG for the given [filter].
  bool _usesJpeg(ScanOutputFormat format, ScanFilter filter) {
    return format == ScanOutputFormat.jpeg ||
        (format == ScanOutputFormat.auto && filter != ScanFilter.blackWhite);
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
}

/// The data needed to process one image on a background isolate.
class _ProcessRequest {
  const _ProcessRequest({
    required this.source,
    required this.manualQuad,
    required this.filter,
    required this.edgeOptions,
    required this.maxOutputDimension,
    required this.defaultFilter,
  });

  final ScanImage source;
  final DocumentQuad? manualQuad;
  final ScanFilter? filter;
  final EdgeDetectionOptions edgeOptions;
  final int maxOutputDimension;
  final ScanFilter defaultFilter;
}

/// The data needed to process and JPEG-encode one image off the main isolate.
class _JpegRequest {
  const _JpegRequest(this.request, this.quality);

  final _ProcessRequest request;
  final int quality;
}

/// Entry point for `compute`; must be a top-level function.
ScanResult _processInBackground(_ProcessRequest request) => _process(request);

/// Runs the pipeline and JPEG-encodes the result; top-level for `compute`.
Uint8List _processJpegInBackground(_JpegRequest request) {
  return encodeJpeg(_process(request.request).image, quality: request.quality);
}

/// Runs detect, flatten and enhance for one request.
ScanResult _process(_ProcessRequest request) {
  final source = request.source;
  final quad = request.manualQuad ??
      detectDocumentQuad(source, options: request.edgeOptions);
  final detected = request.manualQuad != null ||
      !_isSameQuad(quad, DocumentQuad.fullImage(source));
  final warped = warpPerspective(
    source,
    quad,
    maxDimension: request.maxOutputDimension,
  );
  final enhanced =
      enhanceImage(warped, request.filter ?? request.defaultFilter);
  return ScanResult(image: enhanced, quad: quad, edgesDetected: detected);
}

/// Whether both quads have the same corners, within rounding distance.
bool _isSameQuad(DocumentQuad a, DocumentQuad b) {
  for (var i = 0; i < 4; i++) {
    if (a.corners[i].distanceTo(b.corners[i]) > 1.5) return false;
  }
  return true;
}
