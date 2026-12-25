import 'dart:math';
import 'dart:ui';

import 'car.dart';
import 'course.dart';
import 'course_session.dart';
import 'geometry.dart';
import 'models.dart';
import 'scene.dart';
import 'session.dart';

const _asphalt = 0xFF4B5056;
const _grass = 0xFF7E9A62;
const _white = 0xFFF2F2EE;
const _yellow = 0xFFF2C230;

/// Hình ảnh và bản đồ của sân sa hình.
abstract final class CourseView {
  static final playerModel = CarModel(body: 0xFFF1F2F0, roof: 0xFF1F55B5);

  static final _outline = Course.region.outline();

  /// Viền bê tông đỏ trắng, chia đoạn khoảng 1 m.
  static final List<(Offset, List<Face>)> _curbs = [
    for (final (a, b) in _outline) ..._splitCurb(a, b),
  ];

  static Iterable<(Offset, List<Face>)> _splitCurb(Offset a, Offset b) sync* {
    final length = (b - a).distance;
    if (length < 0.05) return;
    final count = max(1, length.round());
    final out = leftOf((b - a) / length) * -1;
    for (var i = 0; i < count; i++) {
      final p = Offset.lerp(a, b, i / count)! + out * 0.12;
      final q = Offset.lerp(a, b, (i + 1) / count)! + out * 0.12;
      final p2 = p + out * 0.22, q2 = q + out * 0.22;
      final color = i.isEven ? 0xFFD63A2C : 0xFFF4F4F2;
      final zp = Course.height(p), zq = Course.height(q);
      V3 low(Offset o, double z) => V3.ground(o, z);
      V3 high(Offset o, double z) => V3.ground(o, z + 0.16);
      yield (
        (p + q2) / 2,
        [
          Face([high(p, zp), high(p2, zp), high(q2, zq), high(q, zq)], color),
          Face([
            low(q, zq),
            low(p, zp),
            high(p, zp),
            high(q, zq),
          ], shade(color, 0.8)),
          Face([
            low(p2, zp),
            low(q2, zq),
            high(q2, zq),
            high(p2, zp),
          ], shade(color, 0.7)),
          Face([
            low(p, zp),
            low(p2, zp),
            high(p2, zp),
            high(p, zp),
          ], shade(color, 0.75)),
          Face([
            low(q2, zq),
            low(q, zq),
            high(q, zq),
            high(q2, zq),
          ], shade(color, 0.75)),
        ],
      );
    }
  }

  /// Các mảnh mặt đường lồi, đủ nhỏ để mờ dần theo khoảng cách.
  static final List<List<Offset>> _tiles = () {
    final tiles = <List<Offset>>[];
    for (final part in Course.region.parts) {
      final points = part.points;
      if (points.length > 4) {
        final n = points.length;
        for (var i = 0; i < n ~/ 2 - 1; i++) {
          tiles.add([
            points[i],
            points[i + 1],
            points[n - 2 - i],
            points[n - 1 - i],
          ]);
        }
        continue;
      }
      _tile(part.bounds, tiles);
    }
    for (final part in Course.wrongWay.parts) {
      _tile(part.bounds, tiles);
    }
    return tiles;
  }();

  static void _tile(Rect r, List<List<Offset>> out) {
    final nx = (r.width / 8).ceil(), ny = (r.height / 8).ceil();
    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < ny; j++) {
        final x1 = r.left + r.width * i / nx,
            x2 = r.left + r.width * (i + 1) / nx;
        final y1 = r.top + r.height * j / ny;
        final y2 = r.top + r.height * (j + 1) / ny;
        out.add([
          Offset(x1, y1),
          Offset(x2, y1),
          Offset(x2, y2),
          Offset(x1, y2),
        ]);
      }
    }
  }

  static final List<(Offset, double)> _trees = () {
    final random = Random(7);
    final spots = <(Offset, double)>[];
    for (var i = 0; i < 700 && spots.length < 150; i++) {
      final p = Offset(
        random.nextDouble() * 190 - 70,
        random.nextDouble() * 220 - 60,
      );
      if (Course.region.outside(p) > 5 && Course.wrongWay.outside(p) > 4) {
        spots.add((p, 4 + random.nextDouble() * 3));
      }
    }
    return spots;
  }();

  static void paint(Scene scene, CourseSession session, {bool cab = false}) {
    paintWorld(scene, session);
    for (final at in lights) {
      _light(scene, at, session.lamp);
    }
    final car = session.car;
    // Giữ xe của người chơi trước các viền ngay dưới gầm.
    if (!cab) {
      scene.object(
        max(0, scene.distanceTo(car.center) - 1.2),
        () => paintPlayer(
          scene,
          car,
          session.time,
          z: Course.height(car.position),
          alarm: session.hazardOn,
        ),
      );
    }
    scene.paintObjects();
  }

  static const lights = [
    Offset(55.2, Course.lightY),
    Offset(64.8, Course.lightY),
  ];

  static void paintWorld(Scene scene, CourseSession session) {
    scene.sky(_grass);
    for (final tile in _tiles) {
      final mid = (tile[0] + tile[2]) / 2;
      // Dốc vẽ riêng ở cuối vì cao hơn mặt sân.
      if (mid.dx.abs() < 4 && mid.dy > 44 && mid.dy < 82) continue;
      if (scene.visible(mid, 6)) scene.ground(tile, _asphalt);
    }
    _markings(scene);
    _slope(scene);
    _edgeLines(scene);

    for (final (at, faces) in _curbs) {
      if (scene.visible(at, 1, 80)) {
        scene.object(scene.distanceTo(at), () => scene.faces(faces));
      }
    }
    for (final (at, height) in _trees) {
      if (scene.visible(at, 3)) {
        scene.object(scene.distanceTo(at), () => paintTree(scene, at, height));
      }
    }
    for (final lesson in session.lessons) {
      final at = lesson.sign;
      if (at == null || !scene.visible(at, 2, 90)) continue;
      scene.object(
        scene.distanceTo(at),
        () => paintBoard(
          scene,
          V3.ground(at),
          'BÀI ${lesson.number}',
          _short[lesson.kind]!,
          unit(lesson.begin.direction),
        ),
      );
    }
    _plate(scene, const Offset(-19, Course.gearUp), 'TĂNG SỐ');
    _plate(scene, const Offset(-19, Course.gearDown), 'GIẢM SỐ');
    if (scene.recorder != null) scene.paintObjects();
  }

  static const _short = {
    LessonKind.start: 'Xuất phát',
    LessonKind.pedestrian: 'Người đi bộ',
    LessonKind.slope: 'Ngang dốc',
    LessonKind.tracks: 'Vệt bánh xe',
    LessonKind.junction: 'Ngã tư',
    LessonKind.winding: 'Quanh co',
    LessonKind.parkIn: 'Ghép dọc',
    LessonKind.parkSide: 'Ghép ngang',
    LessonKind.railway: 'Đường sắt',
    LessonKind.gears: 'Thay đổi số',
    LessonKind.finish: 'Kết thúc',
  };

  static void _light(Scene scene, Offset at, LampColor lamp) {
    if (!scene.visible(at, 2)) return;
    scene.object(
      scene.distanceTo(at),
      () => paintTrafficLight(scene, V3.ground(at), lamp.index),
    );
  }

  static void _plate(Scene scene, Offset at, String text) {
    if (scene.recorder case final r?) {
      return r.prop('plate', [at.dx, at.dy, south, text]);
    }
    if (!scene.visible(at, 2, 90)) return;
    scene.object(
      scene.distanceTo(at),
      () => scene.sprite(V3.ground(at), (c) {
        c
          ..drawRect(
            const Rect.fromLTRB(-0.04, -1.5, 0.04, 0),
            Paint()..color = const Color(0xFF8C9196),
          )
          ..drawRect(
            const Rect.fromLTRB(-0.8, -2, 0.8, -1.45),
            Paint()..color = const Color(0xFFFFFFFF),
          );
        label(c, text, const Offset(0, -1.72), 0.3, const Color(0xFF15181B));
      }),
    );
  }

  static void _gate(Scene scene, Gate gate, double width, int color) {
    if (!scene.visible(gate.center, 4, 90)) return;
    final (a, b) = gate.ends;
    // Vạch nằm phía trong, mép gần xe trùng với vị trí chấm điểm.
    final shift = unit(gate.direction) * (width / 2);
    scene.stripe(
      a + shift,
      b + shift,
      width,
      color,
      Course.height(gate.center),
    );
  }

  static void _zebra(Scene scene, Rect r, {required bool alongX}) {
    if (!scene.visible(r.center, 6, 90)) return;
    final span = alongX ? r.width : r.height;
    for (var d = 0.4; d + 0.4 < span; d += 0.9) {
      final rect = alongX
          ? Rect.fromLTRB(r.left + d, r.top, r.left + d + 0.45, r.bottom)
          : Rect.fromLTRB(r.left, r.top + d, r.right, r.top + d + 0.45);
      scene.ground([
        rect.topLeft,
        rect.topRight,
        rect.bottomRight,
        rect.bottomLeft,
      ], _white);
    }
  }

  static void _dashes(Scene scene, Offset a, Offset b) {
    final length = (b - a).distance;
    final d = (b - a) / length;
    for (var s = 0.0; s + 1.5 < length; s += 4) {
      final p = a + d * s;
      if (scene.visible(p, 2, 90)) scene.stripe(p, p + d * 1.5, 0.12, _white);
    }
  }

  static void _markings(Scene scene) {
    const lessons = Course.lessons;
    // Vạch xuất phát và vạch kết thúc kẻ ô.
    for (final gate in [lessons[0].begin, lessons[10].end]) {
      if (!scene.visible(gate.center, 4, 90)) continue;
      for (var i = 0; i < 14; i++) {
        for (var j = 0; j < 2; j++) {
          final x = gate.center.dx - 3.5 + i * 0.5,
              y = gate.center.dy + j * 0.5;
          scene.ground([
            Offset(x, y),
            Offset(x + 0.5, y),
            Offset(x + 0.5, y + 0.5),
            Offset(x, y + 0.5),
          ], (i + j).isEven ? _white : 0xFF22262A);
        }
      }
    }
    _gate(scene, const Gate(Offset(0, 5), north, 3.5), 0.12, _yellow);

    _gate(scene, lessons[1].stop!, 0.35, _white);
    _zebra(scene, const Rect.fromLTRB(-3.5, 31.2, 3.5, 34.2), alongX: true);

    // Vệt bánh xe.
    for (final side in const [-1, 1]) {
      const y = Course.stripY;
      final edge = y + side * (Course.stripHalf + 0.05);
      scene.stripe(
        Offset(Course.stripStart, edge),
        Offset(Course.stripEnd, edge),
        0.1,
        _yellow,
      );
    }

    // Ngã tư.
    const c = Course.junction;
    _gate(scene, lessons[4].stop!, 0.35, _white);
    _zebra(scene, Rect.fromLTRB(52, c.dy - 4, 54.6, c.dy + 4), alongX: false);
    _zebra(scene, Rect.fromLTRB(56, c.dy - 8, 64, c.dy - 5.4), alongX: true);
    _zebra(scene, Rect.fromLTRB(56, c.dy + 5.4, 64, c.dy + 8), alongX: true);
    _zebra(scene, Rect.fromLTRB(65.4, c.dy - 4, 68, c.dy + 4), alongX: false);
    _dashes(scene, Offset(33, c.dy), Offset(51, c.dy));
    _dashes(scene, Offset(60, c.dy - 9), const Offset(60, 72));
    _dashes(scene, Offset(60, c.dy + 9), Offset(60, c.dy + 20));
    _dashes(scene, Offset(69, c.dy), Offset(80, c.dy));

    // Ô đỗ xe.
    for (final bay in [Course.parkIn, Course.parkSide]) {
      final r = bay.bounds;
      if (!scene.visible(r.center, 5, 90)) continue;
      scene
        ..ground(bay.points, 0xFF3F5E86)
        ..stripe(
          Offset(r.right, r.top),
          Offset(r.right, r.bottom),
          0.12,
          _yellow,
        );
    }

    // Đường sắt và vạch dừng.
    _gate(scene, lessons[8].stop!, 0.35, _white);
    for (final x in const [23.4, 21.9]) {
      scene.stripe(Offset(x, -27), Offset(x, -14), 0.12, 0xFFB9BDC1, 0.02);
    }
    if (scene.visible(const Offset(22.6, -20.5), 8, 90)) {
      for (var y = -27.0; y < -14; y += 0.8) {
        scene.stripe(Offset(21.4, y), Offset(23.9, y), 0.24, 0xFF6B5644, 0.01);
      }
    }

    for (final y in const [Course.gearUp, Course.gearDown]) {
      _gate(scene, Gate(Offset(-23.5, y), north, 3.5), 0.15, _yellow);
    }
  }

  static void _slope(Scene scene) {
    if (!scene.visible(const Offset(0, 63), 22)) return;
    const points = [
      Course.slopeFoot - 1,
      Course.slopeFoot,
      50.0,
      Course.slopeStop,
      Course.slopeStop + 0.35,
      Course.slopeTop,
      Course.slopeEnd,
      73.0,
      Course.slopeBottom,
      82.0,
    ];
    double z(double y) => Course.height(Offset(0, y));
    // Vẽ từ xa đến gần theo phía máy quay đang đứng.
    final order = [for (var i = 0; i < points.length - 1; i++) i]
      ..sort((i, j) {
        double d(int k) =>
            ((points[k] + points[k + 1]) / 2 - scene.camera.y).abs();
        return d(j).compareTo(d(i));
      });
    for (final i in order) {
      final y1 = points[i], y2 = points[i + 1];
      final color = i == 3
          ? _white
          : i.isEven
          ? _asphalt
          : 0xFF555A60;
      for (final s in const [-1.0, 1.0]) {
        final side = [
          V3(s * 3.9, y1, 0),
          V3(s * 3.9, y2, 0),
          V3(s * 3.9, y2, z(y2)),
          V3(s * 3.9, y1, z(y1)),
        ];
        scene.face(s > 0 ? side : side.reversed.toList(), 0xFF8E9188);
      }
      scene.face([
        V3(-3.9, y1, z(y1)),
        V3(3.9, y1, z(y1)),
        V3(3.9, y2, z(y2)),
        V3(-3.9, y2, z(y2)),
      ], color);
    }
  }

  static void _edgeLines(Scene scene) {
    for (final (a, b) in _outline) {
      final mid = (a + b) / 2;
      final length = (b - a).distance;
      if (length < 0.05 || !scene.visible(mid, length / 2 + 1, 90)) continue;
      final d = (b - a) / length;
      final count = max(1, (length / 8).ceil());
      for (var i = 0; i < count; i++) {
        final p = a + d * (length * i / count);
        final q = a + d * (length * (i + 1) / count);
        final n = leftOf(d) * -0.05;
        final zp = Course.height(p), zq = Course.height(q);
        scene.face(
          [
            V3.ground(p, zp),
            V3.ground(q, zq),
            V3.ground(q + n * 2, zq),
            V3.ground(p + n * 2, zp),
          ],
          _white,
          cull: false,
        );
      }
    }
  }

  static final Path _mapPath = () {
    var path = Path();
    for (final part in [...Course.region.parts, ...Course.wrongWay.parts]) {
      path = Path.combine(
        PathOperation.union,
        path,
        Path()..addPolygon([
          for (final p in part.points) Offset(p.dx, -p.dy),
        ], true),
      );
    }
    return path;
  }();

  static void paintMap(Canvas canvas, Size size, CourseSession session) {
    const scale = 2.6;
    paintMapFrame(canvas, size, session.car, scale, () {
      canvas
        ..drawPath(_mapPath, Paint()..color = const Color(0xFF4C8FA8))
        ..drawRect(
          Rect.fromLTRB(-3.5, -Course.slopeBottom, 3.5, -Course.slopeFoot),
          Paint()..color = const Color(0xFF3B7389),
        );
      for (final lesson in session.lessons) {
        final at = lesson.begin.center;
        final current = lesson == session.lesson;
        final p = Offset(at.dx, -at.dy);
        canvas.drawCircle(
          p,
          current ? 4.2 : 3.4,
          Paint()..color = Color(current ? 0xFFE8483B : 0xFF16324A),
        );
        label(
          canvas,
          '${lesson.number}',
          p,
          current ? 4.6 : 3.8,
          const Color(0xFFFFFFFF),
        );
      }
    });
  }
}

/// Xe của người chơi, dùng chung cho hai chế độ.
void paintPlayer(
  Scene scene,
  Car car,
  double time, {
  double z = 0,
  bool alarm = false,
}) {
  final blink = time % 0.8 < 0.45;
  final close = scene.distanceTo(car.center) < 1.6 && scene.camera.z < 2.2;
  CourseView.playerModel.paint(
    scene,
    car.position,
    car.heading,
    z: z,
    grade: car.grade,
    steerAngle: car.steer * Car.maxSteerAngle,
    braking: car.brake > 0.05,
    reversing: car.gear < 0,
    leftOn: blink && (car.hazard || car.signal == Signal.left),
    rightOn: blink && (car.hazard || car.signal == Signal.right),
    hoodOnly: close,
  );
}

/// Bản đồ nền tối bám theo xe, hướng bắc ở trên.
void paintMapFrame(
  Canvas canvas,
  Size size,
  Car car,
  double scale,
  void Function() content,
) {
  final center = car.center;
  // Khung cao có vô lăng và bàn đạp phủ nửa dưới, nên đặt xe lệch lên trên.
  final middle = Offset(
    size.width / 2,
    size.height * (size.height > 200 ? 0.3 : 0.5),
  );
  canvas
    ..save()
    ..clipRect(Offset.zero & size)
    ..drawRect(Offset.zero & size, Paint()..color = const Color(0xFF2B3148))
    ..translate(middle.dx, middle.dy)
    ..scale(scale)
    ..translate(-center.dx, center.dy);
  content();
  canvas
    ..restore()
    ..save()
    ..translate(middle.dx, middle.dy)
    ..rotate(pi / 2 - car.heading)
    ..drawCircle(Offset.zero, 17, Paint()..color = const Color(0xFFFFFFFF))
    ..drawCircle(Offset.zero, 14.5, Paint()..color = const Color(0xFF3D7BE8))
    ..drawPath(
      Path()
        ..moveTo(0, -9)
        ..lineTo(6.5, 7)
        ..lineTo(0, 3.5)
        ..lineTo(-6.5, 7)
        ..close(),
      Paint()..color = const Color(0xFFFFFFFF),
    )
    ..restore();
}
