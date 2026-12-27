import 'dart:math';
import 'dart:ui';

import 'car.dart';
import 'geometry.dart';
import 'haul_view.dart';
import 'highway.dart';
import 'scene.dart';
import 'session.dart';
import 'truck.dart';

/// Loại hàng. [rate] là tiền công cho mỗi ki lô mét, tính bằng nghìn đồng.
class Cargo {
  const Cargo(
    this.name,
    this.tonnes,
    this.rate,
    this.color, {
    this.trips = 0,
    this.flat = false,
  });

  final String name;
  final double tonnes;
  final int rate;
  final int color;

  /// Số chuyến phải giao xong trước khi được nhận loại hàng này.
  final int trips;

  /// Rơ moóc sàn, không có thùng kín.
  final bool flat;

  static const all = [
    Cargo('Gạo', 14, 420, 0xFFE9E4D4),
    Cargo('Trái cây', 9, 460, 0xFF3F8F5B),
    Cargo('Nước đóng chai', 18, 500, 0xFF2F6DB2),
    Cargo('Cá tra đông lạnh', 16, 580, 0xFFDDE7EE, trips: 2),
    Cargo('Thép cuộn', 24, 680, 0xFF7D858C, trips: 4, flat: true),
    Cargo('Máy móc', 22, 780, 0xFFD98E1F, trips: 6, flat: true),
    Cargo('Thiết bị y tế', 8, 900, 0xFFF4F4F0, trips: 9),
  ];
}

/// Một chuyến hàng giữa hai kho.
class Job {
  const Job(this.from, this.to, this.cargo);

  final int from, to;
  final Cargo cargo;

  Depot get start => Highway.depots[from];
  Depot get goal => Highway.depots[to];
  double get distance => (goal.at - start.at) % Highway.length;

  /// Tiền công khi giao nguyên vẹn và đúng hẹn, nghìn đồng.
  int get pay => (distance / 1000 * cargo.rate / 10).round() * 10;

  /// Hạn giao, giây.
  double get deadline => ((distance / 11 + 90) / 10).round() * 10;

  /// Các chuyến đang chờ ở kho [city]. Danh sách chỉ đổi sau mỗi chuyến.
  static List<Job> offers(int city, int trips) {
    final random = Random(trips * 31 + city);
    final open = [
      for (final c in Cargo.all)
        if (c.trips <= trips) c,
    ]..shuffle(random);
    final others = [
      for (var i = 0; i < Highway.depots.length; i++)
        if (i != city) i,
    ];
    return [
      for (var k = 0; k < min(open.length, 5); k++)
        Job(city, others[k % others.length], open[k]),
    ]..sort((a, b) => a.pay.compareTo(b.pay));
  }
}

enum TrafficKind {
  bike(1.0, 0.45),
  car(2.2, 0.9),
  lorry(4.0, 1.2);

  const TrafficKind(this.halfLength, this.halfWidth);
  final double halfLength, halfWidth;
}

/// Xe khác trên quốc lộ, luôn giữ làn của mình.
class Traffic {
  Traffic(this.kind, this.style, this.right, this.cruise);

  final TrafficKind kind;
  final int style;

  /// Vị trí ngang, âm là chiều ngược lại.
  final double right;
  final double cruise;
  double s = 0;
  double speed = 0;

  int get dir => right > 0 ? 1 : -1;
  Offset get position => Highway.at(s, right);
  double get heading => Highway.heading(s) + (dir > 0 ? 0 : pi);

  void step(double dt, HaulSession world) {
    var gap = double.infinity;
    void see(double at, double lateral, double halfLength, double halfWidth) {
      final ahead = Highway.gap(s, at) * dir;
      if (ahead <= 0 || (lateral - right).abs() > halfWidth + kind.halfWidth) {
        return;
      }
      gap = min(gap, ahead - halfLength - kind.halfLength);
    }

    for (final other in world.traffic) {
      if (identical(other, this) || other.dir != dir) continue;
      see(other.s, other.right, other.kind.halfLength, other.kind.halfWidth);
    }
    if (dir > 0) {
      for (final (at, lateral) in world.body) {
        see(at, lateral, 1.4, 1.5);
      }
    }
    final limit = min(cruise, sqrt(max(0, 2 * 2.6 * (gap - 3))));
    speed = max(0, speed + (limit - speed).clamp(-6.5 * dt, 1.6 * dt));
    s = Highway.wrap(s + speed * dir * dt);
  }
}

/// Chuyến xe đường dài: lấy hàng ở một kho, chạy quốc lộ, đỗ vào kho đích.
class HaulSession extends DriveSession {
  HaulSession(this.job, {Random? random, int cars = 18})
    : _random = random ?? Random(),
      super(Truck(tonnes: job.cargo.tonnes)) {
    truck
      ..belt = true
      ..place(
        Highway.at(job.start.at + 9, Depot.bay),
        Highway.heading(job.start.at + 4),
      );
    s = job.start.at;
    _locate();
    for (var i = 0; i < cars; i++) {
      final vehicle = _newTraffic(i);
      traffic.add(vehicle);
      _relocate(vehicle, -250 + _random.nextDouble() * 600);
    }
  }

  final Job job;
  final Random _random;
  final List<Traffic> traffic = [];
  Truck get truck => car as Truck;

  /// Vị trí của tâm đầu kéo trên quốc lộ.
  double s = 0;
  double right = 0;

  /// Các điểm dọc thân xe và rơ moóc, cho xe khác nhìn thấy.
  List<(double, double)> body = const [];

  double _speeding = 0;
  double _wrongWay = 0;
  double _parked = 0;
  double _signalAge = 10;
  int _lane = 0;
  final Map<String, double> _cooldown = {};

  @override
  String get name => 'Chuyến ${job.cargo.name} đi ${job.goal.name}';

  int get limit => _inYard ? 20 : Highway.limit(s);
  bool get _inYard => right > Highway.half + 0.5;

  /// Quãng còn lại tới kho đích, âm nếu đã chạy quá.
  double get remaining {
    final d = (job.goal.at - s) % Highway.length;
    return d > Highway.length - 200 ? d - Highway.length : d;
  }

  bool get late => time > job.deadline;

  /// Tiền nhận được, nghìn đồng: trừ theo hàng hư hại và 20% nếu trễ.
  int get earned =>
      passed ? (job.pay * score / 100 * (late ? 0.8 : 1) / 10).round() * 10 : 0;

  @override
  DriveStatus get status {
    final left = remaining;
    final String title, hint;
    if (_inYard && left > 200) {
      (title, hint) = (
        'Rời kho ${job.start.name}',
        'Gài D, chạy thẳng rồi nhập vào đường bên trái.',
      );
    } else if (_parked > 0) {
      (title, hint) = ('Đang giao hàng', 'Giữ xe đứng yên trong ô.');
    } else if (left < 90) {
      (title, hint) = (
        'Đỗ vào ô vàng',
        'Đưa cả đầu kéo và rơ moóc vào ô, rồi dừng hẳn.',
      );
    } else if (left < 450) {
      (title, hint) = (
        'Sắp tới kho ${job.goal.name}',
        'Bật xi nhan phải, sang làn ngoài và giảm tốc.',
      );
    } else {
      (title, hint) = (
        'Chở ${job.cargo.name} đi ${job.goal.name}',
        'Đi theo quốc lộ, kho nằm bên phải.',
      );
    }
    final rest = max(0, job.deadline - time).round();
    final clock = '${rest ~/ 60}:${(rest % 60).toString().padLeft(2, '0')}';
    return DriveStatus(
      title: title,
      hint: hint,
      chip:
          'Còn ${_distance(max(0, left))} · '
          '${late ? 'trễ hẹn' : 'hạn $clock'} · tối đa $limit',
    );
  }

  static String _distance(double metres) => metres >= 1000
      ? '${(metres / 1000).toStringAsFixed(1).replaceAll('.', ',')} km'
      : '${(metres / 10).round() * 10} m';

  Traffic _newTraffic(int i) {
    final random = _random.nextDouble();
    final side = i.isEven ? 1 : -1;
    return switch (i % 9) {
      0 || 1 || 2 => Traffic(
        TrafficKind.car,
        _random.nextInt(4),
        side * Highway.inner,
        18.5 + random * 3,
      ),
      3 || 4 => Traffic(
        TrafficKind.bike,
        _random.nextInt(4),
        side * Highway.shoulder,
        9 + random * 3,
      ),
      5 || 6 => Traffic(
        TrafficKind.lorry,
        _random.nextInt(4),
        side * Highway.outer,
        14 + random * 2.5,
      ),
      _ => Traffic(
        TrafficKind.car,
        _random.nextInt(4),
        side * Highway.outer,
        15 + random * 3,
      ),
    };
  }

  /// Đặt xe cách người chơi [offset] mét, tìm chỗ trống gần đó.
  void _relocate(Traffic vehicle, double offset) {
    for (var tries = 0; tries < 12; tries++) {
      vehicle
        ..s = Highway.wrap(s + offset)
        ..speed = vehicle.cruise;
      final free =
          traffic.every(
            (o) =>
                identical(o, vehicle) ||
                (o.right - vehicle.right).abs() > 1.6 ||
                Highway.gap(o.s, vehicle.s).abs() > 22,
          ) &&
          body.every(
            (b) =>
                (b.$2 - vehicle.right).abs() > 3 ||
                Highway.gap(b.$1, vehicle.s).abs() > 40,
          );
      if (free) return;
      offset += offset > 0 ? 24 : -24;
    }
  }

  void _locate() {
    final (along, lateral) = Highway.locate(truck.center, s);
    s = along;
    right = lateral;
    body = [
      for (final x in const [4.0, 1.5]) Highway.locate(truck.local(x, 0), s),
      for (final x in const [0.0, 2.6, 5.2, 7.8, 9.2])
        Highway.locate(truck.trailerLocal(x, 0), s),
    ];
  }

  void _offense(String text, int points, {double cooldown = 6}) {
    if ((_cooldown[text] ?? -100) + cooldown > time) return;
    _cooldown[text] = time;
    penalize(text, points);
    onSpeak?.call(text);
  }

  @override
  void step(double dt) {
    if (ended) return;
    time += dt;
    final position = truck.position;
    final heading = truck.heading, trailer = truck.trailerHeading;
    final near = _nearestGap();
    final roadBefore = Highway.heading(s);
    truck.step(dt);
    _locate();
    _holdLane(roadBefore, dt);
    _keepInside();
    final now = _nearestGap();
    if (now < 0 && now < near) {
      truck
        ..position = position
        ..heading = heading
        ..trailerHeading = trailer
        ..speed = 0
        ..cruise = null;
      _offense('Va chạm với xe khác', 20);
    }
    _locate();
    for (final v in traffic) {
      v.step(dt, this);
      final d = Highway.gap(s, v.s);
      if (d > 430) {
        _relocate(v, v.dir > 0 ? -300 : 400);
      } else if (d < -320) {
        _relocate(v, 400);
      }
    }
    _checkRules(dt);
    _checkGoal(dt);
    if (score <= 0) finish('Hàng hư hỏng hết', passed: false);
  }

  /// Khi buông vô lăng ở tốc độ cao, xe tự ôm theo độ cong của đường.
  void _holdLane(double roadBefore, double dt) {
    if (truck.steer != 0 || truck.speed < 8 || _inYard) return;
    final road = Highway.heading(s);
    final off = wrapAngle(road - truck.heading);
    if (off.abs() > 0.35) return;
    truck.heading = wrapAngle(
      truck.heading + wrapAngle(road - roadBefore) + off * min(1, 0.9 * dt),
    );
  }

  /// Hộ lan, dải phân cách và tường kho: xe trượt dọc theo, hàng bị hư.
  void _keepInside() {
    var worst = 0.0;
    var shift = Offset.zero;
    var front = false;
    final corners = [...truck.corners, ...truck.trailerCorners];
    for (final (i, p) in corners.indexed) {
      final (at, lateral) = Highway.locate(p, s);
      final push = Highway.push(at, lateral);
      if (push == null) continue;
      final amount = push.$1.abs() + push.$2.abs();
      if (amount <= worst) continue;
      worst = amount;
      front = i < 2;
      final d = unit(Highway.heading(at));
      shift = d * push.$1 - leftOf(d) * push.$2;
    }
    if (worst == 0) return;
    truck.position += shift;
    final d = truck.direction * truck.speed.sign;
    final into = -dot(d, shift / shift.distance);
    if (front && into > 0) {
      // Đầu xe bị hất dần cho song song với vật cản.
      final turn = dot(leftOf(d), shift) > 0 ? 1 : -1;
      truck.heading = wrapAngle(
        truck.heading + turn * min(0.03, into * 0.12) * truck.speed.sign,
      );
    }
    if (truck.speed.abs() > 1.5 && into > 0.02) {
      _offense('Quẹt vào lề', into > 0.3 ? 10 : 5);
      truck.cruise = null;
    }
    truck.speed *= 1 - min(0.5, 0.02 + max(0, into) * 0.25);
  }

  /// Khoảng hở nhỏ nhất tới xe khác, âm khi đã chạm.
  double _nearestGap() {
    var best = 1.0;
    final tractor = truck.local((Truck.front - Truck.rearOverhang) / 2, 0);
    final trailer = truck.trailerLocal(
      (Truck.trailerRear - Truck.trailerFront) / 2,
      0,
    );
    for (final v in traffic) {
      if (v.dir < 0 || Highway.gap(s, v.s).abs() > 30) continue;
      final p = v.position, d = unit(v.heading);
      final r = v.kind.halfWidth;
      final reach = v.kind.halfLength - r;
      for (final x in [-reach, 0.0, reach]) {
        final q = p + d * x;
        best = min(
          best,
          min(
                _boxGap(
                  q - tractor,
                  truck.heading,
                  (Truck.front + Truck.rearOverhang) / 2,
                ),
                _boxGap(
                  q - trailer,
                  truck.trailerHeading,
                  (Truck.trailerRear + Truck.trailerFront) / 2,
                ),
              ) -
              r,
        );
      }
    }
    return best;
  }

  static double _boxGap(Offset p, double heading, double half) {
    final d = unit(heading);
    final x = dot(p, d).abs() - half;
    final y = dot(p, leftOf(d)).abs() - Truck.width / 2;
    if (x < 0 && y < 0) return max(x, y);
    return Offset(max(0, x), max(0, y)).distance;
  }

  void _checkRules(double dt) {
    if (!_inYard && truck.kmh > limit + 5) {
      _speeding += dt;
      if (_speeding > 2) {
        _speeding = 0;
        _offense('Chạy quá $limit km/h', 3, cooldown: 12);
      }
    } else {
      _speeding = 0;
    }

    final along = dot(truck.direction, unit(Highway.heading(s)));
    _wrongWay = !_inYard && along * truck.speed < -1.5 ? _wrongWay + dt : 0;
    if (_wrongWay > 2) {
      _wrongWay = 0;
      _offense('Chạy ngược chiều', 10);
    }

    _signalAge = truck.signal == Signal.none ? _signalAge + dt : 0;
    final lane = _inYard
        ? 3
        : right < Highway.laneLine
        ? 1
        : 2;
    // Lề khoảng 0,6 m quanh vạch để không bắt lỗi khi chỉ chạm vạch.
    final settled = (right - Highway.laneLine).abs() > 0.6;
    if (lane != _lane && settled) {
      if (_lane != 0 && _signalAge > 3 && truck.speed > 1) {
        _offense('Chuyển hướng không bật xi nhan', 2, cooldown: 8);
      }
      _lane = lane;
    }
  }

  /// Đầu kéo và rơ moóc nằm gọn trong ô đỗ của kho đích.
  bool get inBay =>
      [truck.frontPoint, truck.trailerLocal(Truck.trailerRear, 0)].every((p) {
        final (at, lateral) = Highway.locate(p, s);
        return Highway.gap(job.goal.at, at).abs() < Depot.bayHalfLength &&
            (lateral - Depot.bay).abs() < Depot.bayHalfWidth - 0.6;
      });

  void _checkGoal(double dt) {
    if (remaining < -95 && !_inYard) {
      _offense('Chạy quá kho, phải vòng lại', 10);
      s = Highway.wrap(job.goal.at - 300);
      truck.place(Highway.at(s, Highway.outer), Highway.heading(s));
      _lane = 2;
      _locate();
      for (final v in traffic) {
        if (v.dir > 0 && Highway.gap(s, v.s).abs() < 60) _relocate(v, 200);
      }
      return;
    }
    _parked = truck.stopped && inBay ? _parked + dt : 0;
    if (_parked > 1.5) {
      finish(
        late ? 'Đã giao hàng nhưng trễ hẹn' : 'Đã giao hàng đúng hẹn',
        passed: true,
      );
      onSpeak?.call('Đã giao hàng');
    }
  }

  @override
  void paintScene(Scene scene, {bool cab = false}) =>
      HaulView.paint(scene, this, cab: cab);

  @override
  void paintWorld(Scene scene) => HaulView.paintWorld(scene, this);

  @override
  String get worldName => 'highway';

  @override
  double get worldRadius => Highway.length / 2;

  @override
  void paintMap(Canvas canvas, Size size) =>
      HaulView.paintMap(canvas, size, this);
}
