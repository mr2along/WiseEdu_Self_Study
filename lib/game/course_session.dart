import 'dart:math';
import 'dart:ui';

import 'car.dart';
import 'course.dart';
import 'course_view.dart';
import 'geometry.dart';
import 'scene.dart';
import 'session.dart';

/// Chấm điểm bài sát hạch trong hình hạng B.
///
/// Mức trừ theo Phụ lục của Thông tư 12/2025/TT-BCA. Khi luyện một bài
/// ([practice] khác null), lỗi bị đình chỉ sẽ đưa xe về đầu bài thay vì kết
/// thúc.
class CourseSession extends DriveSession {
  CourseSession({
    required Transmission transmission,
    this.practice,
    Random? random,
  }) : super(Car(transmission: transmission)) {
    lessons = [
      for (final lesson in Course.lessons)
        if (practice == null || lesson.number == practice)
          // QCVN 15:2026/BCA: bài thay đổi số không áp dụng cho số tự động.
          if (car.isManual || lesson.kind != LessonKind.gears) lesson,
    ];
    if (practice == null) {
      _hazardGate = _hazardGates[(random ?? Random()).nextInt(3)];
    }
    _respawn();
  }

  static const speedLimit = 24.0;
  static const timeLimit = 18 * 60.0;
  static const _hazardGates = [
    Gate(Offset(40.5, 4), south, 3.5),
    Gate(Offset(4, -20.5), west, 3.5),
    Gate(Offset(-23.5, -9), north, 3.5),
  ];

  final int? practice;
  late final List<Lesson> lessons;

  int _index = 0;
  bool _active = false;
  double _lessonTime = 0;
  late Offset _lastFront;
  late Offset _lastRear;

  /// Lệnh xuất phát, tính từ lúc thắt dây.
  double? _startOrder;
  bool _leftSignalSeen = false;

  double? _stopTime;
  double _stopGap = 0;
  bool _stopShort = false;
  bool _stopDone = false;
  bool _touching = false;
  double _touchTime = 0;
  bool _stripMissed = false;
  bool parked = false;
  bool _reachedUp = false;
  bool _reachedDown = false;
  bool _greenPenalty = false;
  double _greenTime = 0;
  bool _lineCrossed = false;
  bool _stoppedAtRed = false;
  double _speeding = 0;
  double _overtime = 0;
  int _stalls = 0;
  bool _overRev = false;

  Gate? _hazardGate;
  double? _hazardStart;
  bool _hazardStopped = false;
  bool _hazardPressed = false;
  bool _hazardLate = false;
  bool _hazardUnpressed = false;
  bool _hazardClearing = false;

  Lesson? get lesson => _index < lessons.length ? lessons[_index] : null;
  bool get lessonActive => _active;
  bool get hazardOn => _hazardStart != null && time - _hazardStart! < 8;

  /// Đèn ngã tư: đỏ 12 giây, xanh 30 giây, vàng 3 giây.
  LampColor get lamp {
    final t = time % 45;
    return t < 12
        ? LampColor.red
        : t < 42
        ? LampColor.green
        : LampColor.yellow;
  }

  @override
  String get name => practice == null ? 'Thi sa hình' : 'Luyện bài $practice';

  @override
  DriveStatus get status {
    if (hazardOn) {
      return DriveStatus(
        title: 'Tình huống nguy hiểm',
        hint: _hazardStopped
            ? 'Bấm nút đèn khẩn cấp, chờ hết báo.'
            : 'Phanh dừng xe ngay rồi bấm đèn khẩn cấp.',
        alert: true,
      );
    }
    if (_hazardClearing) {
      return const DriveStatus(
        title: 'Hết tình huống',
        hint: 'Tắt đèn khẩn cấp rồi mới đi tiếp.',
        alert: true,
      );
    }
    final current = lesson;
    if (current == null) return const DriveStatus(title: '', hint: '');
    String? chip;
    final stop = current.stop;
    if (_active && stop != null && !_lineCrossed) {
      final gap = stop.gap(car.frontPoint);
      if (gap > -1.5 && gap < 12) {
        chip = gap >= 0
            ? 'Cách vạch ${gap.toStringAsFixed(1).replaceAll('.', ',')} m'
            : 'Quá vạch';
      }
    }
    if (parked) chip = 'Đã vào ô, cho xe ra';
    return DriveStatus(
      number: current.number,
      title: current.title,
      hint: current.kind == LessonKind.start ? _startHint : current.hint,
      chip: chip,
      lamp: current.kind == LessonKind.junction ? lamp : null,
    );
  }

  String get _startHint => !car.belt
      ? 'Bấm nút dây an toàn để bắt đầu.'
      : !car.engine
      ? 'Bấm nút khởi động máy.'
      : car.handbrake
      ? 'Nhả phanh tay, vào số rồi bật xi nhan trái.'
      : lesson!.hint;

  void _respawn() {
    final (at, heading) = Course.spawn(practice ?? 1);
    car
      ..place(at, heading)
      ..belt = practice != null && practice != 1
      ..engine = practice != null && practice != 1
      ..handbrake = practice == null || practice == 1;
    _lastFront = car.frontPoint;
    _lastRear = car.position;
    _resetLesson();
    _index = 0;
    _startOrder = null;
    _leftSignalSeen = false;
    _speeding = 0;
  }

  void _resetLesson() {
    _active = false;
    _lessonTime = 0;
    _stopTime = null;
    _stopShort = _stopDone = false;
    _touching = false;
    _touchTime = 0;
    _stripMissed = parked = false;
    _reachedUp = _reachedDown = false;
    _greenPenalty = _lineCrossed = _stoppedAtRed = false;
    _greenTime = 0;
  }

  /// Lỗi bị đình chỉ sát hạch.
  void _fail(String reason) {
    if (ended) return;
    if (practice == null) {
      events.add(DriveEvent(reason, 0, time));
      finish(reason, passed: false);
      onSpeak?.call('Không đạt. $reason');
    } else {
      notice('$reason. Làm lại từ đầu bài.');
      onSpeak?.call('$reason. Làm lại.');
      score = 100;
      _respawn();
    }
  }

  static bool _crossed(Gate gate, Offset before, Offset now) =>
      gate.gap(before) > 0 && gate.gap(now) <= 0 && gate.covers(now);

  @override
  void step(double dt) {
    if (ended) return;
    time += dt;
    car.grade = _gradeAt(car);
    car.step(dt);
    final front = car.frontPoint, rear = car.position;
    final lastFront = _lastFront, lastRear = _lastRear;
    _lastFront = front;
    _lastRear = rear;

    _checkEngine();
    _checkSpeed(dt);
    if (!_checkBounds(dt)) return;
    _checkHazard(lastFront, front);
    if (time > timeLimit) {
      _overtime += dt;
      if (_overtime >= 3) {
        _overtime -= 3;
        penalize('Quá tổng thời gian', 1);
      }
    }

    final current = lesson;
    if (current == null) return;
    if (current.kind == LessonKind.start) {
      _stepStart(current, lastFront, front);
      return;
    }
    if (!_active) {
      if (!_crossed(current.begin, lastFront, front)) return;
      _active = true;
      _lessonTime = 0;
      _stalls = car.stalls;
      onSpeak?.call('Bài ${current.number}. ${current.title}');
    }
    _lessonTime += dt;
    switch (current.kind) {
      case LessonKind.pedestrian || LessonKind.railway:
        _stepStop(current, front, slope: false);
        if (_crossed(current.end, lastFront, front)) _complete();
      case LessonKind.slope:
        _stepStop(current, front, slope: true);
        if (!ended && _active && _crossed(current.end, lastFront, front)) {
          _complete();
        }
      case LessonKind.junction:
        _stepJunction(current, lastFront, front, dt);
      case LessonKind.tracks:
        _stepStrip();
        if (_active) _stepFigure(current, lastRear, rear);
      case LessonKind.winding:
        _stepFigure(current, lastRear, rear);
      case LessonKind.parkIn || LessonKind.parkSide:
        _stepParking(current, lastRear, rear);
      case LessonKind.gears:
        _stepGears(current, lastFront, front);
      case LessonKind.finish:
        if (_crossed(current.end, lastFront, front)) {
          if (car.signal != Signal.right) {
            penalize('Không bật xi nhan phải khi kết thúc', 5);
          }
          _complete();
        }
      case LessonKind.start:
        break;
    }
  }

  static double _gradeAt(Car car) {
    final ahead = car.local(Car.wheelbase, 0);
    return (Course.height(ahead) - Course.height(car.position)) / Car.wheelbase;
  }

  void _checkEngine() {
    if (car.stalls > _stalls) {
      _stalls = car.stalls;
      penalize('Xe chết máy', 5);
    }
    final over = car.isManual && car.rpm > Car.redline;
    if (over && !_overRev) penalize('Vòng tua quá 4.000 vòng/phút', 5);
    _overRev = over || (_overRev && car.rpm > Car.redline - 400);
  }

  void _checkSpeed(double dt) {
    final free = _active && lesson?.kind == LessonKind.gears;
    if (car.kmh <= speedLimit + 0.3 || free) {
      _speeding = 0;
      return;
    }
    _speeding += dt;
    if (_speeding >= 3) {
      _speeding -= 3;
      penalize('Chạy quá 24 km/h', 1);
    }
  }

  /// Trả về false nếu xe vừa bị đưa về đầu bài hoặc bài thi đã dừng.
  bool _checkBounds(double dt) {
    var worst = 0.0;
    for (final wheel in car.wheels) {
      if (Course.wrongWay.contains(wheel)) {
        _fail('Đi sai hướng ở ngã tư');
        return false;
      }
      worst = max(worst, Course.region.outside(wheel));
    }
    final figure = _active && lesson!.isFigure;
    if (figure) {
      if (worst > 1.2) {
        _fail('Đi ra ngoài hình sát hạch');
        return false;
      }
      // Trễ 5 cm để một lần đè vạch không bị tính nhiều lần.
      if (worst > 0 || (_touching && _wheelsNearEdge())) {
        if (!_touching) {
          _touchTime = 0;
          penalize('Bánh xe đè vạch', 5);
        }
        _touching = true;
        _touchTime += dt;
        if (_touchTime >= 5) {
          _touchTime -= 5;
          penalize('Đè vạch quá 5 giây', 5);
        }
      } else {
        _touching = false;
      }
    } else if (worst > 0.2) {
      _fail('Xe lên vỉa hè');
      return false;
    }
    return !ended;
  }

  bool _wheelsNearEdge() => car.wheels.any(
    (w) => List.generate(
      4,
      (i) => w + unit(i * pi / 2) * 0.05,
    ).any((p) => !Course.region.contains(p)),
  );

  void _checkHazard(Offset lastFront, Offset front) {
    final gate = _hazardGate;
    if (gate != null && !_active && _crossed(gate, lastFront, front)) {
      _hazardGate = null;
      _hazardStart = time;
      onSpeak?.call('Tình huống nguy hiểm');
    }
    final start = _hazardStart;
    if (start == null) return;
    final t = time - start;
    _hazardStopped |= car.stopped;
    _hazardPressed |= car.hazard;
    if (t > 3 && !_hazardStopped && !_hazardLate) {
      _hazardLate = true;
      penalize('Không dừng xe trong 3 giây', 10);
    }
    if (t > 5 && !_hazardPressed && !_hazardUnpressed) {
      _hazardUnpressed = true;
      penalize('Không bấm nút khẩn cấp trong 5 giây', 10);
    }
    if (t < 8) return;
    if (!_hazardClearing) {
      _hazardClearing = true;
      onSpeak?.call('Hết tình huống nguy hiểm');
    }
    if (!car.hazard) {
      _endHazard();
    } else if (car.speed.abs() > 0.5) {
      penalize('Chưa tắt đèn khẩn cấp đã đi tiếp', 10);
      _endHazard();
    }
  }

  void _endHazard() {
    _hazardStart = null;
    _hazardClearing = false;
  }

  void _stepStart(Lesson lesson, Offset lastFront, Offset front) {
    if (_startOrder == null) {
      if (car.belt) {
        _startOrder = time;
        onSpeak?.call('Mời xuất phát');
      } else if (_crossed(lesson.begin, lastFront, front)) {
        penalize('Không thắt dây an toàn', 5);
        _startOrder = time;
      } else {
        return;
      }
    }
    if (!_active) {
      final waited = time - _startOrder!;
      if (waited > 20 && !_greenPenalty) {
        _greenPenalty = true;
        penalize('Quá 20 giây chưa xuất phát', 5);
      }
      if (waited > 30) {
        _fail('Quá 30 giây chưa xuất phát');
        return;
      }
      if (_lineReached(lesson.begin, front)) {
        _active = true;
        _leftSignalSeen = car.signal == Signal.left;
        if (!_leftSignalSeen) penalize('Không bật xi nhan trái', 5);
      }
      return;
    }
    if (_crossed(lesson.end, lastFront, front)) {
      if (_leftSignalSeen && car.signal == Signal.left) {
        penalize('Không tắt xi nhan trái sau 5 m', 5);
      }
      _complete();
    }
  }

  static bool _lineReached(Gate gate, Offset front) => gate.gap(front) <= 0;

  void _stepStop(Lesson lesson, Offset front, {required bool slope}) {
    final gap = lesson.stop!.gap(front);
    if (!_stopDone && !_lineCrossed && car.stopped && gap < 4) {
      if (gap > 0.5) {
        _stopShort = true;
      } else if (gap >= 0) {
        _stopDone = true;
        _stopTime = time;
        _stopGap = gap;
      } else {
        _lineCrossed = true;
        if (slope) return _fail('Dừng quá vạch trên dốc');
        penalize('Dừng quá vạch', 5);
      }
    }
    if (_stopDone && !_lineCrossed) {
      if (gap < 0) {
        _lineCrossed = true;
      } else if (slope) {
        if (gap - _stopGap > 0.5) return _fail('Xe tụt dốc quá 50 cm');
        if (time - _stopTime! > 30) {
          return _fail('Quá 30 giây chưa qua vạch trên dốc');
        }
      }
      return;
    }
    if (!_lineCrossed && gap < -1) {
      _lineCrossed = true;
      if (_stopShort) {
        penalize('Dừng chưa đến vạch', 5);
      } else if (slope) {
        _fail('Không dừng ở vạch trên dốc');
      } else {
        penalize('Không dừng ở vạch', 5);
      }
    }
  }

  void _stepJunction(Lesson lesson, Offset lastFront, Offset front, double dt) {
    final gap = lesson.stop!.gap(front);
    if (!_lineCrossed) {
      if (car.stopped && gap < 4 && lamp == LampColor.red) {
        _stoppedAtRed = true;
        _stopGap = gap;
      }
      if (gap < 0) {
        _lineCrossed = true;
        if (lamp == LampColor.red) penalize('Vượt đèn đỏ', 10);
        if (_stoppedAtRed && _stopGap > 0.5) {
          penalize('Dừng chưa đến vạch', 5);
        }
        if (car.signal != Signal.right) {
          penalize('Không bật xi nhan khi rẽ phải', 5);
        }
      }
    }
    if (_lineCrossed || (lamp == LampColor.green && gap < 6)) {
      _greenTime += dt;
    } else if (lamp == LampColor.red) {
      _greenTime = 0;
    }
    if (_greenTime > 20 && !_greenPenalty) {
      _greenPenalty = true;
      penalize('Quá 20 giây chưa qua ngã tư', 5);
    }
    if (_greenTime > 30) return _fail('Quá 30 giây chưa qua ngã tư');
    if (_crossed(lesson.end, lastFront, front)) _complete();
  }

  void _stepStrip() {
    if (_stripMissed) return;
    for (final wheel in [car.wheels[1], car.wheels[3]]) {
      if (wheel.dx >= Course.stripStart &&
          wheel.dx <= Course.stripEnd &&
          (wheel.dy - Course.stripY).abs() > Course.stripHalf) {
        _stripMissed = true;
        return _fail('Bánh xe không lọt vệt bánh xe');
      }
    }
  }

  void _checkLessonTime() {
    if (_lessonTime <= 120) return;
    _lessonTime -= 120;
    penalize('Quá 2 phút cho một bài', 5);
  }

  void _stepFigure(Lesson lesson, Offset lastRear, Offset rear) {
    _checkLessonTime();
    if (_crossed(lesson.end, lastRear, rear)) _complete();
  }

  void _stepParking(Lesson lesson, Offset lastRear, Offset rear) {
    final bay = lesson.kind == LessonKind.parkIn
        ? Course.parkIn
        : Course.parkSide;
    if (!parked && car.stopped && car.corners.every(bay.contains)) {
      parked = true;
      notice('Đã vào ô, có thể ra');
      onSpeak?.call('Hoàn thành ghép xe');
    }
    if (!parked && _crossed(lesson.end, lastRear, rear)) {
      return _fail('Chưa ghép được xe vào ô');
    }
    _stepFigure(lesson, lastRear, rear);
  }

  void _stepGears(Lesson lesson, Offset lastFront, Offset front) {
    _checkLessonTime();
    if (front.dy > Course.gearUp && front.dy <= Course.gearDown) {
      _reachedUp |= car.gear == 2 && car.kmh > speedLimit;
    } else if (front.dy > Course.gearDown) {
      _reachedDown |= car.gear == 1 && car.kmh < speedLimit;
    }
    if (!_crossed(lesson.end, lastFront, front)) return;
    if (!_reachedUp) penalize('Không lên số 2 và trên 24 km/h', 5);
    if (!_reachedDown) penalize('Không về số 1 và dưới 24 km/h', 5);
    _complete();
  }

  void _complete() {
    final done = lesson!;
    if (ended) return;
    if (practice != null) {
      final lost = 100 - score;
      finish(
        lost == 0 ? 'Làm đúng, không bị trừ điểm' : 'Bị trừ $lost điểm',
        passed: lost == 0,
      );
      return;
    }
    _resetLesson();
    _index++;
    if (done.kind == LessonKind.finish) {
      final ok = score >= 80;
      finish(ok ? 'Đủ điểm đạt' : 'Dưới 80 điểm', passed: ok);
      onSpeak?.call(ok ? 'Chúc mừng, bạn đã đạt' : 'Không đạt');
    }
  }

  @override
  void paintScene(Scene scene, {bool cab = false}) =>
      CourseView.paint(scene, this, cab: cab);

  @override
  void paintWorld(Scene scene) => CourseView.paintWorld(scene, this);

  @override
  String get worldName => 'course';

  @override
  void paintMap(Canvas canvas, Size size) =>
      CourseView.paintMap(canvas, size, this);
}
