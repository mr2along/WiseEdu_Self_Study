import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gplx_tuhoc/game/car.dart';
import 'package:gplx_tuhoc/game/course.dart';
import 'package:gplx_tuhoc/game/course_session.dart';
import 'package:gplx_tuhoc/game/geometry.dart';
import 'package:gplx_tuhoc/game/session.dart';

import 'game_driver.dart';

final _lessons = <int, void Function(AutoDriver)>{
  1: driveStart,
  2: drivePedestrian,
  3: driveSlope,
  4: driveTracks,
  5: driveJunction,
  6: driveWinding,
  7: driveParkIn,
  8: driveParkSide,
  9: driveRailway,
  10: (d) {
    if (d.car.position.dy < -15) driveToG(d);
    driveGears(d);
  },
  11: (d) {
    if (d.car.position.dy < -15) driveToG(d);
    driveFinish(d);
  },
};

/// Phản ứng đúng với tình huống nguy hiểm trong lúc người lái máy bám đường.
void Function() _handleHazard(CourseSession s) => () {
  if (s.status.alert) {
    s.car
      ..hazard = s.hazardOn
      ..throttle = 0
      ..brake = 1;
    s.car.speed = max(0, s.car.speed - 0.1);
  }
};

String _log(DriveSession s) {
  final events = [
    for (final e in s.events) '${e.time.toStringAsFixed(1)} ${e.text}',
  ];
  return '${events.join('; ')} tại ${s.car.position}';
}

void main() {
  for (final MapEntry(key: number, value: drive) in _lessons.entries) {
    test('bài $number làm đúng thì không bị trừ điểm', () {
      final session = CourseSession(
        transmission: number == 10
            ? Transmission.manual
            : Transmission.automatic,
        practice: number,
      );
      final driver = AutoDriver(session);
      session.car.shift(1);
      drive(driver);
      expect(session.ended, isTrue, reason: _log(session));
      expect(session.score, 100, reason: _log(session));
      expect(session.events.where((e) => e.points > 0), isEmpty);
    });
  }

  for (final transmission in Transmission.values) {
    for (final seed in [1, 2, 3]) {
      test('thi trọn sân ${transmission.name}, tình huống $seed: 100 điểm', () {
        final session = CourseSession(
          transmission: transmission,
          random: Random(seed),
        );
        final driver = AutoDriver(session, onStep: _handleHazard(session));
        for (final lesson in session.lessons) {
          _lessons[lesson.number]!(driver);
          expect(
            session.ended,
            lesson.number == 11,
            reason: 'bài ${lesson.number}: ${session.endReason}',
          );
        }
        expect(session.score, 100, reason: _log(session));
        expect(session.passed, isTrue);
      });
    }
  }

  test('số tự động không có bài thay đổi số', () {
    final auto = CourseSession(transmission: Transmission.automatic);
    final manual = CourseSession(transmission: Transmission.manual);
    expect(auto.lessons.map((l) => l.number), isNot(contains(10)));
    expect(manual.lessons, hasLength(11));
  });

  CourseSession exam() => CourseSession(transmission: Transmission.automatic);

  test('không thắt dây, không xi nhan khi xuất phát bị trừ 10 điểm', () {
    final session = exam();
    final driver = AutoDriver(session);
    session.car
      ..engine = true
      ..handbrake = false
      ..shift(1);
    driver.follow(const [
      Offset(0, -6),
      Offset(0, 50),
    ], until: () => session.car.frontPoint.dy > 10);
    expect(session.score, 90, reason: _log(session));
  });

  test('chưa khởi động máy hoặc chưa nhả phanh tay thì xe không đi', () {
    final session = exam();
    final car = session.car
      ..belt = true
      ..shift(1);
    void gas() {
      for (var i = 0; i < 60; i++) {
        car.throttle = 1;
        session.step(1 / 60);
      }
    }

    gas();
    expect(car.speed, 0);
    expect(car.rpm, 0);
    car.toggleEngine();
    gas();
    expect(car.speed, 0);
    car.handbrake = false;
    gas();
    expect(car.speed, greaterThan(1));
    car.toggleEngine();
    expect(car.engine, isTrue, reason: 'đang chạy thì không tắt máy');
  });

  test('kích thước sân theo QCVN 15:2026/BCA', () {
    expect(Course.slopeTop - Course.slopeFoot, 15);
    expect(Course.slopeHeight / 15, closeTo(0.1, 1e-9));
    expect(Course.slopeStop - Course.slopeFoot, greaterThanOrEqualTo(6));
    expect(Course.slopeEnd - Course.slopeTop, 10);
    final tracks = lessonOf(LessonKind.tracks);
    expect(
      tracks.begin.center.dy - tracks.end.center.dy,
      closeTo(2 * Car.length, 1e-9),
    );
    // Mép ngoài của ray gần nhất ở 23,46.
    expect(Course.railStop - 23.46, greaterThanOrEqualTo(5));
    expect(Course.gearDown - Course.gearUp, 25);
    expect(lessonOf(LessonKind.gears).end.center.dy - Course.gearDown, 25);
  });

  test('quá 30 giây chưa xuất phát là trượt', () {
    final session = exam()..car.belt = true;
    AutoDriver(session).wait(40);
    expect(session.passed, isFalse);
    expect(session.endReason, contains('30 giây'));
    expect(session.score, 95);
  });

  test('không dừng ở vạch trên dốc là trượt', () {
    final session = exam();
    final driver = AutoDriver(session);
    driveStart(driver);
    drivePedestrian(driver);
    driver.follow(const [
      Offset(0, 20),
      Offset(0, 90),
    ], until: () => session.ended);
    expect(session.endReason, 'Không dừng ở vạch trên dốc');
  });

  test('nhả phanh trên dốc thì xe tụt và trượt', () {
    final session = CourseSession(
      transmission: Transmission.automatic,
      random: Random(1),
    );
    final driver = AutoDriver(session);
    driveStart(driver);
    drivePedestrian(driver);
    driver.stopAt(lessonOf(LessonKind.slope).stop!, const [
      Offset(0, 20),
      Offset(0, 90),
    ]);
    session.car
      ..brake = 0
      ..throttle = 0;
    for (var i = 0; i < 300; i++) {
      session.step(1 / 60);
    }
    expect(session.endReason, 'Xe tụt dốc quá 50 cm');
  });

  test('không dừng nhường người đi bộ bị trừ 5 điểm', () {
    final session = exam();
    final driver = AutoDriver(session);
    driveStart(driver);
    driver.follow(const [
      Offset(0, 0),
      Offset(0, 90),
    ], until: () => session.car.frontPoint.dy > 38);
    expect(session.score, 95, reason: _log(session));
  });

  test('vượt đèn đỏ và quên xi nhan ở ngã tư bị trừ 15 điểm', () {
    final session = CourseSession(
      transmission: Transmission.automatic,
      practice: 5,
    );
    final driver = AutoDriver(session);
    session.car.shift(1);
    driver.follow(const [
      Offset(30, Course.junctionY - 2),
      Offset(90, Course.junctionY - 2),
    ], until: () => session.car.frontPoint.dx > 52);
    expect(session.score, 85, reason: _log(session));
  });

  test('đi thẳng qua ngã tư là sai hướng, luyện tập thì về đầu bài', () {
    final session = CourseSession(
      transmission: Transmission.automatic,
      practice: 5,
    );
    final driver = AutoDriver(session);
    session.car.shift(1);
    driver.follow(const [
      Offset(30, Course.junctionY - 2),
      Offset(90, Course.junctionY - 2),
    ], until: () => session.events.any((e) => e.text.contains('sai hướng')));
    expect(session.ended, isFalse);
    expect(session.score, 100);
    expect(session.car.frontPoint, Course.spawn(5).$1);
  });

  test('chưa ghép xe mà đi khỏi bài là trượt', () {
    final session = CourseSession(
      transmission: Transmission.automatic,
      practice: 7,
    );
    session.car.shift(1);
    AutoDriver(session).follow(const [
      Offset(40.6, 60),
      Offset(40.6, 10),
    ], until: () => session.events.isNotEmpty);
    expect(session.events.single.text, contains('Chưa ghép được xe'));
  });

  test('bỏ qua tình huống nguy hiểm bị trừ 20 điểm', () {
    final session = CourseSession(
      transmission: Transmission.automatic,
      random: Random(1),
    );
    final driver = AutoDriver(session);
    for (final lesson in session.lessons) {
      _lessons[lesson.number]!(driver);
    }
    expect(session.score, 80, reason: _log(session));
    expect(session.passed, isTrue);
  });

  test('bánh đè vạch: mỗi lần trừ 5, quá 5 giây trừ thêm 5', () {
    final session = CourseSession(
      transmission: Transmission.automatic,
      practice: 6,
    );
    session.car.shift(1);
    final driver = AutoDriver(session);
    driver.follow(const [
      Offset(58, 80),
      Offset(58, 69),
      Offset(59.5, 66),
    ], until: () => session.score < 100);
    expect(session.score, 95);
    driver.wait(5.5);
    expect(session.score, 90, reason: _log(session));
  });

  group('xe', () {
    test('quay hết lái thì bánh trước ngoài đi bán kính khoảng 5,1 m', () {
      final car = Car()
        ..steer = 1
        ..gear = 1;
      var box = Rect.fromCircle(center: car.wheels[0], radius: 0);
      for (var i = 0; i < 60 * 40; i++) {
        car.step(1 / 60);
        box = box.expandToInclude(
          Rect.fromCircle(center: car.wheels[0], radius: 0),
        );
      }
      expect(box.width / 2, closeTo(5.1, 0.1));
    });

    test('số tự động tự bò trên đường bằng, đạp phanh thì đứng', () {
      final car = Car()..gear = 1;
      for (var i = 0; i < 300; i++) {
        car.step(1 / 60);
      }
      expect(car.speed, inInclusiveRange(0.8, 1.5));
      car.brake = 1;
      for (var i = 0; i < 60; i++) {
        car.step(1 / 60);
      }
      expect(car.speed, 0);
    });

    test('số cao khi xe chậm thì chết máy', () {
      final car = Car(transmission: Transmission.manual)..gear = 3;
      for (var i = 0; i < 60; i++) {
        car.step(1 / 60);
      }
      expect(car.stalls, 1);
      expect(car.stalled, isTrue);
    });

    test('không vào số lùi khi đang chạy tới', () {
      final car = Car()
        ..gear = 1
        ..speed = 3;
      expect(car.shift(-1), isFalse);
      expect(car.gear, 1);
    });
  });

  test('viền sân kín: mọi điểm ngay ngoài viền đều ngoài vùng xe chạy', () {
    for (final (a, b) in Course.region.outline()) {
      if ((b - a).distance < 0.3) continue;
      final out = leftOf((b - a) / (b - a).distance) * -0.06;
      expect(Course.region.contains((a + b) / 2 + out), isFalse);
    }
  });
}
