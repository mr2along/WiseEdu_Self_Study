import 'dart:math';
import 'dart:ui';

/// Mặt đất dùng [Offset] theo mét: x về phía đông, y về phía bắc. Góc tính
/// bằng radian, ngược chiều kim đồng hồ từ hướng đông.
const east = 0.0;
const north = pi / 2;
const west = pi;
const south = -pi / 2;

Offset unit(double angle) => Offset(cos(angle), sin(angle));

/// Vectơ vuông góc, chỉ sang bên trái của [v].
Offset leftOf(Offset v) => Offset(-v.dy, v.dx);

double dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

double wrapAngle(double a) => atan2(sin(a), cos(a));

/// Đa giác trên mặt đất, đỉnh đã xếp ngược chiều kim đồng hồ.
class Polygon {
  Polygon(List<Offset> points)
    : points = _area(points) < 0 ? points.reversed.toList() : points {
    var box = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      box = box.expandToInclude(Rect.fromPoints(p, p));
    }
    bounds = box;
  }

  factory Polygon.rect(double x1, double y1, double x2, double y2) => Polygon([
    Offset(min(x1, x2), min(y1, y2)),
    Offset(max(x1, x2), min(y1, y2)),
    Offset(max(x1, x2), max(y1, y2)),
    Offset(min(x1, x2), max(y1, y2)),
  ]);

  /// Nửa vành khăn từ góc [from], quét nửa vòng ngược chiều kim đồng hồ.
  factory Polygon.halfRing(
    Offset center,
    double inner,
    double outer,
    double from,
  ) {
    const steps = 28;
    Offset at(double r, int i) => center + unit(from + pi * i / steps) * r;
    return Polygon([
      for (var i = 0; i <= steps; i++) at(outer, i),
      for (var i = steps; i >= 0; i--) at(inner, i),
    ]);
  }

  final List<Offset> points;
  late final Rect bounds;

  static double _area(List<Offset> p) {
    var sum = 0.0;
    for (var i = 0; i < p.length; i++) {
      final a = p[i], b = p[(i + 1) % p.length];
      sum += a.dx * b.dy - b.dx * a.dy;
    }
    return sum / 2;
  }

  bool contains(Offset p) {
    if (p.dx < bounds.left ||
        p.dx > bounds.right ||
        p.dy < bounds.top ||
        p.dy > bounds.bottom) {
      return false;
    }
    var inside = false;
    for (var i = 0, j = points.length - 1; i < points.length; j = i++) {
      final a = points[i], b = points[j];
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }

  double distanceToEdge(Offset p) {
    var best = double.infinity;
    for (var i = 0; i < points.length; i++) {
      best = min(
        best,
        distanceToSegment(p, points[i], points[(i + 1) % points.length]),
      );
    }
    return best;
  }
}

double distanceToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len = ab.distanceSquared;
  final t = len == 0 ? 0.0 : (dot(p - a, ab) / len).clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

/// Hợp của nhiều đa giác, dùng làm vùng xe được phép đi.
class Region {
  Region(this.parts);

  final List<Polygon> parts;

  bool contains(Offset p) => parts.any((e) => e.contains(p));

  /// Khoảng cách ra ngoài vùng, bằng 0 nếu đang ở trong.
  double outside(Offset p) => contains(p)
      ? 0
      : parts.fold(double.infinity, (d, e) => min(d, e.distanceToEdge(p)));

  /// Các đoạn viền ngoài, đã bỏ cạnh chung giữa hai đa giác. Phía trong vùng
  /// luôn ở bên trái của đoạn.
  List<(Offset, Offset)> outline() {
    const step = 0.25;
    final result = <(Offset, Offset)>[];
    for (final part in parts) {
      final n = part.points.length;
      for (var i = 0; i < n; i++) {
        final a = part.points[i], b = part.points[(i + 1) % n];
        final length = (b - a).distance;
        final count = max(1, (length / step).round());
        final out = leftOf((b - a) / length) * -0.05;
        int? start;
        for (var k = 0; k <= count; k++) {
          final open =
              k < count &&
              !parts.any(
                (e) =>
                    !identical(e, part) &&
                    e.contains(Offset.lerp(a, b, (k + 0.5) / count)! + out),
              );
          if (open) {
            start ??= k;
          } else if (start != null) {
            result.add((
              Offset.lerp(a, b, start / count)!,
              Offset.lerp(a, b, k / count)!,
            ));
            start = null;
          }
        }
      }
    }
    return result;
  }
}
