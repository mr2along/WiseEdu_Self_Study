import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../car.dart';

/// Trạng thái tay chân của người lái, chuyển thành ga, phanh và góc lái.
class DriverInput {
  bool gas = false;
  bool brake = false;
  int keySteer = 0;
  bool wheelHeld = false;

  /// Vô lăng quay tối đa 270 độ mỗi bên.
  static const maxTurn = 1.5 * pi;

  void apply(Car car, double dt) {
    car
      ..throttle = _ramp(car.throttle, gas && !brake, 1.6, 5, dt)
      ..brake = _ramp(car.brake, brake, 2.6, 7, dt);
    if (keySteer != 0) {
      car.steer = (car.steer + keySteer * 1.4 * dt).clamp(-1.0, 1.0);
    } else if (!wheelHeld) {
      // Vô lăng tự trả về giữa khi xe lăn bánh, đứng yên thì giữ nguyên.
      final back = min(2.2, car.speed.abs() * 0.45) * dt;
      car.steer = car.steer.abs() <= back
          ? 0
          : car.steer - car.steer.sign * back;
    }
  }

  static double _ramp(
    double value,
    bool on,
    double up,
    double down,
    double dt,
  ) => (value + (on ? up : -down) * dt).clamp(0.0, 1.0);

  /// Trả về true nếu phím được dùng để lái.
  bool onKey(KeyEvent event) {
    final down = event is! KeyUpEvent;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      gas = down;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      brake = down;
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      keySteer = down ? -1 : max(0, keySteer);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      keySteer = down ? 1 : min(0, keySteer);
    } else {
      return false;
    }
    return true;
  }

  void release() {
    gas = brake = wheelHeld = false;
    keySteer = 0;
  }
}

class SteeringWheel extends StatefulWidget {
  const SteeringWheel({
    super.key,
    required this.car,
    required this.input,
    required this.size,
    required this.repaint,
    this.painted = true,
  });

  final Car car;
  final DriverInput input;
  final double size;
  final Listenable repaint;

  /// Tắt khi khoang lái đã vẽ vô lăng, chỉ còn vùng chạm nằm đè lên.
  final bool painted;

  @override
  State<SteeringWheel> createState() => _SteeringWheelState();
}

class _SteeringWheelState extends State<SteeringWheel> {
  double? _last;

  double _angle(Offset p) =>
      (p - Offset(widget.size / 2, widget.size / 2)).direction;

  void _move(Offset p) {
    final now = _angle(p);
    final last = _last;
    _last = now;
    if (last == null) return;
    final delta = atan2(sin(now - last), cos(now - last));
    final car = widget.car;
    car.steer = (car.steer + delta / DriverInput.maxTurn).clamp(-1.0, 1.0);
  }

  void _release() {
    _last = null;
    widget.input.wheelHeld = false;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Vô lăng',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        widget.input.wheelHeld = true;
        _last = _angle(e.localPosition);
      },
      onPointerMove: (e) => _move(e.localPosition),
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: widget.painted
            ? _WheelPainter(widget.car, widget.repaint)
            : null,
      ),
    ),
  );
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.car, Listenable repaint) : super(repaint: repaint);

  final Car car;

  @override
  bool hitTest(Offset position) => true;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    canvas
      ..translate(r, r)
      ..rotate(car.steer * DriverInput.maxTurn);
    final rim = r * 0.17;
    canvas
      ..drawCircle(Offset.zero, r, Paint()..color = const Color(0x66101418))
      ..drawCircle(
        Offset.zero,
        r - rim / 2 - 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rim
          ..color = const Color(0xFF1B1E22),
      );
    final spoke = Paint()
      ..strokeWidth = r * 0.2
      ..color = const Color(0xFF2B3036);
    for (final a in const [0.0, pi, pi / 2]) {
      canvas.drawLine(Offset.zero, Offset(cos(a), sin(a)) * (r - rim), spoke);
    }
    canvas
      ..drawCircle(
        Offset.zero,
        r * 0.3,
        Paint()..color = const Color(0xFF373D44),
      )
      // Vạch vàng ở đỉnh để thấy vô lăng đã quay bao nhiêu.
      ..drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r - rim / 2 - 2),
        -pi / 2 - 0.12,
        0.24,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rim
          ..color = const Color(0xFFF2C230),
      );
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.car != car;
}

/// Bàn đạp: giữ để đạp, càng lâu càng sâu.
class Pedal extends StatefulWidget {
  const Pedal({
    super.key,
    required this.label,
    required this.color,
    required this.width,
    required this.height,
    required this.onChanged,
  });

  final String label;
  final Color color;
  final double width;
  final double height;
  final ValueChanged<bool> onChanged;

  @override
  State<Pedal> createState() => _PedalState();
}

class _PedalState extends State<Pedal> {
  bool _down = false;

  void _set(bool value) {
    if (_down == value) return;
    setState(() => _down = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    child: Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: Container(
        width: widget.width,
        height: widget.height,
        alignment: Alignment.bottomCenter,
        padding: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: _down ? widget.color : const Color(0xE61B1E22),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: widget.color, width: 2),
        ),
        child: ExcludeSemantics(
          child: Text(
            widget.label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Nút vuông nhỏ trên bảng điều khiển.
class PanelButton extends StatelessWidget {
  const PanelButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.activeColor = const Color(0xFF2FA35C),
    this.size = const Size.square(48),
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final Color activeColor;
  final Size size;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    isSelected: active,
    onPressed: onPressed,
    icon: Icon(icon),
    style: IconButton.styleFrom(
      fixedSize: size,
      minimumSize: size,
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white38,
      backgroundColor: active ? activeColor : const Color(0xE61B1E22),
      disabledBackgroundColor: const Color(0x991B1E22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
