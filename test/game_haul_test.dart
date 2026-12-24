import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gplx_tuhoc/game/car.dart';
import 'package:gplx_tuhoc/game/geometry.dart';
import 'package:gplx_tuhoc/game/haul_session.dart';
import 'package:gplx_tuhoc/game/highway.dart';
import 'package:gplx_tuhoc/game/session.dart';
import 'package:gplx_tuhoc/game/truck.dart';

const _dt = 1 / 60;

HaulSession _haul({int from = 0, int to = 1, int cars = 0, int seed = 1}) =>
    HaulSession(
      Job(from, to, Cargo.all.first),
      random: Random(seed),
      cars: cars,
    )..car.gear = 1;

List<String> _faults(DriveSession s) => [
  for (final e in s.events)
    if (e.points > 0) e.text,
];

double _smooth(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// Tài xế máy: ra khỏi kho, chạy làn ngoài, bật xi nhan rồi đỗ vào ô.
class HaulDriver {
  HaulDriver(this.session);

  final HaulSession session;
  Truck get truck => session.truck;

  double _lateral(double s) {
    final out = Highway.gap(session.job.start.at, s);
    if (out.abs() < 200) {
      return Depot.bay + (Highway.outer - Depot.bay) * _smooth((out - 12) / 60);
    }
    final into = Highway.gap(session.job.goal.at, s);
    if (into.abs() < 200) {
      return Highway.outer +
          (Depot.bay - Highway.outer) * _smooth((into + 76) / 62);
    }
    return Highway.outer;
  }

  void tick() {
    final (axle, _) = Highway.locate(truck.position, session.s);
    final ahead = 7 + truck.speed * 0.9;
    final goal = Highway.at(axle + ahead, _lateral(axle + ahead));
    final r = goal - truck.position;
    final bend = -2 * dot(r, leftOf(truck.direction)) / r.distanceSquared;
    final lock = 0.66 / (1 + pow(truck.speed / 9, 2));
    truck.steer = (atan(bend * Truck.wheelbase) / lock).clamp(-1.0, 1.0);

    final out = Highway.gap(session.job.start.at, session.s);
    final left = session.remaining;
    truck.signal = left < 160
        ? Signal.right
        : out < 90
        ? Signal.left
        : Signal.none;
    var target = out < 80 ? 5.0 : (session.limit - 4) / 3.6;
    if (left < 400) target = min(target, sqrt(2 * 0.8 * max(0, left - 85)) + 4);
    if (left < 45) target = min(target, 3);
    // Tâm đầu kéo nằm trước tâm cả đoàn xe chừng 5 m.
    if (left < 20) target = min(target, sqrt(max(0, 1.2 * (left + 5))));
    if (left < -4.8) target = 0;
    for (final v in session.traffic) {
      if ((v.right - session.right).abs() > 2.6) continue;
      final gap = Highway.gap(session.s, v.s) - 9;
      if (gap > 0) target = min(target, sqrt(max(0, 2 * 1.5 * (gap - 4))));
    }
    final v = truck.speed;
    truck
      ..throttle = v < target ? min(1, (target - v) * 0.8) : 0
      ..brake = v > target + 0.2 || target == 0
          ? min(1, 0.1 + (v - target) * 0.5)
          : 0;
    session.step(_dt);
  }

  void run(double seconds, {bool Function()? until}) {
    for (var t = 0.0; t < seconds && !session.ended; t += _dt) {
      tick();
      if (until?.call() ?? false) return;
    }
  }
}

void main() {
  test('đường khép kín, trơn và đổi tọa độ hai chiều khớp nhau', () {
    expect(Highway.length, inInclusiveRange(5000, 9000));
    for (var s = 0.0; s < Highway.length; s += 7.3) {
      expect(
        wrapAngle(Highway.heading(s + 5) - Highway.heading(s)).abs(),
        lessThan(5 / 150),
      );
      for (final right in [-9.0, 0.0, 6.8, 40.0]) {
        final (at, lateral) = Highway.locate(Highway.at(s, right), s + 11);
        expect(Highway.gap(s, at).abs(), lessThan(0.2));
        expect(lateral, closeTo(right, 0.1));
      }
    }
  });

  test('giao đủ bốn chặng trong đường vắng, không mắc lỗi', () {
    for (var from = 0; from < 4; from++) {
      final session = _haul(from: from, to: (from + 1) % 4);
      HaulDriver(session).run(600);
      expect(_faults(session), isEmpty, reason: '$from');
      expect(session.passed, isTrue, reason: '$from ${session.remaining}');
      expect(session.late, isFalse, reason: '${session.time}');
      expect(session.earned, session.job.pay);
    }
  });

  test('giao được hàng khi đường đông xe', () {
    for (var seed = 1; seed <= 4; seed++) {
      final session = _haul(cars: 18, seed: seed);
      HaulDriver(session).run(900);
      expect(_faults(session), isEmpty, reason: '$seed');
      expect(session.passed, isTrue, reason: '$seed ${session.remaining}');
    }
  });

  test('xe khác không đâm nhau và dừng sau rơ moóc đang chắn đường', () {
    final session = _haul(cars: 18);
    HaulDriver(session).run(300, until: () => session.remaining < 1200);
    session.truck
      ..throttle = 0
      ..steer = 0
      ..brake = 1;
    for (var i = 0; i < 40 * 60; i++) {
      session.step(_dt);
      for (final a in session.traffic) {
        for (final b in session.traffic) {
          if (identical(a, b) || (a.right - b.right).abs() > 1) continue;
          expect(
            Highway.gap(a.s, b.s).abs(),
            greaterThan(a.kind.halfLength + b.kind.halfLength),
          );
        }
      }
    }
    expect(_faults(session), isEmpty);
    expect(session.score, 100);
  });

  test('rơ moóc đi theo khi rẽ và không gập quá giới hạn khi lùi', () {
    final truck = Truck(tonnes: 10)
      ..place(Offset.zero, north)
      ..gear = 1
      ..steer = 1;
    for (var i = 0; i < 60 * 6; i++) {
      truck
        ..speed = 4
        ..step(_dt);
    }
    expect(truck.fold, lessThan(-0.3));
    truck
      ..gear = -1
      ..steer = 0.4;
    for (var i = 0; i < 60 * 20; i++) {
      truck
        ..throttle = 1
        ..step(_dt);
      expect(truck.fold.abs(), lessThanOrEqualTo(1.36));
    }
  });

  test('giữ ga giữ đúng tốc độ, đạp phanh thì nhả', () {
    final session = _haul();
    final truck = session.truck
      ..place(Highway.at(1500, Highway.outer), Highway.heading(1500))
      ..gear = 1
      ..speed = 18
      ..cruise = 18;
    session.s = 1500;
    for (var i = 0; i < 60 * 25; i++) {
      session.step(_dt);
    }
    // Buông vô lăng vẫn bám được đường cong.
    expect(truck.speed, closeTo(18, 0.6));
    expect(_faults(session), isEmpty);
    expect(session.right, closeTo(Highway.outer, 1.8));
    truck.brake = 1;
    session.step(_dt);
    expect(truck.cruise, isNull);
  });

  test('quẹt hộ lan thì hư hàng nhưng xe không thoát ra ngoài', () {
    final session = _haul();
    session.truck
      ..place(Highway.at(1500, Highway.outer), Highway.heading(1500) - 0.35)
      ..gear = 1;
    session.s = 1500;
    for (var i = 0; i < 60 * 8; i++) {
      session.truck.throttle = 1;
      session.step(_dt);
      expect(session.right, lessThan(Highway.half + 0.3));
    }
    expect(_faults(session), contains('Quẹt vào lề'));
    expect(session.truck.speed, greaterThan(1));
  });

  test('chạy quá tốc độ và chuyển làn không xi nhan bị trừ', () {
    final session = _haul();
    session.truck
      ..place(Highway.at(1500, Highway.inner), Highway.heading(1500))
      ..gear = 1;
    session.s = 1500;
    for (var i = 0; i < 60 * 3; i++) {
      session.truck.speed = 24.8;
      session.step(_dt);
    }
    expect(_faults(session), ['Chạy quá 80 km/h']);
    for (var i = 0; i < 60 * 6 && session.right < 6; i++) {
      session.truck
        ..speed = 15
        ..steer = 0.02;
      session.step(_dt);
    }
    expect(_faults(session), contains('Chuyển hướng không bật xi nhan'));
  });

  test('va vào đuôi xe khác thì dừng lại và hư hàng', () {
    final session = _haul();
    final other = Traffic(TrafficKind.lorry, 0, Highway.outer, 0);
    other.s = 1540;
    session.traffic.add(other);
    session.truck
      ..place(Highway.at(1500, Highway.outer), Highway.heading(1500))
      ..gear = 1;
    session.s = 1500;
    for (var i = 0; i < 60 * 5; i++) {
      session.truck.speed = 12;
      session.step(_dt);
    }
    expect(_faults(session), contains('Va chạm với xe khác'));
    expect(Highway.gap(session.s, other.s), greaterThan(5));
  });

  test('chạy quá kho thì bị đưa lại phía trước kho', () {
    final session = _haul();
    final at = session.job.goal.at + 80;
    session.truck
      ..place(Highway.at(at, Highway.outer), Highway.heading(at))
      ..gear = 1;
    session.s = at;
    for (var i = 0; i < 60 * 3; i++) {
      if (session.remaining < 0) session.truck.speed = 14;
      session.step(_dt);
    }
    expect(_faults(session), ['Chạy quá kho, phải vòng lại']);
    expect(session.remaining, inInclusiveRange(200, 310));
  });

  test('bảng chuyến chỉ có hàng đã mở khóa và không về lại kho cũ', () {
    for (var city = 0; city < 4; city++) {
      for (final trips in [0, 3, 12]) {
        final offers = Job.offers(city, trips);
        expect(offers.length, greaterThanOrEqualTo(3));
        for (final job in offers) {
          expect(job.to, isNot(city));
          expect(job.cargo.trips, lessThanOrEqualTo(trips));
          expect(job.pay, greaterThan(0));
        }
      }
    }
  });
}
