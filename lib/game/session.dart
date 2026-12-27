import 'dart:ui';

import 'car.dart';
import 'scene.dart';

/// Một lần trừ điểm hoặc thông báo trong lúc lái.
class DriveEvent {
  const DriveEvent(this.text, this.points, this.time);

  final String text;

  /// Số điểm bị trừ, 0 nếu chỉ là thông báo.
  final int points;
  final double time;
}

enum LampColor { red, yellow, green }

/// Nội dung hiển thị trên bảng thông tin.
class DriveStatus {
  const DriveStatus({
    this.number,
    required this.title,
    required this.hint,
    this.chip,
    this.lamp,
    this.alert = false,
  });

  final int? number;
  final String title;
  final String hint;

  /// Dòng phụ ngắn: khoảng cách tới vạch, thời gian còn lại.
  final String? chip;
  final LampColor? lamp;
  final bool alert;
}

/// Phần chung của chế độ sa hình và lái tự do.
abstract class DriveSession {
  DriveSession(this.car);

  final Car car;
  double time = 0;
  int score = 100;
  final List<DriveEvent> events = [];

  /// Nhận câu cần đọc thành tiếng.
  void Function(String text)? onSpeak;

  /// Lý do kết thúc, null khi còn đang lái.
  String? endReason;
  bool passed = false;

  bool get ended => endReason != null;
  String get name;
  DriveStatus get status;

  void step(double dt);

  /// [cab] là nhìn từ ghế lái hoặc qua gương, khi đó không vẽ xe của mình.
  void paintScene(Scene scene, {bool cab = false});

  /// Phần đứng yên của cảnh, dùng cho đồ họa chân thật.
  void paintWorld(Scene scene);
  String get worldName;

  /// Bán kính quanh xe đủ để thấy hết [paintWorld].
  double get worldRadius => 2000;

  /// Vẽ bản đồ quanh xe.
  void paintMap(Canvas canvas, Size size);

  void notice(String text) => events.add(DriveEvent(text, 0, time));

  void penalize(String text, int points) {
    if (ended) return;
    score = (score - points).clamp(0, 100);
    events.add(DriveEvent(text, points, time));
  }

  void finish(String reason, {required bool passed}) {
    if (ended) return;
    endReason = reason;
    this.passed = passed;
  }
}
