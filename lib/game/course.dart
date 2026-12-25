import 'dart:math';
import 'dart:ui';

import 'car.dart';
import 'geometry.dart';

/// Vạch ngang đường. [direction] là hướng xe chạy qua vạch.
class Gate {
  const Gate(this.center, this.direction, this.halfWidth);

  final Offset center;
  final double direction;
  final double halfWidth;

  /// Khoảng cách từ [p] tới vạch, dương khi chưa tới, âm khi đã qua.
  double gap(Offset p) => -dot(p - center, unit(direction));

  bool covers(Offset p) =>
      dot(p - center, leftOf(unit(direction))).abs() <= halfWidth;

  (Offset, Offset) get ends {
    final n = leftOf(unit(direction)) * halfWidth;
    return (center + n, center - n);
  }
}

enum LessonKind {
  start,
  pedestrian,
  slope,
  tracks,
  junction,
  winding,
  parkIn,
  parkSide,
  railway,
  gears,
  finish,
}

class Lesson {
  const Lesson({
    required this.number,
    required this.kind,
    required this.title,
    required this.hint,
    required this.begin,
    required this.end,
    this.stop,
    this.sign,
  });

  final int number;
  final LessonKind kind;
  final String title;
  final String hint;

  /// Bài bắt đầu khi đầu xe qua vạch này.
  final Gate begin;
  final Gate end;
  final Gate? stop;

  /// Chỗ cắm biển tên bài, bên phải đường.
  final Offset? sign;

  /// Bài có hình giới hạn: bánh đè vạch bị trừ điểm.
  bool get isFigure => switch (kind) {
    LessonKind.tracks ||
    LessonKind.winding ||
    LessonKind.parkIn ||
    LessonKind.parkSide => true,
    _ => false,
  };
}

/// Sân sa hình minh họa. Kích thước từng hình tính theo xe [Car] bằng công
/// thức của QCVN 15:2026/BCA (giống QCVN 40:2024/BGTVT); thứ tự và vị trí các bài mỗi sân mỗi khác.
abstract final class Course {
  static const a = Car.length;
  static const b = Car.width;

  // Đường vòng vuông góc và quanh co.
  static const laneWidth = 2.2 * b;
  static const outerRadius = 5.1 + 1.2;
  static const innerRadius = outerRadius - laneWidth;
  static const _bend = (outerRadius + innerRadius) / 2;

  // Dốc lên 15 m, cao 10 %, đỉnh dài 10 m, vạch dừng cách chân dốc trên 6 m.
  static const slopeFoot = 45.0;
  static const slopeStop = 53.0;
  static const slopeTop = 60.0;
  static const slopeEnd = 70.0;
  static const slopeBottom = 85.0;
  static const slopeHeight = 1.5;

  // Vệt bánh xe: rộng 0,4 m, dài bằng xe.
  static const stripStart = 12.0;
  static const stripEnd = stripStart + a;
  static const stripY = 95.12;
  static const stripHalf = 0.2;

  static const _lane4 = 95.87;
  static const _half = laneWidth / 2;
  static const _corner = 21.0;

  /// Hai góc vuông cách nhau 2a, tính giữa hai làn.
  static const _lane4b = _lane4 - 2 * a;
  static const _roadC = _lane4b;

  static const junctionY = _roadC;
  static const junction = Offset(60, junctionY);
  static const _entryX = 58.0;
  static const _entryY = 66.0;
  static const _exitX = _entryX - 4 * _bend;

  static const _laneWest = 38.0;
  static const laneEast = _laneWest + 1.2 * a;

  /// Ô ghép dọc: dài a + 1, rộng b + 0,6.
  static final parkIn = Polygon.rect(
    _laneWest - a - 1,
    45 - (b + 0.6) / 2,
    _laneWest,
    45 + (b + 0.6) / 2,
  );

  /// Ô ghép ngang: dài 3a/2, rộng 5b/4.
  static final parkSide = Polygon.rect(
    _laneWest - 1.25 * b,
    18,
    _laneWest,
    18 + 1.5 * a,
  );

  static final bendA = const Offset(_entryX - _bend, _entryY);
  static final bendB = const Offset(_entryX - 3 * _bend, _entryY);

  static final region = Region([
    Polygon.rect(-3.5, -10, 3.5, 100),
    Polygon.rect(-3.5, 92, 10, 100),
    Polygon.rect(10, _lane4 - _half, _corner + _half, _lane4 + _half),
    Polygon.rect(_corner - _half, _lane4b - _half, _corner + _half, _lane4),
    Polygon.rect(_corner - _half, _lane4b - _half, 32, _lane4b + _half),
    Polygon.rect(32, _roadC - 4, 64, _roadC + 4),
    Polygon.rect(56, 72, 64, _roadC),
    Polygon.rect(_entryX - _half, _entryY, _entryX + _half, 72),
    Polygon.halfRing(bendA, innerRadius, outerRadius, pi),
    Polygon.halfRing(bendB, innerRadius, outerRadius, 0),
    Polygon.rect(_exitX - _half, 60, _exitX + _half, _entryY),
    Polygon.rect(_laneWest, 12, laneEast, 60),
    parkIn,
    parkSide,
    Polygon.rect(37, -24, 44, 12),
    Polygon.rect(-27, -24, 44, -17),
    Polygon.rect(-27, -24, -20, 110),
  ]);

  /// Hai nhánh ngã tư không thuộc lộ trình.
  static final wrongWay = Region([
    Polygon.rect(56, _roadC + 4, 64, _roadC + 20),
    Polygon.rect(64, _roadC - 4, 80, _roadC + 4),
  ]);

  static double height(Offset p) {
    if (p.dx.abs() > 5 || p.dy < slopeFoot || p.dy > slopeBottom) return 0;
    if (p.dy < slopeTop) {
      return (p.dy - slopeFoot) / (slopeTop - slopeFoot) * slopeHeight;
    }
    if (p.dy < slopeEnd) return slopeHeight;
    return (slopeBottom - p.dy) / (slopeBottom - slopeEnd) * slopeHeight;
  }

  static const lightY = _roadC - 5;

  /// Ray ngoài cùng ở 23,4; vạch dừng phải cách ít nhất 5 m.
  static const railStop = 28.5;
  static const gearUp = 15.0;
  static const gearDown = 40.0;

  static const lessons = <Lesson>[
    Lesson(
      number: 1,
      kind: LessonKind.start,
      title: 'Xuất phát',
      hint: 'Thắt dây, bật xi nhan trái rồi đi. Qua vạch 5 m thì tắt.',
      begin: Gate(Offset(0, 0), north, 3.5),
      end: Gate(Offset(0, 8), north, 3.5),
      sign: Offset(5, 1),
    ),
    Lesson(
      number: 2,
      kind: LessonKind.pedestrian,
      title: 'Nhường người đi bộ',
      hint: 'Dừng trước vạch, cách không quá 50 cm.',
      begin: Gate(Offset(0, 18), north, 3.5),
      stop: Gate(Offset(0, 30), north, 3.5),
      end: Gate(Offset(0, 34), north, 3.5),
      sign: Offset(5, 24),
    ),
    Lesson(
      number: 3,
      kind: LessonKind.slope,
      title: 'Dừng và khởi hành ngang dốc',
      hint: 'Dừng cách vạch không quá 50 cm, đi tiếp trong 30 giây, đừng tụt dốc.',
      begin: Gate(Offset(0, 42), north, 3.5),
      stop: Gate(Offset(0, slopeStop), north, 3.5),
      end: Gate(Offset(0, slopeEnd), north, 3.5),
      sign: Offset(5, 43),
    ),
    Lesson(
      number: 4,
      kind: LessonKind.tracks,
      title: 'Vệt bánh xe, đường vuông góc',
      hint: 'Hai bánh bên phải lọt trong vệt, rồi rẽ phải và rẽ trái.',
      begin: Gate(Offset(10, _lane4), east, _half),
      end: Gate(Offset(32, _lane4b), east, _half),
      sign: Offset(9.5, 90.5),
    ),
    Lesson(
      number: 5,
      kind: LessonKind.junction,
      title: 'Qua ngã tư có đèn',
      hint: 'Bật xi nhan phải, chờ đèn xanh rồi rẽ phải.',
      begin: Gate(Offset(39, _roadC), east, 4),
      stop: Gate(Offset(51, _roadC - 2), east, 2),
      end: Gate(Offset(60, 80), south, 4),
      sign: Offset(39, _roadC - 5.5),
    ),
    Lesson(
      number: 6,
      kind: LessonKind.winding,
      title: 'Đường vòng quanh co',
      hint: 'Đi chậm, bám giữa đường, không để bánh đè vạch.',
      begin: Gate(Offset(_entryX, 72), south, _half),
      end: Gate(Offset(_exitX, 60), south, _half),
      sign: Offset(54.5, 74),
    ),
    Lesson(
      number: 7,
      kind: LessonKind.parkIn,
      title: 'Ghép xe dọc',
      hint: 'Đi quá ô bên phải rồi lùi vào. Dừng gọn trong ô, chờ báo mới ra.',
      begin: Gate(Offset(40.6, 54), south, 2.64),
      end: Gate(Offset(40.6, 37.5), south, 2.64),
      sign: Offset(36.6, 53),
    ),
    Lesson(
      number: 8,
      kind: LessonKind.parkSide,
      title: 'Ghép xe ngang',
      hint: 'Đi quá ô, lùi song song vào. Dừng gọn trong ô, chờ báo mới ra.',
      begin: Gate(Offset(40.6, 33), south, 2.64),
      end: Gate(Offset(40.6, 12), south, 2.64),
      sign: Offset(36.6, 32),
    ),
    Lesson(
      number: 9,
      kind: LessonKind.railway,
      title: 'Dừng trước đường sắt',
      hint: 'Dừng trước vạch, cách không quá 50 cm.',
      begin: Gate(Offset(34, -20.5), west, 3.5),
      stop: Gate(Offset(railStop, -20.5), west, 3.5),
      end: Gate(Offset(18, -20.5), west, 3.5),
      sign: Offset(33, -15.5),
    ),
    Lesson(
      number: 10,
      kind: LessonKind.gears,
      title: 'Thay đổi số trên đường bằng',
      hint: 'Qua biển 1: lên số 2, trên 24 km/h. Qua biển 2: về số 1, dưới 24.',
      begin: Gate(Offset(-23.5, 0), north, 3.5),
      end: Gate(Offset(-23.5, 65), north, 3.5),
      sign: Offset(-18.5, 0),
    ),
    Lesson(
      number: 11,
      kind: LessonKind.finish,
      title: 'Kết thúc',
      hint: 'Bật xi nhan phải rồi cho xe qua vạch.',
      begin: Gate(Offset(-23.5, 80), north, 3.5),
      end: Gate(Offset(-23.5, 95), north, 3.5),
      sign: Offset(-18.5, 82),
    ),
  ];

  /// Vị trí đầu xe và hướng khi luyện riêng từng bài.
  static (Offset, double) spawn(int number) => switch (number) {
    1 => (const Offset(1.75, -1), north),
    2 => (const Offset(1.75, 14), north),
    3 => (const Offset(1.75, 40), north),
    4 => (const Offset(7, _lane4), east),
    5 => (const Offset(37, _roadC - 2), east),
    6 => (const Offset(_entryX, 76), south),
    7 => (const Offset(40.6, 56), south),
    8 => (const Offset(40.6, 34.5), south),
    9 => (const Offset(37, -18.75), west),
    10 => (const Offset(-21.75, -4), north),
    _ => (const Offset(-21.75, 76), north),
  };
}
