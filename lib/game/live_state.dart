import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'car.dart';
import 'city_session.dart';
import 'city_view.dart';
import 'course.dart';
import 'course_session.dart';
import 'course_view.dart';
import 'geometry.dart';
import 'haul_session.dart';
import 'highway.dart';
import 'session.dart';
import 'truck.dart';

/// Phần thay đổi theo từng khung hình, gửi sang bộ dựng hình chân thật.
abstract final class LiveState {
  static num _r(double v) => (v * 1000).round() / 1000;

  static String encode(DriveSession session) {
    final car = session.car;
    final alarm = session is CourseSession && session.hazardOn;
    final z = session is CourseSession ? Course.height(car.position) : 0.0;
    return jsonEncode({
      't': _r(session.time),
      'car': [
        _r(car.position.dx),
        _r(car.position.dy),
        _r(z),
        _r(car.heading),
        _r(car.steer),
        _r(car.speed),
        _r(car.grade),
        _r(car.throttle),
        _r(car.brake),
        car.gear,
        car.rpm.round(),
        car.hazard || car.signal == Signal.left ? 1 : 0,
        car.hazard || car.signal == Signal.right ? 1 : 0,
        alarm ? 1 : 0,
      ],
      'gear': car.gearLabel,
      if (car is Truck) 'trailer': _r(car.trailerHeading),
      'v': _vehicles(session),
      'w': [
        if (session is CitySession)
          for (final w in session.walkers)
            [
              _r(w.position.dx),
              _r(w.position.dy),
              w.vertical ? 0 : _r(north),
              w.walking ? 1 : 0,
            ],
      ],
      'l': _lamps(session),
      'goal': ?_goal(session),
    });
  }

  static List<List<num>> _vehicles(DriveSession session) => switch (session) {
    final CitySession s => [
      for (final (i, v) in s.vehicles.indexed)
        [
          i,
          v.bike ? 0 : 1,
          _r(v.position.dx),
          _r(v.position.dy),
          _r(v.heading),
          v.style,
          v.speed < 1 ? 1 : 0,
          _r(v.speed),
        ],
    ],
    final HaulSession s => [
      for (final (i, v) in s.traffic.indexed)
        // Chỉ gửi xe đủ gần để thấy.
        if (Highway.gap(s.s, v.s).abs() < 450)
          [
            i,
            v.kind.index,
            _r(v.position.dx),
            _r(v.position.dy),
            _r(v.heading),
            v.style,
            v.speed < v.cruise * 0.5 ? 1 : 0,
            _r(v.speed),
          ],
    ],
    _ => const [],
  };

  /// Cột đèn: vị trí, hướng mặt đèn, màu đang sáng.
  static List<List<num>> _lamps(DriveSession session) => switch (session) {
    final CourseSession s => [
      for (final at in CourseView.lights)
        [_r(at.dx), _r(at.dy), _r(pi), s.lamp.index],
    ],
    final CitySession s => [
      for (var i = 1; i < City.count - 1; i++)
        for (var j = 1; j < City.count - 1; j++)
          for (final (d, vertical) in const [
            (Offset(0, 1), true),
            (Offset(0, -1), true),
            (Offset(1, 0), false),
            (Offset(-1, 0), false),
          ])
            () {
              final column = City.columns[i], row = City.rows[j];
              final at = CityView.lightPost(
                Offset(column.at, row.at),
                d,
                vertical ? column : row,
                vertical ? row : column,
              );
              return [
                _r(at.dx),
                _r(at.dy),
                _r(wrapAngle(d.direction + pi)),
                City.lamp(s.time, vertical: vertical).index,
              ];
            }(),
    ],
    _ => const [],
  };

  static List<Object>? _goal(DriveSession session) => switch (session) {
    final CitySession s => [
      'flag',
      _r(s.target.dx),
      _r(s.target.dy),
      '${s.reached + 1}',
    ],
    final HaulSession s => () {
      final at = Highway.at(s.job.goal.at, Depot.bay);
      return <Object>[
        'bay',
        _r(at.dx),
        _r(at.dy),
        _r(Highway.heading(s.job.goal.at)),
        Depot.bayHalfLength * 2,
        Depot.bayHalfWidth * 2,
      ];
    }(),
    _ => null,
  };
}
