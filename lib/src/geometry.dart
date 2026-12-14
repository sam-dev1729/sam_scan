import 'dart:math' as math;

import 'scan_image.dart';

/// A point in image coordinates, with the origin at the top-left corner and
/// the y axis pointing down.
class ScanPoint {
  /// Creates a point.
  const ScanPoint(this.x, this.y);

  /// Horizontal position.
  final double x;

  /// Vertical position.
  final double y;

  /// Euclidean distance to [other].
  double distanceTo(ScanPoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  bool operator ==(Object other) =>
      other is ScanPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'ScanPoint($x, $y)';
}

/// The four corners of a document, ordered clockwise from the top-left.
class DocumentQuad {
  /// Creates a quad from its corners in clockwise order.
  const DocumentQuad(this.topLeft, this.topRight, this.bottomRight, this.bottomLeft);

  /// Corner nearest to the image origin.
  final ScanPoint topLeft;

  /// Corner to the right of [topLeft].
  final ScanPoint topRight;

  /// Corner furthest from the image origin.
  final ScanPoint bottomRight;

  /// Corner below [topLeft].
  final ScanPoint bottomLeft;

  /// Corners in clockwise order: top-left, top-right, bottom-right, bottom-left.
  List<ScanPoint> get corners => [topLeft, topRight, bottomRight, bottomLeft];

  /// The quad covering the whole image.
  factory DocumentQuad.fullImage(ScanImage image) => DocumentQuad(
        const ScanPoint(0, 0),
        ScanPoint(image.width.toDouble(), 0),
        ScanPoint(image.width.toDouble(), image.height.toDouble()),
        ScanPoint(0, image.height.toDouble()),
      );

  /// Absolute area inside the polygon (shoelace formula).
  double get area {
    final points = corners;
    var sum = 0.0;
    for (var i = 0; i < points.length; i++) {
      final current = points[i];
      final next = points[(i + 1) % points.length];
      sum += current.x * next.y - next.x * current.y;
    }
    return sum.abs() / 2;
  }

  /// Whether the corners form a convex polygon in clockwise order.
  bool get isConvex {
    final points = corners;
    int? lastCrossSign;
    for (var i = 0; i < points.length; i++) {
      final a = points[i];
      final b = points[(i + 1) % points.length];
      final c = points[(i + 2) % points.length];
      final cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
      if (cross == 0) return false;
      final sign = cross > 0 ? 1 : -1;
      if (lastCrossSign != null && sign != lastCrossSign) return false;
      lastCrossSign = sign;
    }
    return true;
  }

  /// Whether every corner lies within an image of [width] x [height].
  bool isInside(int width, int height) => corners.every(
        (p) => p.x >= 0 && p.y >= 0 && p.x <= width && p.y <= height,
      );
}
