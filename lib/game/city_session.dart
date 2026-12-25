import 'dart:math';
import 'dart:ui';

import 'car.dart';
import 'city_view.dart';
import 'geometry.dart';
import 'scene.dart';
import 'session.dart';

/// Một con đường thẳng chạy suốt khu phố.
class Road {
  const Road(this.at, {this.divided = false});

  /// Tọa độ x của đường dọc, hoặc y của đường ngang.
  final double at;

  /// Đường đôi có dải phân cách và hàng cọ ở giữa.
  final bool divided;

  double get half => divided ? 7.5 : 4.5;
  double get median => divided ? 1.0 : 0.0;

  /// Tim làn ô tô và làn xe máy, tính từ tim đường.
  double get carLane => divided ? 3.0 : 2.0;
  double get bikeLane => divided ? 6.2 : 3.7;
  int get limit => divided ? 60 : 50;
}

/// Khu phố vuông vức tự vẽ, không lấy từ bản đồ nào.
abstract final class City {
  static const pitch = 100.0;
  static const count = 5;
  static const size = pitch * (count - 1);
  static const sidewalk = 3.5;

  static const columns = [
    Road(0),
    Road(pitch, divided: true),
    Road(2 * pitch),
    Road(3 * pitch, divided: true),
    Road(4 * pitch),
  ];
  static const rows = [
    Road(0),
    Road(pitch),
    Road(2 * pitch, divided: true),
    Road(3 * pitch),
    Road(4 * pitch),
  ];

  static bool hasLight(int i, int j) =>
      i > 0 && j > 0 && i < count - 1 && j < count - 1;

  /// Lối qua đường giữa đoạn: (đường dọc?, đường, đoạn).
  static const crosswalks = [
    (true, 1, 0),
    (true, 1, 2),
    (true, 3, 1),
    (true, 2, 3),
    (false, 2, 1),
    (false, 2, 3),
    (false, 1, 2),
    (false, 3, 0),
  ];

  /// Đèn cho xe chạy dọc hoặc ngang tại thời điểm [time].
  static LampColor lamp(double time, {required bool vertical}) {
    final t = (time + (vertical ? 0 : 17)) % 34;
    return t < 14
        ? LampColor.green
        : t < 17
        ? LampColor.yellow
        : LampColor.red;
  }

  static int nearest(double v) => (v / pitch).round().clamp(0, count - 1);

  static bool onRoad(Offset p) {
    final column = columns[nearest(p.dx)], row = rows[nearest(p.dy)];
    final inX = (p.dx - column.at).abs() <= column.half;
    final inY = (p.dy - row.at).abs() <= row.half;
    bool within(double v, double half) => v >= -half && v <= size + half;
    return (inX && within(p.dy, 4.5)) || (inY && within(p.dx, 4.5));
  }

  /// Phần nhà phía sau vỉa hè, xe không vào được.
  static bool solid(Offset p) {
    final column = columns[nearest(p.dx)], row = rows[nearest(p.dy)];
    return (p.dx - column.at).abs() > column.half + sidewalk &&
        (p.dy - row.at).abs() > row.half + sidewalk;
  }

  static double stopOffset(Road crossing) => crossing.half + 5;
}

/// Một lượt đi qua đoạn đường từ nút này tới nút kề.
class Leg {
  Leg(this.i, this.j, this.di, this.dj);

  final int i, j, di, dj;

  int get ni => i + di;
  int get nj => j + dj;
  bool get vertical => dj != 0;
  Road get road => vertical ? City.columns[i] : City.rows[j];
  Offset get dir => Offset(di.toDouble(), dj.toDouble());

  Road _crossing(int a, int b) => vertical ? City.rows[b] : City.columns[a];

  Offset _at(int a, int b, double lane, double along) =>
      Offset(City.columns[a].at, City.rows[b].at) +
      leftOf(dir) * -lane +
      dir * along;

  double lane(bool bike) => bike ? road.bikeLane : road.carLane;
  Offset start(bool bike) =>
      _at(i, j, lane(bike), City.stopOffset(_crossing(i, j)) - 1);
  Offset end(bool bike) =>
      _at(ni, nj, lane(bike), -City.stopOffset(_crossing(ni, nj)));

  List<Leg> next() => [
    for (final (a, b) in const [(1, 0), (-1, 0), (0, 1), (0, -1)])
      if ((a, b) != (-di, -dj) &&
          ni + a >= 0 &&
          ni + a < City.count &&
          nj + b >= 0 &&
          nj + b < City.count)
        Leg(ni, nj, a, b),
  ];
}

class Vehicle {
  Vehicle(this.leg, this.bike, this.style, double progress) {
    enter(leg, progress);
  }

  /// Đặt xe vào đoạn [leg], đã đi được phần [progress].
  void enter(Leg leg, double progress) {
    this.leg = leg;
    position = Offset.lerp(leg.start(bike), leg.end(bike), progress)!;
    heading = leg.dir.direction;
    speed = _stuck = 0;
    _turn = null;
  }

  /// Bị chặn quá lâu ngoài lúc chờ đèn.
  bool get jammed => _stuck > 25;

  final bool bike;
  final int style;
  Leg leg;
  late Offset position;
  late double heading;
  double speed = 0;

  // Đường cong qua ngã tư; null khi đang chạy trên đoạn thẳng.
  Leg? _turn;
  double _turnT = 0;
  double _stuck = 0;

  double get radius => bike ? 0.5 : 1.0;
  double get halfLength => bike ? 1.0 : 2.2;

  void step(double dt, CitySession world, Random random) {
    var limit = bike ? 8.0 : 9.5;
    final end = leg.end(bike);
    if (_turn == null) {
      final left = dot(end - position, leg.dir) - (bike ? 0.8 : 2.2);
      if (City.hasLight(leg.ni, leg.nj) &&
          City.lamp(world.time, vertical: leg.vertical) != LampColor.green &&
          left > -1) {
        limit = min(limit, sqrt(max(0, 2 * 2.5 * (left - 0.3))));
      }
    } else {
      limit = min(limit, 5.5);
    }
    final gap = _gapAhead(world);
    limit = min(limit, sqrt(max(0, 2 * 3 * (gap - 1.8))));
    _stuck = speed < 0.1 && gap < 3 ? _stuck + dt : 0;

    speed += (limit - speed).clamp(-7 * dt, 2 * dt);
    speed = max(0.0, speed);
    _advance(speed * dt, random);
  }

  double _gapAhead(CitySession world) {
    final d = unit(heading), n = leftOf(d);
    var best = double.infinity;
    void see(Offset p, double half, double reach) {
      final r = p - position;
      final ahead = dot(r, d);
      if (ahead <= 0.3 || ahead > 28) return;
      if (dot(r, n).abs() < reach + radius) {
        best = min(best, ahead - half - halfLength);
      }
    }

    final car = world.car;
    see(car.center, 2.2, 1.0);
    for (final walker in world.walkers) {
      if (walker.onRoad) see(walker.position, 0.3, 1.6);
    }
    var passed = false;
    for (final other in world.vehicles) {
      if (identical(other, this)) {
        passed = true;
        continue;
      }
      final along = cos(other.heading - heading);
      // Bỏ qua xe ngược chiều. Khi cắt mặt nhau, xe đứng trước trong danh sách
      // được đi trước để hai xe không chờ nhau mãi.
      if (along < -0.5 || (along < 0.5 && passed)) continue;
      see(other.position, other.halfLength, other.radius);
    }
    return best;
  }

  void _advance(double distance, Random random) {
    final next = _turn;
    if (next == null) {
      position += leg.dir * distance;
      if (dot(leg.end(bike) - position, leg.dir) <= 0) {
        final options = leg.next();
        _turn = options[random.nextInt(options.length)];
        _turnT = 0;
      }
      return;
    }
    final a = leg.end(bike), b = next.start(bike);
    final straight = next.di == leg.di && next.dj == leg.dj;
    final c = straight
        ? (a + b) / 2
        : leg.vertical
        ? Offset(a.dx, b.dy)
        : Offset(b.dx, a.dy);
    final length = straight
        ? (b - a).distance
        : ((c - a).distance + (b - c).distance) * 0.8;
    _turnT += distance / length;
    if (_turnT >= 1) {
      leg = next;
      _turn = null;
      position = b;
      heading = leg.dir.direction;
      return;
    }
    // Trọng số lớn ở góc để xe ôm sát tim làn, không cắt qua vỉa hè.
    Offset at(double t) {
      final u = 1 - t, k = straight ? 2.0 : 5.0;
      return (a * (u * u) + c * (k * u * t) + b * (t * t)) /
          (u * u + k * u * t + t * t);
    }

    position = at(_turnT);
    final tangent = at(min(1, _turnT + 0.02)) - at(max(0, _turnT - 0.02));
    if (tangent.distanceSquared > 1e-4) heading = tangent.direction;
  }
}

/// Người đi bộ qua lại trên một lối qua đường.
class Walker {
  Walker(this.vertical, int road, int segment, this._wait)
    : road = vertical ? City.columns[road] : City.rows[road],
      along = (segment + 0.5) * City.pitch;

  final bool vertical;
  final Road road;
  final double along;
  double _wait;
  double _side = -1;
  double _t = 0;

  double get _reach => road.half + 1.6;
  double get _across => _side * (_reach - _t);
  Offset get center =>
      vertical ? Offset(road.at, along) : Offset(along, road.at);
  Offset get position => vertical
      ? Offset(road.at + _across, along)
      : Offset(along, road.at + _across);
  bool get onRoad => _across.abs() < road.half;
  bool get walking => _t > 0;

  void step(double dt, Car car) {
    if (_wait > 0) {
      _wait -= dt;
      return;
    }
    // Không bước xuống ngay trước đầu xe đang chạy.
    if (_t == 0 && (car.center - center).distance < 6 + car.speed.abs() * 2.5) {
      return;
    }
    _t += 1.3 * dt;
    if (_t >= 2 * _reach) {
      _t = 0;
      _side = -_side;
      _wait = 7;
    }
  }
}

/// Lái tự do trong phố: đi tới ba điểm hẹn, bị trừ điểm khi phạm luật.
class CitySession extends DriveSession {
  CitySession({required Transmission transmission, Random? random})
    : _random = random ?? Random(),
      super(Car(transmission: transmission)) {
    car
      ..place(const Offset(103, 40), north)
      ..belt = true;
    for (var k = 0; k < 26; k++) {
      final (leg, progress) = _randomSpot();
      final vehicle = Vehicle(leg, k % 5 < 3, _random.nextInt(4), progress);
      if (_free(vehicle, 25)) vehicles.add(vehicle);
    }
    _lastFront = car.frontPoint;
    _pickTarget();
  }

  static const goals = 3;

  (Leg, double) _randomSpot() {
    final a = _random.nextInt(City.count);
    final b = _random.nextInt(City.count - 1);
    final (start, step) = _random.nextBool() ? (b, 1) : (b + 1, -1);
    final leg = _random.nextBool()
        ? Leg(a, start, 0, step)
        : Leg(start, a, step, 0);
    return (leg, _random.nextDouble() * 0.9);
  }

  bool _free(Vehicle vehicle, double fromPlayer) =>
      (vehicle.position - car.center).distance > fromPlayer &&
      vehicles.every(
        (v) =>
            identical(v, vehicle) ||
            (v.position - vehicle.position).distance > 7,
      );

  /// Đưa xe kẹt ở xa sang đoạn đường khác để không khóa cả khu phố.
  void _clearJam(Vehicle vehicle) {
    if ((vehicle.position - car.center).distance < 60) return;
    for (var tries = 0; tries < 20; tries++) {
      final (leg, progress) = _randomSpot();
      vehicle.enter(leg, progress);
      if (_free(vehicle, 90)) return;
    }
  }

  final Random _random;
  final List<Vehicle> vehicles = [];
  final List<Walker> walkers = [
    for (final (i, (vertical, road, segment)) in City.crosswalks.indexed)
      Walker(vertical, road, segment, 1.0 + i * 1.7),
  ];

  int reached = 0;
  late Offset target;
  List<Offset> route = const [];
  double _routeTimer = 0;
  late Offset _lastFront;
  final Map<String, double> _cooldown = {};
  double _speeding = 0;
  double _wrongWay = 0;
  (int, int)? _node;
  Offset _entry = Offset.zero;
  final Set<Signal> _signals = {};

  @override
  String get name => 'Lái tự do';

  int get limit => _roadAt(car.center)?.$1.limit ?? 50;

  double get targetDistance => (target - car.center).distance;

  @override
  DriveStatus get status {
    final light = _lightAhead();
    return DriveStatus(
      number: min(reached + 1, goals),
      title: 'Đi tới điểm hẹn',
      hint: 'Theo vạch xanh trên bản đồ tới cột đỏ.',
      chip: 'Còn ${targetDistance.round()} m · tối đa $limit km/h',
      lamp: light,
    );
  }

  /// Đèn của ngã tư phía trước trong vòng 45 m.
  LampColor? _lightAhead() {
    final at = _roadAt(car.center);
    if (at == null || _node != null) return null;
    final (road, vertical) = at;
    final d = car.direction;
    final along = vertical ? d.dy : d.dx;
    if (along.abs() < 0.6) return null;
    final p = vertical ? car.center.dy : car.center.dx;
    final next = along > 0 ? (p / City.pitch).ceil() : (p / City.pitch).floor();
    if ((next * City.pitch - p).abs() > 45) return null;
    final other = (road.at / City.pitch).round();
    final (i, j) = vertical ? (other, next) : (next, other);
    if (!City.hasLight(i, j)) return null;
    return City.lamp(time, vertical: vertical);
  }

  /// Đường đang đi và có phải đường dọc không; null nếu ở trong nút giao.
  static (Road, bool)? _roadAt(Offset p) {
    final column = City.columns[City.nearest(p.dx)];
    final row = City.rows[City.nearest(p.dy)];
    final inX = (p.dx - column.at).abs() <= column.half;
    final inY = (p.dy - row.at).abs() <= row.half;
    if (inX == inY) return null;
    return inX ? (column, true) : (row, false);
  }

  void _pickTarget() {
    for (var tries = 0; tries < 50; tries++) {
      final vertical = _random.nextBool();
      final a = _random.nextInt(City.count);
      final along =
          (_random.nextInt(City.count - 1) +
              0.3 +
              _random.nextDouble() * 0.12) *
          City.pitch;
      final road = vertical ? City.columns[a] : City.rows[a];
      // Điểm hẹn nằm bên phải theo chiều đi ra xa góc tây nam.
      final side = road.bikeLane * (vertical ? 1 : -1);
      final p = vertical
          ? Offset(road.at + side, along)
          : Offset(along, road.at + side);
      final d = (p - car.center).distance;
      if (d > 120 && d < 260) {
        target = p;
        _updateRoute();
        return;
      }
    }
    target = car.center.dy < 200
        ? const Offset(306.2, 330)
        : const Offset(106.2, 30);
    _updateRoute();
  }

  /// Đường ngắn nhất theo lưới phố tới [target].
  void _updateRoute() {
    Offset node((int, int) n) => Offset(n.$1 * City.pitch, n.$2 * City.pitch);
    List<(int, int)> ends(Offset p) {
      final i = City.nearest(p.dx), j = City.nearest(p.dy);
      final column = City.columns[i];
      if ((p.dx - column.at).abs() <= column.half + 1) {
        final low = (p.dy / City.pitch).floor().clamp(0, City.count - 2);
        return [(i, low), (i, low + 1)];
      }
      final low = (p.dx / City.pitch).floor().clamp(0, City.count - 2);
      return [(low, j), (low + 1, j)];
    }

    double grid(Offset a, Offset b) =>
        (a.dx - b.dx).abs() + (a.dy - b.dy).abs();
    final from = car.center;
    final starts = ends(from), goalsAt = ends(target);
    if (starts.toSet().containsAll(goalsAt)) {
      final ahead = dot(target - from, car.direction) > 0;
      if (ahead) {
        route = [from, target];
        return;
      }
    }
    var best = double.infinity;
    for (final s in starts) {
      // Tránh dẫn người chơi quay đầu giữa đường.
      final behind = dot(node(s) - from, car.direction) < 0 ? 150.0 : 0.0;
      for (final g in goalsAt) {
        final cost =
            grid(from, node(s)) +
            grid(node(s), node(g)) +
            grid(node(g), target);
        if (cost + behind >= best) continue;
        best = cost + behind;
        final corner = (g.$1, s.$2);
        route = [from, node(s), node(corner), node(g), target];
      }
    }
  }

  void _offense(String text, int points, {double cooldown = 5}) {
    if ((_cooldown[text] ?? -100) + cooldown > time) return;
    _cooldown[text] = time;
    penalize(text, points);
    onSpeak?.call(text);
  }

  @override
  void step(double dt) {
    if (ended) return;
    time += dt;
    final before = car.position, heading = car.heading;
    final near = _nearestObstacle();
    car.step(dt);
    if (car.corners.any(City.solid)) {
      _undo(before, heading);
      _offense('Va vào nhà', 20);
    }
    final now = _nearestObstacle();
    if (now < 0 && now < near) {
      _undo(before, heading);
      _offense('Va chạm với xe khác', 20);
    }
    for (final v in vehicles) {
      v.step(dt, this, _random);
      if (v.jammed) _clearJam(v);
    }
    for (final w in walkers) {
      w.step(dt, car);
      if (car.speed.abs() > 0.3 && _overlaps(w.position, 0.25)) {
        penalize('Đâm vào người đi bộ', 100);
        return finish('Đâm vào người đi bộ', passed: false);
      }
    }
    _checkRules(dt);
    _lastFront = car.frontPoint;

    _routeTimer -= dt;
    if (_routeTimer <= 0) {
      _routeTimer = 0.5;
      _updateRoute();
    }
    if (targetDistance < 7 && car.kmh < 3) _arrive();
    if (score <= 0) finish('Hết điểm', passed: false);
  }

  void _arrive() {
    reached++;
    if (reached == goals) {
      final ok = score >= 80;
      finish('Đã tới đủ $goals điểm hẹn', passed: ok);
      onSpeak?.call('Bạn đã tới nơi');
      return;
    }
    notice('Đã tới điểm hẹn $reached');
    onSpeak?.call('Đã tới điểm hẹn. Đi tiếp tới điểm sau.');
    _pickTarget();
  }

  void _undo(Offset position, double heading) => car
    ..position = position
    ..heading = heading
    ..speed = 0;

  bool _overlaps(Offset p, double radius) => _gapTo(p, radius) < 0;

  /// Khoảng hở giữa thân xe và một vòng tròn.
  double _gapTo(Offset p, double radius) {
    final d = car.direction;
    final r = p - car.position;
    final x = dot(r, d).clamp(-Car.rearOverhang + 0.85, Car.front - 0.85);
    return (r - d * x).distance - Car.width / 2 - radius;
  }

  double _nearestObstacle() {
    var best = 1.0;
    for (final v in vehicles) {
      if ((v.position - car.center).distanceSquared > 64) continue;
      final d = unit(v.heading);
      for (final s
          in v.bike ? const [-0.6, 0.0, 0.6] : const [-1.4, 0.0, 1.4]) {
        best = min(best, _gapTo(v.position + d * s, v.bike ? 0.3 : 0.8));
      }
    }
    return best;
  }

  void _checkRules(double dt) {
    if (car.wheels.any((w) => !City.onRoad(w))) {
      _offense('Xe lên vỉa hè', 10);
    }
    final here = _roadAt(car.center);
    if (here != null) _checkRoad(here.$1, here.$2, dt);
    _checkLights();
    _checkTurn(here != null);
    _checkWalkers();
  }

  void _checkRoad(Road road, bool vertical, double dt) {
    if (car.kmh > road.limit + 2) {
      _speeding += dt;
      if (_speeding > 1.5) {
        _speeding = 0;
        _offense('Chạy quá ${road.limit} km/h', 5);
      }
    } else {
      _speeding = 0;
    }

    if (road.divided) {
      final onMedian = car.wheels.any((w) {
        final across = vertical ? w.dx - road.at : w.dy - road.at;
        final along = vertical ? w.dy : w.dx;
        final node = City.nearest(along) * City.pitch;
        return across.abs() < road.median && (along - node).abs() > 14;
      });
      if (onMedian) _offense('Đè lên dải phân cách', 10);
    }

    // Bên phải theo hướng đầu xe là phần đường của mình.
    final d = car.direction;
    final along = vertical ? d.dy : d.dx;
    final across = vertical ? car.center.dx - road.at : road.at - car.center.dy;
    final wrong =
        along.abs() > 0.8 && car.speed > 1 && across * along.sign < -0.5;
    _wrongWay = wrong ? _wrongWay + dt : 0;
    if (_wrongWay > 1.5) {
      _wrongWay = 0;
      _offense('Đi sang phần đường ngược chiều', 10);
    }
  }

  void _checkLights() {
    final front = car.frontPoint;
    final i = City.nearest(front.dx), j = City.nearest(front.dy);
    if (!City.hasLight(i, j) || car.speed < 0.3) return;
    final d = car.direction;
    final vertical = d.dy.abs() > d.dx.abs();
    final travel = vertical ? Offset(0, d.dy.sign) : Offset(d.dx.sign, 0);
    final road = vertical ? City.columns[i] : City.rows[j];
    final crossing = vertical ? City.rows[j] : City.columns[i];
    final center = Offset(City.columns[i].at, City.rows[j].at);
    final line = center - travel * City.stopOffset(crossing);
    final side = (front - center) - travel * dot(front - center, travel);
    if (side.distance > road.half) return;
    final crossed =
        dot(_lastFront - line, travel) < 0 && dot(front - line, travel) >= 0;
    if (crossed && City.lamp(time, vertical: vertical) == LampColor.red) {
      _offense('Vượt đèn đỏ', 20);
    }
  }

  void _checkTurn(bool onRoad) {
    final p = car.center;
    final i = City.nearest(p.dx), j = City.nearest(p.dy);
    final column = City.columns[i], row = City.rows[j];
    final inside =
        (p.dx - column.at).abs() <= column.half + 6 &&
        (p.dy - row.at).abs() <= row.half + 6;
    if (inside) {
      if (_node != (i, j)) {
        _node = (i, j);
        _entry = car.direction;
        _signals.clear();
      }
      _signals.add(car.signal);
      return;
    }
    if (_node == null) return;
    _node = null;
    final turn = _entry.dx * car.direction.dy - _entry.dy * car.direction.dx;
    if (!onRoad || turn.abs() < 0.7) return;
    final needed = turn > 0 ? Signal.left : Signal.right;
    if (!_signals.contains(needed)) {
      _offense('Rẽ không bật xi nhan', 5);
    }
  }

  void _checkWalkers() {
    if (car.speed < 0.8) return;
    final front = car.frontPoint;
    for (final w in walkers) {
      if (!w.onRoad || (w.position - front).distanceSquared > 36) continue;
      final d = car.direction;
      double along(Offset p) => dot(p - w.center, d);
      final crossing = along(_lastFront) < -1.6 && along(front) >= -1.6;
      if (crossing && dot(w.position - front, leftOf(d)).abs() < 4) {
        _offense('Không nhường người đi bộ', 10);
      }
    }
  }

  @override
  void paintScene(Scene scene, {bool cab = false}) =>
      CityView.paint(scene, this, cab: cab);

  @override
  void paintWorld(Scene scene) => CityView.paintWorld(scene);

  @override
  String get worldName => 'city';

  @override
  void paintMap(Canvas canvas, Size size) =>
      CityView.paintMap(canvas, size, this);
}
