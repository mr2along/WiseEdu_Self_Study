import 'dart:math';
import 'dart:ui';

import 'geometry.dart';

enum Signal { none, left, right }

enum Transmission {
  automatic('Số tự động'),
  manual('Số sàn');

  const Transmission(this.label);
  final String label;
}

/// Xe tập lái cỡ hạng B. Mô hình hai bánh: gốc xe là tâm trục sau.
///
/// Số sàn được đơn giản hóa: không có chân côn, nhưng vẫn phải chọn số, giữ
/// vòng tua và có thể chết máy.
class Car {
  Car({
    this.position = Offset.zero,
    this.heading = north,
    this.transmission = Transmission.automatic,
  });

  // Kích thước tối thiểu của xe hạng B theo QCVN 15:2026/BCA, có dư một chút.
  static const length = 4.4;
  static const width = 1.7;
  static const wheelbase = 2.6;
  static const track = 1.5;
  static const rearOverhang = 0.95;
  static const front = length - rearOverhang;

  /// Góc bánh trước lớn nhất, cho bán kính quay vòng 5,1 m.
  static const maxSteerAngle = 0.62;
  static const redline = 4000.0;

  static const _rpmPerKmh = [0.0, 118.0, 68.0, 44.0, 32.0];
  static const _gearForce = [0.0, 3.2, 2.4, 1.6, 1.1];

  final Transmission transmission;
  Offset position;
  double heading;

  /// Mét trên giây, âm khi lùi.
  double speed = 0;

  /// Từ -1 (hết lái trái) đến 1 (hết lái phải).
  double steer = 0;
  double throttle = 0;
  double brake = 0;

  /// -1 là số lùi, 0 là N. Số tự động dùng 1 cho D.
  int gear = 0;
  Signal signal = Signal.none;
  bool hazard = false;
  bool belt = false;
  bool engine = true;
  bool handbrake = false;

  /// Độ dốc theo hướng đầu xe, dương khi lên dốc.
  double grade = 0;
  double odometer = 0;
  int stalls = 0;
  double _stallTimer = 0;
  double _lugging = 0;

  bool get isManual => transmission == Transmission.manual;
  bool get stalled => _stallTimer > 0;
  int get topGear => isManual ? 4 : 1;
  double get kmh => speed.abs() * 3.6;
  bool get stopped => speed.abs() < 0.05;

  String get gearLabel => switch (gear) {
    -1 => 'R',
    0 => 'N',
    _ => isManual ? '$gear' : 'D',
  };

  double get rpm {
    if (stalled || !engine) return 0;
    if (!isManual) return 800 + throttle * 1400 + min(kmh, 60) * 20;
    final ratio = gear == 0 ? 0.0 : _rpmPerKmh[gear.abs()];
    return max(800 + throttle * 900, kmh * ratio + throttle * 200);
  }

  Offset get direction => unit(heading);

  /// Đổi điểm trên xe (tới trước, sang trái) ra tọa độ sân.
  Offset local(double forward, double left) {
    final d = direction;
    return position + d * forward + leftOf(d) * left;
  }

  Offset get frontPoint => local(front, 0);
  Offset get center => local(wheelbase / 2, 0);

  /// Bánh trước trái, trước phải, sau trái, sau phải.
  List<Offset> get wheels => [
    local(wheelbase, track / 2),
    local(wheelbase, -track / 2),
    local(0, track / 2),
    local(0, -track / 2),
  ];

  List<Offset> get corners => [
    local(front, width / 2),
    local(front, -width / 2),
    local(-rearOverhang, -width / 2),
    local(-rearOverhang, width / 2),
  ];

  void place(Offset frontPoint, double heading) {
    this.heading = heading;
    position = frontPoint - unit(heading) * front;
    speed = steer = throttle = brake = grade = 0;
    gear = 0;
    signal = Signal.none;
    hazard = handbrake = false;
    engine = true;
    _stallTimer = _lugging = 0;
  }

  /// Chỉ tắt máy khi xe đã dừng.
  void toggleEngine() {
    if (!engine || stopped) engine = !engine;
  }

  /// Chỉ cho đổi giữa tiến và lùi khi xe gần như đứng yên.
  bool shift(int value) {
    if (value < -1 || value > topGear) return false;
    if (value * speed < 0 && speed.abs() > 0.6) return false;
    gear = value;
    return true;
  }

  void step(double dt) {
    if (_stallTimer > 0) {
      _stallTimer = max(0, _stallTimer - dt);
      if (_stallTimer == 0) gear = 0;
    }
    _checkStall(dt);

    var force = -9.8 * grade / sqrt(1 + grade * grade);
    if (gear != 0 && !stalled && engine) {
      final sign = gear.sign;
      final along = speed * sign;
      final strength = isManual ? _gearForce[gear.abs()] : 3.0;
      if (throttle > 0.02) {
        final limit = isManual ? 4600 / _rpmPerKmh[gear.abs()] / 3.6 : 25.0;
        force += sign * strength * throttle * max(0, 1 - pow(along / limit, 2));
      } else if (brake < 0.02) {
        // Xe tự bò khi nhả hết ga và phanh.
        final creep = isManual ? 1.2 * gear.abs() : 1.4;
        if (along < creep) force += sign * 0.55;
      }
    }

    final resist =
        brake * 7 +
        (handbrake ? 6 : 0) +
        (throttle > 0.02 ? 0.05 : 0.2) +
        0.06 * speed.abs();
    final next = speed + force * dt;
    if (next.abs() <= resist * dt) {
      speed = 0;
    } else {
      speed = next - next.sign * resist * dt;
    }

    final distance = speed * dt;
    final turn = -distance / wheelbase * tan(steer * maxSteerAngle);
    position += unit(heading + turn / 2) * distance;
    heading = wrapAngle(heading + turn);
    odometer += distance.abs();
  }

  void _checkStall(double dt) {
    final lugging = isManual && !stalled && gear >= 3 && speed.abs() < 1.6;
    _lugging = lugging ? _lugging + dt : 0;
    if (_lugging > 0.8) {
      _lugging = 0;
      _stallTimer = 1.5;
      stalls++;
    }
  }
}
