import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gplx_tuhoc/game/car.dart';
import 'package:gplx_tuhoc/game/city_session.dart';
import 'package:gplx_tuhoc/game/geometry.dart';
import 'package:gplx_tuhoc/game/session.dart';

const _dt = 1 / 60;

CitySession _city({bool empty = true, int seed = 1}) {
  final session = CitySession(
    transmission: Transmission.automatic,
    random: Random(seed),
  );
  if (empty) {
    session.vehicles.clear();
    session.walkers.clear();
  }
  session.car.gear = 1;
  return session;
}

/// Chạy với tốc độ giữ nguyên trong [seconds] giây.
void _cruise(CitySession s, double speed, double seconds) {
  for (var t = 0.0; t < seconds && !s.ended; t += _dt) {
    s.car.speed = speed;
    s.step(_dt);
  }
}

List<String> _faults(DriveSession s) => [
  for (final e in s.events)
    if (e.points > 0) e.text,
];

void main() {
  test('xe cộ chạy 3 phút không ra khỏi đường và không kẹt cứng', () {
    final session = _city(empty: false);
    // Xe người chơi đứng ngoài đường để không chặn ai.
    session.car.place(const Offset(-40, -40), north);
    final moved = {for (final v in session.vehicles) v: 0.0};
    for (var i = 0; i < 180 * 60; i++) {
      final before = {for (final v in session.vehicles) v: v.position};
      session.score = 100;
      session.step(_dt);
      for (final v in session.vehicles) {
        final d = (v.position - before[v]!).distance;
        // Bỏ qua lúc xe kẹt được chuyển sang đoạn khác.
        if (d < 5) moved[v] = moved[v]! + d;
        expect(City.onRoad(v.position), isTrue, reason: '${v.position}');
      }
    }
    expect(session.vehicles.length, greaterThan(15));
    final average = moved.values.reduce((a, b) => a + b) / moved.length;
    expect(average, greaterThan(500));
    expect(
      moved.entries.where((e) => e.value < 150).map((e) => e.key.position),
      isEmpty,
    );
  });

  test('người chơi đứng chắn đường thì phần còn lại của phố vẫn chạy', () {
    final session = _city(empty: false)
      ..car.gear = 0
      ..car.brake = 1;
    for (var i = 0; i < 180 * 60; i++) {
      session.step(_dt);
    }
    var moving = 0.0;
    for (var i = 0; i < 40 * 60; i++) {
      session.step(_dt);
      for (final v in session.vehicles) {
        moving += v.speed * _dt;
      }
    }
    expect(moving / session.vehicles.length, greaterThan(40));
    expect(_faults(session), isEmpty);
  });

  test('đi đúng làn, đúng tốc độ thì không bị trừ điểm', () {
    final session = _city();
    _cruise(session, 10, 3);
    expect(_faults(session), isEmpty);
  });

  test('vượt đèn đỏ bị trừ 20 điểm, đèn xanh thì không', () {
    for (final (time, faults) in [
      (0.0, <String>[]),
      (20.0, ['Vượt đèn đỏ']),
    ]) {
      // Tại (100, 100), hướng dọc xanh từ giây 0 đến 14.
      final session = _city()
        ..time = time
        ..car.place(const Offset(103, 80), north)
        ..car.gear = 1;
      session.step(_dt);
      _cruise(session, 8, 2.5);
      expect(_faults(session), faults);
    }
  });

  test('chạy quá tốc độ bị trừ điểm', () {
    final session = _city();
    _cruise(session, 72 / 3.6, 2);
    expect(_faults(session), ['Chạy quá 60 km/h']);
  });

  test('đi ngược chiều bị trừ điểm', () {
    final session = _city()
      ..car.place(const Offset(97, 25), north)
      ..car.gear = 1;
    _cruise(session, 8, 2);
    expect(_faults(session), ['Đi sang phần đường ngược chiều']);
  });

  test('rẽ phải: quên xi nhan thì bị trừ, có bật thì không', () {
    for (final signal in [Signal.none, Signal.right]) {
      final session = _city()
        ..car.place(const Offset(103, 88), north)
        ..car.gear = 1
        ..car.signal = signal;
      _cruise(session, 5, 1.6);
      while (session.car.heading > 0.02) {
        session.car
          ..speed = 5
          ..steer = 0.85;
        session.step(_dt);
      }
      session.car.steer = 0;
      _cruise(session, 5, 2);
      expect(
        _faults(session).where((e) => e.contains('xi nhan')),
        signal == Signal.none ? ['Rẽ không bật xi nhan'] : isEmpty,
      );
    }
  });

  test('lên vỉa hè bị trừ điểm, nhà chặn xe lại', () {
    final session = _city()
      ..car.place(const Offset(105, 40), 0)
      ..car.gear = 1;
    _cruise(session, 5, 4);
    expect(_faults(session), containsAll(['Xe lên vỉa hè', 'Va vào nhà']));
    expect(session.car.corners.any(City.solid), isFalse);
  });

  test('va vào xe khác bị trừ 20 điểm và không đi xuyên qua', () {
    final session = _city();
    final v = Vehicle(Leg(1, 0, 0, 1), false, 0, 0.5);
    session.vehicles.add(v);
    session.car.place(v.position - const Offset(0, 8), north);
    for (var i = 0; i < 120; i++) {
      session.car.speed = 14;
      session.step(_dt);
    }
    expect(_faults(session), contains('Va chạm với xe khác'));
    expect(session.car.frontPoint.dy, lessThanOrEqualTo(v.position.dy - 1.5));
  });

  test('xe khác dừng lại sau xe người chơi', () {
    final session = _city();
    final v = Vehicle(Leg(1, 0, 0, 1), false, 0, 0.0);
    session.vehicles.add(v);
    session.car.place(const Offset(103, 60), north);
    session.car.brake = 1;
    for (var i = 0; i < 60 * 10; i++) {
      session.step(_dt);
    }
    expect(v.speed, lessThan(0.1));
    expect(v.position.dy, lessThan(session.car.corners[2].dy - 2.2));
  });

  test('không nhường người đi bộ bị trừ 10 điểm', () {
    final session = _city();
    final walker = Walker(true, 1, 0, 0);
    session.walkers.add(walker);
    // Chờ người đi bộ sang tới nửa đường bên phải.
    while (walker.position.dx < 101) {
      session.step(_dt);
      session.car.speed = 0;
    }
    session.car.place(const Offset(103.5, 45), north);
    session.car.gear = 1;
    _cruise(session, 8, 0.8);
    expect(_faults(session), ['Không nhường người đi bộ']);
  });

  test('tới đủ ba điểm hẹn thì hoàn thành', () {
    final session = _city();
    for (var i = 0; i < CitySession.goals; i++) {
      expect(session.ended, isFalse);
      expect(City.onRoad(session.target), isTrue);
      expect(session.route.first, session.car.center);
      expect(session.route.last, session.target);
      session.car.place(session.target, north);
      session.step(_dt);
    }
    expect(session.reached, 3);
    expect(session.ended, isTrue);
  });
}
