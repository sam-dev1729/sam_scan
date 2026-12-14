import 'dart:math' as math;
import 'dart:typed_data';

import 'filters.dart';
import 'geometry.dart';
import 'scan_image.dart';

/// Tuning values for [detectDocumentQuad].
class EdgeDetectionOptions {
  /// Creates detection options.
  const EdgeDetectionOptions({
    this.detectionSize = 480,
    this.minAreaRatio = 0.15,
    this.blurRadius = 2,
  });

  /// The longest side of the working image used for detection. Detection runs
  /// on a downscaled copy to stay fast on large camera photos.
  final int detectionSize;

  /// Minimum share of the image area the document must cover to be accepted.
  final double minAreaRatio;

  /// Blur radius applied before thresholding, to suppress sensor noise.
  final int blurRadius;
}

/// Finds the largest bright, roughly rectangular region (the document) in
/// [image].
///
/// The returned corners are in the coordinates of [image]. When nothing
/// convincing is found, the full-image quad is returned so the caller can let
/// the user adjust the corners by hand.
DocumentQuad detectDocumentQuad(
  ScanImage image, {
  EdgeDetectionOptions options = const EdgeDetectionOptions(),
}) {
  final fullImage = DocumentQuad.fullImage(image);
  final scale = math.min(1.0, options.detectionSize / math.max(image.width, image.height));
  final smallWidth = math.max(1, (image.width * scale).round());
  final smallHeight = math.max(1, (image.height * scale).round());

  // Downscale and convert to grayscale in one pass.
  final small = Uint8List(smallWidth * smallHeight);
  for (var y = 0; y < smallHeight; y++) {
    final sourceY = ((y + 0.5) / scale - 0.5).round().clamp(0, image.height - 1);
    for (var x = 0; x < smallWidth; x++) {
      final sourceX = ((x + 0.5) / scale - 0.5).round().clamp(0, image.width - 1);
      small[y * smallWidth + x] = image.luminanceAt(sourceX, sourceY);
    }
  }

  final blurred = boxBlur(small, smallWidth, smallHeight, options.blurRadius);
  final mask = brightMask(blurred, otsuThreshold(blurred));

  final component = _largestComponent(mask, smallWidth, smallHeight);
  if (component == null) return fullImage;

  final totalPixels = smallWidth * smallHeight;
  if (component.size < options.minAreaRatio * totalPixels) return fullImage;

  // The extreme points along the two diagonals approximate the corners of a
  // rotated rectangle.
  _Point pointOf(int index) => _Point(index % smallWidth, index ~/ smallWidth);

  var topLeft = pointOf(component.pixels.first);
  var topRight = topLeft;
  var bottomRight = topLeft;
  var bottomLeft = topLeft;
  for (final index in component.pixels) {
    final point = pointOf(index);
    if (point.x + point.y < topLeft.x + topLeft.y) topLeft = point;
    if (point.x - point.y > topRight.x - topRight.y) topRight = point;
    if (point.x + point.y > bottomRight.x + bottomRight.y) bottomRight = point;
    if (point.x - point.y < bottomLeft.x - bottomLeft.y) bottomLeft = point;
  }

  ScanPoint toSource(_Point point) => ScanPoint(
        (point.x + 0.5) / scale,
        (point.y + 0.5) / scale,
      );

  final quad = DocumentQuad(
    toSource(topLeft),
    toSource(topRight),
    toSource(bottomRight),
    toSource(bottomLeft),
  );

  final imageArea = image.width * image.height;
  if (!quad.isConvex ||
      !quad.isInside(image.width, image.height) ||
      quad.area < options.minAreaRatio * imageArea ||
      quad.area > 0.98 * imageArea) {
    return fullImage;
  }

  return quad;
}

/// One accepted connected component and the pixel indices it contains.
class _Component {
  _Component(this.pixels);

  final List<int> pixels;

  int get size => pixels.length;
}

class _Point {
  const _Point(this.x, this.y);

  final int x;
  final int y;
}

/// Finds the largest 4-connected component of set pixels in [mask].
_Component? _largestComponent(Uint8List mask, int width, int height) {
  final visited = Uint8List(width * height);
  final queue = Int32List(width * height);
  var best = <int>[];

  for (var start = 0; start < mask.length; start++) {
    if (mask[start] == 0 || visited[start] == 1) continue;

    var head = 0;
    var tail = 0;
    queue[tail++] = start;
    visited[start] = 1;
    final component = <int>[];

    while (head < tail) {
      final index = queue[head++];
      component.add(index);
      final x = index % width;
      final y = index ~/ width;

      if (x > 0 && mask[index - 1] == 1 && visited[index - 1] == 0) {
        visited[index - 1] = 1;
        queue[tail++] = index - 1;
      }
      if (x < width - 1 && mask[index + 1] == 1 && visited[index + 1] == 0) {
        visited[index + 1] = 1;
        queue[tail++] = index + 1;
      }
      if (y > 0 && mask[index - width] == 1 && visited[index - width] == 0) {
        visited[index - width] = 1;
        queue[tail++] = index - width;
      }
      if (y < height - 1 &&
          mask[index + width] == 1 &&
          visited[index + width] == 0) {
        visited[index + width] = 1;
        queue[tail++] = index + width;
      }
    }

    if (component.length > best.length) best = component;
  }

  return best.isEmpty ? null : _Component(best);
}
