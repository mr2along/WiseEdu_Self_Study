import 'dart:math';
import 'dart:ui';

import 'package:gplx_tuhoc/game/car.dart';
import 'package:gplx_tuhoc/game/course.dart';
import 'package:gplx_tuhoc/game/course_session.dart';
import 'package:gplx_tuhoc/game/geometry.dart';
import 'package:gplx_tuhoc/game/session.dart';

/// Người lái máy: bám đường cho trước bằng ga, phanh và vô lăng như người thật.
class AutoDriver {
  AutoDriver(this.session, {this.onStep});

  final CourseSession session;
  final void Function()? onStep;
  Car get car => session.car;

  static const dt = 1 / 60;

  void tick() {
    session.step(dt);
    onStep?.call();
  }

  void _speed(double target) {
    final v = car.speed.abs();
    car
      ..throttle = v < target ? min(0.6, (target - v) * 0.8 + 0.12) : 0
      ..brake = v > target + 0.15 ? min(1, (v - target) * 0.5) : 0;
  }

  void _aim(Offset goal, {bool reverse = false}) {
    final r = goal - car.position;
    final forward = dot(r, car.direction);
    final right = -dot(r, leftOf(car.direction));
    final curvature = 2 * right / r.distanceSquared;
    assert(reverse ? forward < 0.5 : forward > -0.5);
    final want = (atan(curvature * Car.wheelbase) / Car.maxSteerAngle).clamp(
      -1.0,
      1.0,
    );
    // Vô lăng cần khoảng một giây để quay hết sang một bên.
    car.steer += (want - car.steer).clamp(-1.6 * dt, 1.6 * dt);
  }

  /// Chạy theo [path] tới khi trục sau cách điểm cuối dưới 15 cm hoặc
  /// [until] đúng.
  void follow(
    List<Offset> path, {
    double speed = 2.2,
    double lookahead = 1.6,
    bool reverse = false,
    bool Function()? until,
  }) {
    var length = 0.0;
    final marks = [0.0];
    for (var i = 1; i < path.length; i++) {
      length += (path[i] - path[i - 1]).distance;
      marks.add(length);
    }
    Offset at(double s) {
      if (s >= length) {
        final d = path.last - path[path.length - 2];
        return path.last + d / d.distance * (s - length);
      }
      var i = 1;
      while (marks[i] < s) {
        i++;
      }
      return Offset.lerp(
        path[i - 1],
        path[i],
        (s - marks[i - 1]) / (marks[i] - marks[i - 1]),
      )!;
    }

    var s = 0.0;
    for (var n = 0; n < 60 * 200 && !session.ended; n++) {
      while (s < length + 0.2 &&
          (at(s + 0.05) - car.position).distance <=
              (at(s) - car.position).distance) {
        s += 0.05;
      }
      if (until?.call() ?? s >= length - 0.1) return;
      _aim(at(s + lookahead), reverse: reverse);
      _speed(speed);
      tick();
    }
    if (!session.ended) throw StateError('Không tới được ${path.last}');
  }

  void stop() {
    while (!car.stopped && !session.ended) {
      car
        ..throttle = 0
        ..brake = 0.7;
      tick();
    }
  }

  void wait(double seconds) {
    for (var t = 0.0; t < seconds && !session.ended; t += dt) {
      car
        ..throttle = 0
        ..brake = 1;
      tick();
    }
  }

  /// Dừng khi đầu xe còn cách [gate] khoảng [gap].
  void stopAt(Gate gate, List<Offset> path, {double gap = 0.25}) {
    follow(path, until: () => gate.gap(car.frontPoint) < 1.6);
    follow(
      path,
      speed: 0.6,
      until: () => gate.gap(car.frontPoint) < gap + 0.06,
    );
    stop();
  }
}

List<Offset> arc(Offset c, double r, double from, double to) => [
  for (var i = 0; i <= 24; i++) c + unit(from + (to - from) * i / 24) * r,
];

Lesson lessonOf(LessonKind kind) =>
    Course.lessons.firstWhere((l) => l.kind == kind);

const _y4 = 95.87;
const _y5 = _y4 - 2 * Car.length;
const _bend = (Course.innerRadius + Course.outerRadius) / 2;
const _exitX = 58 - 4 * _bend;

void driveStart(AutoDriver d) {
  d.car
    ..belt = true
    ..engine = true
    ..handbrake = false
    ..signal = Signal.left
    ..shift(1);
  d.wait(0.5);
  d.follow(const [
    Offset(0, -6),
    Offset(0, 200),
  ], until: () => d.car.frontPoint.dy > 6);
  d.car.signal = Signal.none;
  d.follow(const [
    Offset(0, -6),
    Offset(0, 200),
  ], until: () => d.car.frontPoint.dy > 10);
}

const _roadA = [Offset(0, -6), Offset(0, 200)];

void drivePedestrian(AutoDriver d) {
  d.stopAt(lessonOf(LessonKind.pedestrian).stop!, _roadA);
  d.follow(_roadA, until: () => d.car.frontPoint.dy > 36);
}

void driveSlope(AutoDriver d) {
  d.stopAt(lessonOf(LessonKind.slope).stop!, _roadA);
  d.wait(1);
  d.follow(_roadA, until: () => d.car.frontPoint.dy > 70);
}

void driveTracks(AutoDriver d) => d.follow(
  [
    d.car.position,
    if (d.car.position.dx < 2) ...[
      const Offset(0, 90),
      ...arc(const Offset(5.87, 90), 5.87, pi, pi / 2),
    ],
    // Hai góc vuông, bán kính 3,8 m, giữa hai góc xe chạy thẳng một đoạn ngắn.
    ...arc(const Offset(17.2, _y4 - 3.8), 3.8, pi / 2, 0),
    ...arc(const Offset(24.8, _y5 + 3.6), 3.8, pi, 3 * pi / 2),
    const Offset(37, _y5 - 0.2),
  ],
  speed: 1,
  lookahead: 0.9,
);

void driveJunction(AutoDriver d) {
  final stop = lessonOf(LessonKind.junction).stop!;
  d.car.signal = Signal.right;
  final path = [
    d.car.position,
    const Offset(42, _y5 - 1.8),
    const Offset(52.5, _y5 - 1.8),
    ...arc(const Offset(52.5, _y5 - 7.3), 5.5, pi / 2, 0),
    const Offset(58, 76),
  ];
  d.stopAt(stop, path);
  // Đang xanh nhưng còn ít thời gian thì chờ lượt sau.
  final left = 42 - d.session.time % 45;
  var seen = d.session.lamp == LampColor.red || left > 15 && left <= 30;
  while (!seen || d.session.lamp != LampColor.green) {
    d.wait(0.1);
    seen |= d.session.lamp == LampColor.red;
  }
  d.follow([d.car.position, ...path.skip(2)]);
  d.car.signal = Signal.none;
}

void driveWinding(AutoDriver d) => d.follow(
  [
    d.car.position,
    const Offset(58, 66),
    ...arc(Course.bendA, _bend, 0, -pi),
    ...arc(Course.bendB, _bend, 0, pi),
    const Offset(_exitX, 57),
  ],
  speed: 1.5,
  lookahead: 1.4,
);

void driveParkIn(AutoDriver d) {
  const lane = 40.8;
  d.follow([
    d.car.position,
    const Offset(lane, 52),
    const Offset(lane, 41.1),
  ], speed: 1.4);
  d.stop();
  d.car.shift(-1);
  // Quay một phần tư vòng, bán kính 3,9 m, rồi lùi thẳng vào ô.
  d.follow(
    [
      d.car.position,
      ...arc(const Offset(lane - 3.9, 41.1), 3.9, 0, pi / 2),
      const Offset(33.95, 45),
    ],
    speed: 0.7,
    lookahead: 0.9,
    reverse: true,
  );
  d.stop();
  d.wait(0.5);
  d.car.shift(1);
  d.follow(
    [
      d.car.position,
      const Offset(lane - 3.9, 45),
      ...arc(const Offset(lane - 3.9, 41.1), 3.9, pi / 2, 0),
      const Offset(lane, 34),
    ],
    speed: 1,
    lookahead: 1,
  );
}

void driveParkSide(AutoDriver d) {
  const lane = 39.6, bay = 38 - 1.25 * Car.width / 2;
  d.follow([
    d.car.position,
    const Offset(lane, 30),
    const Offset(lane, 17.2),
  ], speed: 1.4);
  d.stop();
  d.car.shift(-1);
  // Hai cung ngược chiều đưa xe từ làn vào ô.
  const r = 4.0, shift = lane - bay;
  final turn = acos(1 - shift / (2 * r));
  final y1 = 17.4;
  final path = [
    d.car.position,
    ...arc(Offset(lane - r, y1), r, 0, turn),
    ...arc(Offset(bay + r, y1 + 2 * r * sin(turn)), r, pi + turn, pi),
    Offset(bay, y1 + 2 * r * sin(turn) + 0.05),
  ];
  d.follow(path, speed: 0.5, lookahead: 0.7, reverse: true);
  d.stop();
  d.wait(0.5);
  d.car.shift(1);
  d.follow(
    [...path.reversed.skip(1), const Offset(lane, 9)],
    speed: 0.7,
    lookahead: 0.7,
  );
}

const _roadF = [Offset(34.5, -20.5), Offset(-100, -20.5)];

void driveRailway(AutoDriver d) {
  if (d.car.position.dy > -10) {
    d.follow([
      d.car.position,
      const Offset(40.5, 4),
      const Offset(40.5, -14.5),
      ...arc(const Offset(34.5, -14.5), 6, 0, -pi / 2),
    ]);
  }
  d.stopAt(lessonOf(LessonKind.railway).stop!, _roadF);
  d.follow(_roadF, until: () => d.car.frontPoint.dx < 16);
}

const _roadG = [Offset(-23.5, -14), Offset(-23.5, 200)];

void driveToG(AutoDriver d) => d.follow([
  d.car.position,
  const Offset(-17.5, -20.5),
  ...arc(const Offset(-17.5, -14.5), 6, -pi / 2, -pi),
]);

void driveGears(AutoDriver d) {
  d.follow(_roadG, until: () => d.car.frontPoint.dy > 1);
  d.car.shift(2);
  d.follow(_roadG, speed: 7.2, until: () => d.car.frontPoint.dy > 39);
  d.follow(_roadG, speed: 3, until: () => d.car.speed < 3.4);
  d.car.shift(1);
  d.follow(_roadG, speed: 3, until: () => d.car.frontPoint.dy > 67);
}

void driveFinish(AutoDriver d) {
  d.follow(_roadG, until: () => d.car.frontPoint.dy > 82);
  d.car.signal = Signal.right;
  d.follow(_roadG, until: () => false);
}
