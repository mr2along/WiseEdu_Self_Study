import 'dart:math';
import 'dart:ui';

import 'car.dart';
import 'geometry.dart';
import 'haul_session.dart';
import 'haul_view.dart';
import 'models.dart' show label;
import 'scene.dart';
import 'truck.dart';

/// Khoang lái nhìn từ ghế tài: khung kính, táp lô, vô lăng, gương chiếu hậu.
abstract final class CabinView {
  static const _dark = Color(0xFF1D2126);
  static const _panel = Color(0xFF2B3036);
  static const _trim = Color(0xFF3B424A);

  /// Mắt người lái trong khoang.
  static Camera eye(Truck truck, Size size) {
    final at = truck.local(4.3, 0.5);
    return Camera(
      x: at.dx,
      y: at.dy,
      z: 2.6,
      yaw: truck.heading,
      pitch: 0.17,
      zoom: size.width > size.height ? 0.85 : 0.92,
    );
  }

  static void paint(Canvas canvas, Size size, HaulSession session) {
    final truck = session.truck;
    final w = size.width, h = size.height;
    final wide = w > h;
    final top = h * (wide ? 0.74 : 0.76);

    // Khung kính lái.
    final frame = Paint()..color = _dark;
    final pillar = wide ? w * 0.03 : w * 0.045;
    canvas
      ..drawRect(Rect.fromLTWH(0, 0, w, h * 0.025), frame)
      ..drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(pillar * 0.6, 0)
          ..lineTo(pillar * 1.5, top)
          ..lineTo(0, top)
          ..close(),
        frame,
      )
      ..drawPath(
        Path()
          ..moveTo(w, 0)
          ..lineTo(w - pillar * 0.6, 0)
          ..lineTo(w - pillar * 1.5, top)
          ..lineTo(w, top)
          ..close(),
        frame,
      );

    // Máy ngang có vô lăng và bàn đạp ở hai góc, nên gương dịch vào trong.
    final mirror = wide
        ? Size(w * 0.11, h * 0.36)
        : Size(w * 0.19, min(h * 0.3, w * 0.36));
    final edge = wide ? w * 0.26 : w * 0.02;
    final y = top - mirror.height - h * 0.03;
    _mirror(canvas, Offset(edge, y) & mirror, session, 1);
    _mirror(canvas, Offset(w - edge - mirror.width, y) & mirror, session, -1);

    // Táp lô cong nhẹ.
    canvas.drawPath(
      Path()
        ..moveTo(0, top + h * 0.02)
        ..quadraticBezierTo(w / 2, top - h * 0.03, w, top + h * 0.02)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()
        ..shader = Gradient.linear(Offset(0, top), Offset(0, h), const [
          _trim,
          _dark,
        ]),
    );
    final r = min(h - top, w * 0.2) * 0.36;
    final center = Offset(w / 2, top + (h - top) * 0.47);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: r * 6.6, height: r * 2.4),
        Radius.circular(r * 0.5),
      ),
      Paint()..color = _panel,
    );
    _dial(
      canvas,
      center - Offset(r * 1.75, 0),
      r,
      truck.kmh / 120,
      '${truck.kmh.round()}',
      'km/h',
      mark: session.limit / 120,
    );
    _dial(
      canvas,
      center + Offset(r * 1.75, 0),
      r,
      truck.rpm / 2400,
      truck.gearLabel,
      'vòng tua',
    );
    _lamps(canvas, center, r, session);
    // Máy ngang đã có vô lăng cảm ứng nằm ngay trên táp lô.
    if (!wide) _wheel(canvas, Offset(w / 2, h + r * 1.9), r * 3.4, truck.steer);
  }

  static void _dial(
    Canvas canvas,
    Offset at,
    double r,
    double value,
    String big,
    String small, {
    double? mark,
  }) {
    const from = pi * 0.75, sweep = pi * 1.5;
    final arc = Rect.fromCircle(center: at, radius: r * 0.86);
    Paint stroke(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    canvas
      ..drawCircle(at, r, Paint()..color = const Color(0xFF0E1114))
      ..drawArc(
        arc,
        from,
        sweep,
        false,
        stroke(r * 0.1, const Color(0xFF454D56)),
      )
      ..drawArc(
        arc,
        from,
        sweep * value.clamp(0.0, 1.0),
        false,
        stroke(r * 0.1, const Color(0xFF4FC3F7)),
      );
    if (mark != null) {
      // Vạch đỏ là tốc độ tối đa của đoạn đường.
      canvas.drawArc(
        arc,
        from + sweep * mark - 0.05,
        0.1,
        false,
        stroke(r * 0.26, const Color(0xFFFF5A4A)),
      );
    }
    label(
      canvas,
      big,
      at - Offset(0, r * 0.1),
      r * 0.7,
      const Color(0xFFFFFFFF),
    );
    label(
      canvas,
      small,
      at + Offset(0, r * 0.5),
      r * 0.27,
      const Color(0xFFB8C0C9),
    );
  }

  static void _lamps(Canvas canvas, Offset at, double r, HaulSession session) {
    final truck = session.truck;
    final blink = session.time % 0.8 < 0.45;
    void arrow(double side, Signal signal) {
      final on = blink && (truck.hazard || truck.signal == signal);
      final p = at + Offset(side * r * 0.36, -r * 0.62);
      canvas.drawPath(
        Path()
          ..moveTo(p.dx + side * r * 0.2, p.dy)
          ..lineTo(p.dx - side * r * 0.12, p.dy - r * 0.2)
          ..lineTo(p.dx - side * r * 0.12, p.dy + r * 0.2)
          ..close(),
        Paint()..color = Color(on ? 0xFF3FE07B : 0xFF454D56),
      );
    }

    arrow(-1, Signal.left);
    arrow(1, Signal.right);
    if (truck.cruise case final cruise?) {
      label(
        canvas,
        'GIỮ ${(cruise * 3.6).round()}',
        at + Offset(0, r * 0.1),
        r * 0.32,
        const Color(0xFF3FE07B),
      );
    }
  }

  static void _wheel(Canvas canvas, Offset at, double r, double steer) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(steer * 1.5 * pi);
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.1
      ..color = const Color(0xFF14171A);
    final spoke = Paint()
      ..strokeWidth = r * 0.13
      ..color = const Color(0xFF23282D);
    for (final a in const [0.0, pi, pi / 2]) {
      canvas.drawLine(Offset.zero, unit(a) * r, spoke);
    }
    canvas
      ..drawCircle(Offset.zero, r, rim)
      ..drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r),
        -pi / 2 - 0.06,
        0.12,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.1
          ..color = const Color(0xFFF2C230),
      )
      ..restore();
  }

  /// Gương bên [side], 1 là trái. Dựng lại cảnh phía sau rồi lật ngang.
  static void _mirror(
    Canvas canvas,
    Rect rect,
    HaulSession session,
    double side,
  ) {
    final truck = session.truck;
    final shape = RRect.fromRectAndRadius(rect, const Radius.circular(8));
    canvas.drawRRect(shape.inflate(5), Paint()..color = _dark);
    final at = truck.local(4.8, side * 1.75);
    final camera = Camera(
      x: at.dx,
      y: at.dy,
      z: 2.4,
      yaw: truck.heading + pi - side * 0.13,
      pitch: 0.1,
      zoom: 1.15,
    );
    canvas
      ..save()
      ..clipRRect(shape)
      ..translate(rect.right, rect.top)
      ..scale(-1, 1);
    HaulView.paint(
      Scene(canvas, rect.size, camera, fogStart: 50, fogEnd: 130),
      session,
      cab: true,
    );
    canvas.restore();
  }
}
