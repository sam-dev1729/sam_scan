/// Dependency-free document scanning and image enhancement.
///
/// The processing core works on plain RGBA buffers; the codec helpers in
/// `image_codec.dart` bridge to Flutter's engine (`dart:ui`).
library;

export 'src/document_scanner.dart';
export 'src/edge_detection.dart';
export 'src/enhance.dart';
export 'src/geometry.dart';
export 'src/image_codec.dart';
export 'src/jpeg_encoder.dart';
export 'src/perspective.dart';
export 'src/scan_image.dart';
