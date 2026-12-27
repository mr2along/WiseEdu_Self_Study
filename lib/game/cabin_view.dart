import 'dart:math';
import 'dart:ui';

import 'car.dart';
import 'course.dart';
import 'course_session.dart';
import 'geometry.dart';
import 'haul_session.dart';
import 'mirrors.dart';
import 'models.dart' show label;
import 'scene.dart';
import 'session.dart';
import 'truck.dart';

/// Chỗ đặt các bộ phận của khoang lái trên màn hình.
class CabinLayout {
  const CabinLayout({
    required this.wheel,
    required this.radius,
    required this.screen,
  });

  /// Đúng tỉ lệ với khoang lái dựng bằng đồ họa chân thật trên máy dọc.
  factory CabinLayout.of(Size size) {
    final focal = _focal(size), horizon = size.height * 0.4;
    final x = size.width / 2;
    Offset at(double right, double down) =>
        Offset(x + right * focal, horizon + down * focal);
    return CabinLayout(
      wheel: at(-0.135, 0.84),
      radius: focal * 0.25,
      screen: Rect.fromPoints(at(0.116, 0.355), at(0.358, 0.54)),
    );
  }

  static double _focal(Size size) => size.width > size.height
      ? size.longestSide * 0.62 * 0.85
      : min(size.width * 1.046, size.height * 0.5);

  final Offset wheel;
  final double radius;

  /// Màn hình giữa táp lô, nơi hiện bản đồ.
  final Rect screen;
}

/// Khoang lái của đồ họa nhẹ: khung kính, táp lô, vô lăng, ba gương.
///
/// Mỗi khung hình chỉ dựng lại một gương, các gương khác dùng hình vừa vẽ.
class CabinView {
  static const _dark = Color(0xFF17191C);
  static const _panel = Color(0xFF2B2E32);
  static const _cream = Color(0xFFB9AA90);
  static const _silver = Color(0xFFB4BAC0);
  static const _lining = Color(0xFFCFC8BA);
  static const _body = Color(0xFF2F5F9E);

  final _reflections = <Mirror, (Size, Picture)>{};
  int _turn = 0;

  void dispose() {
    for (final (_, picture) in _reflections.values) {
      picture.dispose();
    }
    _reflections.clear();
  }

  static double _ground(DriveSession session) =>
      session is CourseSession ? Course.height(session.car.center) : 0;

  /// Mắt người lái trong khoang.
  static Camera eye(DriveSession session, Size size) {
    final car = session.car, truck = car is Truck;
    final at = truck ? car.local(4.3, 0.5) : car.local(0.9, 0.36);
    final focal = CabinLayout._focal(size), wide = size.width > size.height;
    return Camera(
      x: at.dx,
      y: at.dy,
      z: _ground(session) + (truck ? 2.6 : 1.3),
      yaw: car.heading,
      pitch: atan(size.height * (wide ? 0.13 : 0.1) / focal) - car.grade * 0.9,
      zoom: focal / (size.longestSide * 0.62),
    );
  }

  void paint(Canvas canvas, Size size, DriveSession session, Mirrors mirrors) {
    size.width > size.height
        ? _wide(canvas, size, session, mirrors)
        : _tall(canvas, size, session, mirrors);
    _turn++;
  }

  void _tall(Canvas canvas, Size size, DriveSession session, Mirrors mirrors) {
    final truck = session.car is Truck, layout = CabinLayout.of(size);
    final w = size.width, h = size.height, f = CabinLayout._focal(size);
    final horizon = h * 0.4;
    Offset at(double right, double down) =>
        Offset(w / 2 + right * f, horizon + down * f);
    final top = at(0, -0.61).dy, dash = at(0, 0.27).dy;

    if (!truck) {
      // Nắp ca pô ló lên trên táp lô.
      canvas.drawPath(
        Path()
          ..moveTo(at(-0.42, 0.3).dx, dash + 4)
          ..quadraticBezierTo(w / 2, at(0, 0.18).dy, at(0.42, 0).dx, dash + 4)
          ..close(),
        Paint()..color = _body,
      );
    }

    // Trần xe và tấm che nắng.
    canvas.drawRect(Rect.fromLTRB(0, 0, w, top), Paint()..color = _lining);
    for (final s in const [-1.0, 1.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromPoints(at(s * 0.05, -0.8), at(s * 0.44, -0.63)),
          const Radius.circular(8),
        ),
        Paint()..color = const Color(0xFFBDB5A5),
      );
    }
    canvas.drawRect(Rect.fromLTRB(0, top - 5, w, top + 3), _fill(_dark));
    for (final s in const [-1.0, 1.0]) {
      canvas.drawLine(
        at(s * 0.47, -0.63),
        at(s * 0.255, 0.3),
        Paint()
          ..strokeWidth = f * 0.034
          ..color = _lining,
      );
    }

    if (!truck) {
      final box = Rect.fromCenter(
        center: at(0, -0.385),
        width: f * 0.36,
        height: f * 0.1,
      );
      canvas.drawLine(
        box.topCenter,
        Offset(w / 2, top),
        Paint()
          ..strokeWidth = f * 0.03
          ..color = _dark,
      );
      _mirror(canvas, box, session, mirrors, Mirror.center);
    }
    for (final (mirror, s) in const [
      (Mirror.left, -1.0),
      (Mirror.right, 1.0),
    ]) {
      final box = truck
          ? Rect.fromCenter(
              center: at(s * 0.36, 0.05),
              width: f * 0.2,
              height: f * 0.34,
            )
          : Rect.fromCenter(
              center: at(s * 0.355, 0.12),
              width: f * 0.225,
              height: f * 0.16,
            );
      _mirror(canvas, box, session, mirrors, mirror);
    }

    // Táp lô ba tầng.
    void band(double from, double to, Color color, [Color? end]) {
      final a = at(0, from).dy, b = at(0, to).dy;
      canvas.drawPath(
        Path()
          ..moveTo(0, a + 8)
          ..quadraticBezierTo(w / 2, a - 8, w, a + 8)
          ..lineTo(w, b + 9)
          ..lineTo(0, b + 9)
          ..close(),
        Paint()
          ..shader = Gradient.linear(Offset(0, a), Offset(0, b), [
            color,
            end ?? color,
          ]),
      );
    }

    band(0.285, 0.49, const Color(0xFF3A3D41), const Color(0xFF232528));
    band(0.49, 0.515, truck ? const Color(0xFF7A5639) : _silver);
    band(0.515, 0.64, truck ? const Color(0xFF55585C) : _cream);
    band(0.64, 1.6, _dark, const Color(0xFF0E1012));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(at(0.11, 0).dx, at(0, 0.72).dy, w, h + 20),
        const Radius.circular(18),
      ),
      _fill(_panel),
    );
    for (final (x, half) in const [(-0.45, 0.05), (0.45, 0.05)]) {
      final box = Rect.fromCenter(
        center: at(x, 0.43),
        width: half * 2 * f,
        height: f * 0.09,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(6)),
        _fill(_silver),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box.deflate(4), const Radius.circular(4)),
        _fill(_dark),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        layout.screen.inflate(5),
        const Radius.circular(8),
      ),
      _fill(const Color(0xFF0A0C0E)),
    );

    final cluster = Rect.fromPoints(at(-0.36, 0.355), at(0.085, 0.545));
    canvas
      ..drawPath(
        Path()
          ..moveTo(cluster.left - 6, cluster.bottom)
          ..quadraticBezierTo(
            cluster.left + 4,
            cluster.top - 26,
            cluster.center.dx,
            cluster.top - 26,
          )
          ..quadraticBezierTo(
            cluster.right - 4,
            cluster.top - 26,
            cluster.right + 6,
            cluster.bottom,
          )
          ..close(),
        _fill(_panel),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(cluster, const Radius.circular(10)),
        _fill(const Color(0xFF07090B)),
      );
    _cluster(canvas, cluster.center, cluster.height * 0.44, session);
    _wheel(canvas, layout.wheel, layout.radius, session.car.steer);
  }

  void _wide(Canvas canvas, Size size, DriveSession session, Mirrors mirrors) {
    final w = size.width, h = size.height, top = h * 0.74;
    final truck = session.car is Truck;
    final frame = _fill(_dark), pillar = w * 0.03;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.025), frame);
    for (final (edge, s) in [(0.0, 1.0), (w, -1.0)]) {
      canvas.drawPath(
        Path()
          ..moveTo(edge, 0)
          ..lineTo(edge + s * pillar * 0.6, 0)
          ..lineTo(edge + s * pillar * 1.5, top)
          ..lineTo(edge, top)
          ..close(),
        frame,
      );
    }

    // Vô lăng và bàn đạp cảm ứng ở hai góc, nên gương dịch vào trong.
    final box = truck ? Size(w * 0.11, h * 0.36) : Size(w * 0.15, h * 0.2);
    final y = top - box.height - h * 0.03;
    _mirror(canvas, Offset(w * 0.24, y) & box, session, mirrors, Mirror.left);
    _mirror(
      canvas,
      Offset(w * 0.76 - box.width, y) & box,
      session,
      mirrors,
      Mirror.right,
    );
    if (!truck) {
      // Lệch phải để nhường chỗ cho bản đồ ở giữa.
      _mirror(
        canvas,
        Rect.fromLTWH(w / 2 + 90, h * 0.06, w * 0.2, h * 0.14),
        session,
        mirrors,
        Mirror.center,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(0, top + h * 0.02)
        ..quadraticBezierTo(w / 2, top - h * 0.03, w, top + h * 0.02)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()
        ..shader = Gradient.linear(Offset(0, top), Offset(0, h), const [
          Color(0xFF3B424A),
          _dark,
        ]),
    );
    final r = min(h - top, w * 0.2) * 0.4;
    _cluster(canvas, Offset(w / 2, top + (h - top) * 0.52), r, session);
  }

  static Paint _fill(Color color) => Paint()..color = color;

  static void _cluster(Canvas canvas, Offset at, double r, DriveSession s) {
    final car = s.car, truck = car is Truck;
    final max = truck ? 120 : 200;
    _dial(
      canvas,
      at - Offset(r * 1.15, 0),
      r,
      car.kmh / max,
      '${car.kmh.round()}',
      'km/h',
      mark: s is HaulSession ? s.limit / max : null,
    );
    _dial(
      canvas,
      at + Offset(r * 1.15, 0),
      r,
      car.rpm / (truck ? 2400 : 7000),
      car.gearLabel,
      'vòng tua',
    );
    final blink = s.time % 0.8 < 0.45;
    for (final (side, signal) in const [
      (-1.0, Signal.left),
      (1.0, Signal.right),
    ]) {
      final on = blink && (car.hazard || car.signal == signal);
      final p = at + Offset(side * r * 0.2, -r * 0.8);
      canvas.drawPath(
        Path()
          ..moveTo(p.dx + side * r * 0.2, p.dy)
          ..lineTo(p.dx - side * r * 0.12, p.dy - r * 0.2)
          ..lineTo(p.dx - side * r * 0.12, p.dy + r * 0.2)
          ..close(),
        _fill(Color(on ? 0xFF3FE07B : 0xFF343B42)),
      );
    }
    if (car case Truck(:final cruise?)) {
      label(
        canvas,
        'GIỮ ${(cruise * 3.6).round()}',
        at + Offset(0, r * 0.85),
        r * 0.28,
        const Color(0xFF3FE07B),
      );
    }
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
      ..drawCircle(at, r, _fill(const Color(0xFF0E1114)))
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

  static void _wheel(Canvas canvas, Offset at, double r, double steer) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(steer * 1.5 * pi);
    for (final a in const [0.0, pi, pi / 2]) {
      canvas
        ..drawLine(
          Offset.zero,
          unit(a) * r * 0.95,
          Paint()
            ..strokeWidth = r * 0.24
            ..color = const Color(0xFF26292D),
        )
        ..drawLine(
          unit(a) * r * 0.45,
          unit(a) * r * 0.85,
          Paint()
            ..strokeWidth = r * 0.04
            ..color = _silver,
        );
    }
    canvas
      ..drawCircle(Offset.zero, r * 0.33, _fill(const Color(0xFF1B1D20)))
      ..drawCircle(
        Offset.zero,
        r * 0.09,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.02
          ..color = _silver,
      )
      ..drawCircle(
        Offset.zero,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.15
          ..color = const Color(0xFF101214),
      )
      ..drawCircle(
        Offset.zero,
        r * 1.02,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.03
          ..color = const Color(0xFF3A3F45),
      )
      ..restore();
  }

  /// Dựng lại cảnh phía sau rồi lật ngang như gương thật.
  void _mirror(
    Canvas canvas,
    Rect rect,
    DriveSession session,
    Mirrors mirrors,
    Mirror mirror,
  ) {
    final truck = session.car is Truck, center = mirror == Mirror.center;
    final cached = _reflections[mirror];
    final due = _turn % Mirror.values.length == mirror.index;
    if (cached == null || cached.$1 != rect.size || due) {
      cached?.$2.dispose();
      _reflections[mirror] = (
        rect.size,
        _reflect(rect.size, session, mirrors.of(mirror), mirror),
      );
    }
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height * (truck ? 0.05 : 0.16)),
    );
    if (!truck && !center) {
      canvas.drawRRect(shape.inflate(rect.height * 0.1), _fill(_body));
    }
    canvas
      ..drawRRect(shape.inflate(rect.height * 0.045), _fill(_dark))
      ..save()
      ..clipRRect(shape)
      ..translate(rect.left, rect.top)
      ..drawPicture(_reflections[mirror]!.$2)
      ..restore();
  }

  static Picture _reflect(
    Size size,
    DriveSession session,
    (double, double) angle,
    Mirror mirror,
  ) {
    final car = session.car, truck = car is Truck;
    final (turn, tip) = angle;
    final side = switch (mirror) {
      Mirror.left => 1.0,
      Mirror.center => 0.0,
      Mirror.right => -1.0,
    };
    final at = truck
        ? car.local(4.8, side * 1.75)
        : car.local(side == 0 ? -0.6 : 1.6, side * 0.95);
    final recorder = PictureRecorder(), canvas = Canvas(recorder);
    canvas
      ..clipRect(Offset.zero & size)
      ..save()
      ..translate(size.width, 0)
      ..scale(-1, 1);
    session.paintScene(
      Scene(
        canvas,
        size,
        Camera(
          x: at.dx,
          y: at.dy,
          z: _ground(session) + (truck ? 2.4 : 1.15),
          yaw: car.heading + pi - side * (truck ? 0.13 : 0.17) + turn,
          pitch: (truck ? 0.1 : 0.06) - tip + car.grade * 0.9,
          zoom: truck ? 1.15 : (side == 0 ? 2.2 : 1.7),
        ),
        fogStart: 50,
        fogEnd: 130,
      ),
      cab: true,
    );
    canvas.restore();
    if (!truck && side != 0) {
      // Hông xe ở mép trong; xoay gương vào trong thì thấy nhiều hơn.
      final body = size.width * (0.13 + side * turn * 1.6).clamp(0.0, 1.0);
      final inner = side > 0 ? size.width : 0.0;
      canvas.drawPath(
        Path()
          ..moveTo(inner, size.height * 0.25)
          ..quadraticBezierTo(
            inner - side * body,
            size.height * 0.42,
            inner - side * body,
            size.height,
          )
          ..lineTo(inner, size.height)
          ..close(),
        _fill(_body),
      );
    }
    return recorder.endRecording();
  }
}
