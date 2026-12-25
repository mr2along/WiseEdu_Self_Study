import 'dart:math';
import 'dart:ui';

import 'geometry.dart';

/// Kho hàng bên phải đường, xe vào ở đầu này và ra ở đầu kia.
class Depot {
  const Depot(this.name, this.at);

  final String name;

  /// Vị trí dọc theo quốc lộ, mét.
  final double at;

  static const half = 70.0;
  static const depth = 46.0;

  /// Dải cây chắn giữa lối vào và lối ra.
  static const hedge = 28.0;
  static const hedgeDepth = 13.0;

  /// Ô đỗ chạy song song với đường.
  static const bay = 28.0;
  static const bayHalfLength = 12.0;
  static const bayHalfWidth = 2.1;
}

/// Quốc lộ khép kín tự vẽ. Mỗi điểm được mô tả bằng quãng đường dọc theo tim
/// đường và khoảng cách sang phải, tính theo chiều người chơi chạy.
abstract final class Highway {
  static const step = 5.0;
  static const median = 1.1;
  static const laneLine = 4.9;
  static const roadEdge = 8.7;
  static const half = 10.5;

  /// Tim làn trong, làn ngoài và lề cho xe máy.
  static const inner = 3.0, outer = 6.8, shoulder = 9.6;

  static final List<Offset> _points = _trace();
  static final double length = _points.length * step;
  static final List<double> _headings = [
    for (var i = 0; i < _points.length; i++)
      (_points[(i + 1) % _points.length] -
              _points[(i - 1 + _points.length) % _points.length])
          .direction,
  ];

  static final List<Depot> depots = [
    for (final (i, name) in const [
      'Cần Thơ',
      'Vĩnh Long',
      'Mỹ Tho',
      'TP.HCM',
    ].indexed)
      Depot(name, ((0.06 + i * 0.25) * length / 10).round() * 10),
  ];

  /// Tim các con sông mà đường đi qua.
  static final List<double> rivers = [
    for (final part in const [0.18, 0.68]) (part * length / 10).round() * 10,
  ];
  static const riverHalf = 45.0;

  static List<Offset> _trace() {
    Offset raw(double t) =>
        unit(t) *
        1000 *
        (1 +
            0.15 * cos(2 * t + 0.6) +
            0.07 * cos(3 * t) +
            0.02 * cos(5 * t + 1) +
            0.009 * cos(8 * t));
    // Chia lại để các điểm cách đều nhau.
    const n = 20000;
    final marks = [0.0];
    var last = raw(0);
    for (var i = 1; i <= n; i++) {
      final p = raw(2 * pi * i / n);
      marks.add(marks.last + (p - last).distance);
      last = p;
    }
    final count = marks.last ~/ 10 * 2;
    final result = <Offset>[];
    var k = 0;
    for (var i = 0; i < count; i++) {
      final s = marks.last * i / count;
      while (marks[k + 1] < s) {
        k++;
      }
      result.add(
        raw(2 * pi * (k + (s - marks[k]) / (marks[k + 1] - marks[k])) / n),
      );
    }
    return result;
  }

  static double wrap(double s) => s % length;

  /// Quãng ngắn nhất có dấu từ [from] tới [to].
  static double gap(double from, double to) {
    final d = (to - from) % length;
    return d > length / 2 ? d - length : d;
  }

  static double heading(double s) {
    final x = wrap(s) / step;
    final i = x.floor() % _points.length;
    final a = _headings[i], b = _headings[(i + 1) % _points.length];
    return a + wrapAngle(b - a) * (x - x.floor());
  }

  static Offset at(double s, double right) {
    final x = wrap(s) / step;
    final i = x.floor() % _points.length;
    final p = Offset.lerp(
      _points[i],
      _points[(i + 1) % _points.length],
      x - x.floor(),
    )!;
    return p - leftOf(unit(heading(s))) * right;
  }

  /// Đổi điểm [p] ra (dọc, phải). [near] là vị trí dọc gần đúng, nếu biết.
  static (double, double) locate(Offset p, [double? near]) {
    var best = 0;
    var distance = double.infinity;
    void see(int i) {
      final k = i % _points.length;
      final d = (_points[k] - p).distanceSquared;
      if (d < distance) {
        distance = d;
        best = k;
      }
    }

    if (near == null) {
      for (var i = 0; i < _points.length; i++) {
        see(i);
      }
    } else {
      final c = (wrap(near) / step).round();
      for (var i = c - 8; i <= c + 8; i++) {
        see(i);
      }
    }
    // Hai lần chiếu lên tiếp tuyến là đủ sát với đường cong thoải.
    var s = best * step;
    for (var k = 0; k < 2; k++) {
      s += dot(p - at(s, 0), unit(heading(s)));
    }
    return (wrap(s), -dot(p - at(s, 0), leftOf(unit(heading(s)))));
  }

  static Depot depotNear(double s) =>
      depots.reduce((a, b) => gap(a.at, s).abs() <= gap(b.at, s).abs() ? a : b);

  static bool town(double s) => gap(depotNear(s).at, s).abs() < 260;

  static int limit(double s) => town(s) ? 60 : 80;

  static bool river(double s) => rivers.any((r) => gap(r, s).abs() < riverHalf);

  /// Quãng cần đẩy (dọc, phải) để điểm trở lại phần được đi, null nếu đang ở
  /// trong. Xe chỉ chạy nửa đường bên phải và trong sân kho.
  static (double, double)? push(double s, double right) {
    if (right < median) return (0, median - right);
    if (right <= half) return null;
    final along = gap(depotNear(s).at, s);
    const r = Depot.half;
    if (along.abs() <= r) {
      if (right > Depot.depth) return (0, Depot.depth - right);
      if (along.abs() < Depot.hedge && right < Depot.hedgeDepth) {
        final options = [
          (0.0, half - right),
          (0.0, Depot.hedgeDepth - right),
          (along.sign * Depot.hedge - along, 0.0),
        ];
        return options.reduce(
          (a, b) => a.$1.abs() + a.$2.abs() <= b.$1.abs() + b.$2.abs() ? a : b,
        );
      }
      return null;
    }
    final back = along.sign * r - along;
    return back.abs() < right - half && right < Depot.depth
        ? (back, 0)
        : (0, half - right);
  }
}
