import 'dart:math';
import 'dart:ui';

import 'car.dart';
import 'geometry.dart';

/// Xe đầu kéo và sơ mi rơ moóc. Gốc xe là tâm trục sau của đầu kéo.
class Truck extends Car {
  Truck({required this.tonnes});

  static const wheelbase = 3.8;
  static const front = 5.2;
  static const rearOverhang = 0.9;
  static const width = 2.5;

  /// Mâm kéo, tính từ trục sau đầu kéo.
  static const hitch = 0.3;

  /// Rơ moóc: khoảng cách từ chốt kéo tới đầu, tới cụm trục và tới đuôi.
  static const trailerFront = 1.5;
  static const trailerAxle = 7.4;
  static const trailerRear = 10.4;
  static const topSpeed = 90 / 3.6;
  static const _maxSteer = 0.66;
  static const _maxFold = 1.35;

  /// Khối lượng hàng, tấn. Hàng nặng thì tăng tốc và phanh chậm hơn.
  final double tonnes;
  double trailerHeading = north;

  /// Tốc độ đang được giữ tự động, mét trên giây.
  double? cruise;

  @override
  Offset get frontPoint => local(front, 0);
  @override
  Offset get center => local(2, 0);
  @override
  List<Offset> get wheels => [
    local(wheelbase, 1.1),
    local(wheelbase, -1.1),
    local(0, 1.1),
    local(0, -1.1),
  ];
  @override
  List<Offset> get corners => [
    local(front, width / 2),
    local(front, -width / 2),
    local(-rearOverhang, -width / 2),
    local(-rearOverhang, width / 2),
  ];

  /// Điểm trên rơ moóc, tính từ chốt kéo lùi về sau và sang trái.
  Offset trailerLocal(double back, double left) {
    final d = unit(trailerHeading);
    return local(hitch, 0) - d * back + leftOf(d) * left;
  }

  List<Offset> get trailerCorners => [
    trailerLocal(-trailerFront, width / 2),
    trailerLocal(-trailerFront, -width / 2),
    trailerLocal(trailerRear, -width / 2),
    trailerLocal(trailerRear, width / 2),
  ];

  /// Góc gập giữa đầu kéo và rơ moóc.
  double get fold => wrapAngle(heading - trailerHeading);

  static int _gearAt(double kmh) => (kmh / 7.5).floor().clamp(0, 11) + 1;

  @override
  String get gearLabel => gear > 0 ? 'D${_gearAt(kmh)}' : super.gearLabel;

  @override
  double get rpm {
    if (gear <= 0) return 650 + throttle * 700;
    final part = kmh / 7.5 - (_gearAt(kmh) - 1);
    return 900 + part.clamp(0.0, 1.0) * 700 + throttle * 200;
  }

  @override
  void place(Offset frontPoint, double heading) {
    super.place(frontPoint, heading);
    position = frontPoint - unit(heading) * front;
    trailerHeading = heading;
    cruise = null;
  }

  @override
  void step(double dt) {
    if (brake > 0.05 || gear != 1) cruise = null;
    var pedal = throttle;
    var braking = brake;
    if (cruise case final target?) {
      pedal = max(pedal, ((target - speed) * 0.8).clamp(0.0, 1.0));
      if (throttle < 0.02 && speed > target + 0.6) braking = 0.1;
    }

    final load = tonnes / 24;
    var force = 0.0;
    if (gear != 0) {
      final along = speed * gear;
      final limit = gear > 0 ? topSpeed : 3.5;
      if (pedal > 0.02) {
        force =
            gear *
            (2.2 - 0.8 * load) *
            pedal *
            max(0, 1 - pow(max(0, along) / limit, 2));
      } else if (braking < 0.02 && along < 0.9) {
        force = gear * 0.5;
      }
    }
    final resist =
        braking * (6.2 - 1.2 * load) +
        (pedal > 0.02 ? 0.03 : 0.12) +
        0.012 * speed.abs();
    final next = speed + force * dt;
    speed = next.abs() <= resist * dt ? 0 : next - next.sign * resist * dt;

    // Chạy càng nhanh thì vô lăng càng nhẹ góc, để không lật lái trên cao tốc.
    final lock = _maxSteer / (1 + pow(speed / 9, 2));
    final distance = speed * dt;
    final turn = -distance / wheelbase * tan(steer * lock);
    final before = heading;
    position += unit(heading + turn / 2) * distance;
    heading = wrapAngle(heading + turn);
    _pull(distance, before + turn / 2);
    odometer += distance.abs();
  }

  /// Rơ moóc xoay theo chốt kéo. Khi lùi, góc gập tự lớn dần như xe thật.
  void _pull(double distance, double middle) {
    final angle = wrapAngle(middle - trailerHeading);
    final hitchTurn = wrapAngle(heading - middle) * 2;
    trailerHeading = wrapAngle(
      trailerHeading +
          (distance * sin(angle) + hitch * hitchTurn * cos(angle)) /
              trailerAxle,
    );
    if (fold.abs() > _maxFold) {
      trailerHeading = wrapAngle(heading - fold.sign * _maxFold);
      if (speed < 0) speed = 0;
    }
  }
}
