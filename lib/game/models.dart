import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import 'geometry.dart';
import 'scene.dart';
import 'world_recorder.dart';

const _glass = 0xFF26323E;
const _tyre = 0xFF1E2023;
const _hub = 0xFFB4BAC0;

/// Một lát cắt ngang của thân xe tại [x].
typedef _Station = (double x, double bottom, double top, double half);

/// Dựng khối từ các lát cắt, mỗi lát có 6 đỉnh. Trục x là hướng đầu xe, y là
/// bên trái.
List<Face> _loft(List<_Station> stations, int color) {
  List<V3> ring(_Station s) {
    final (x, b, t, h) = s;
    final mid = b + (t - b) * 0.55;
    return [
      V3(x, -h * 0.94, b),
      V3(x, -h, mid),
      V3(x, -h * 0.88, t),
      V3(x, h * 0.88, t),
      V3(x, h, mid),
      V3(x, h * 0.94, b),
    ];
  }

  const light = [0.62, 0.86, 1.0, 0.86, 0.62];
  final faces = <Face>[
    Face(ring(stations.first).reversed.toList(), shade(color, 0.72)),
    Face(ring(stations.last), shade(color, 0.8)),
  ];
  for (var i = 0; i < stations.length - 1; i++) {
    final a = ring(stations[i]), b = ring(stations[i + 1]);
    for (var k = 0; k < 5; k++) {
      faces.add(Face([a[k], b[k], b[k + 1], a[k + 1]], shade(color, light[k])));
    }
  }
  return faces;
}

/// Hộp chữ nhật từ góc nhỏ đến góc lớn, không có đáy.
List<Face> box(
  double x1,
  double y1,
  double z1,
  double x2,
  double y2,
  double z2,
  int color, {
  int? top,
}) => [
  Face([
    V3(x1, y1, z2),
    V3(x2, y1, z2),
    V3(x2, y2, z2),
    V3(x1, y2, z2),
  ], top ?? color),
  Face([
    V3(x1, y1, z1),
    V3(x2, y1, z1),
    V3(x2, y1, z2),
    V3(x1, y1, z2),
  ], shade(color, 0.86)),
  Face([
    V3(x2, y2, z1),
    V3(x1, y2, z1),
    V3(x1, y2, z2),
    V3(x2, y2, z2),
  ], shade(color, 0.78)),
  Face([
    V3(x2, y1, z1),
    V3(x2, y2, z1),
    V3(x2, y2, z2),
    V3(x2, y1, z2),
  ], shade(color, 0.92)),
  Face([
    V3(x1, y2, z1),
    V3(x1, y1, z1),
    V3(x1, y1, z2),
    V3(x1, y2, z2),
  ], shade(color, 0.7)),
];

class CarModel {
  CarModel({required int body, required int roof})
    : _body = _loft(const [
        (-0.95, 0.40, 0.84, 0.70),
        (-0.84, 0.28, 0.97, 0.80),
        (0.0, 0.22, 1.00, 0.85),
        (2.0, 0.22, 0.98, 0.85),
        (3.0, 0.25, 0.86, 0.82),
        (3.36, 0.32, 0.72, 0.73),
        (3.45, 0.40, 0.60, 0.66),
      ], body),
      _cabin = _buildCabin(body, roof);

  static List<Face> _buildCabin(int body, int roof) {
    // Bốn góc chân và nóc của khoang lái.
    const rear = -0.62, front = 2.42, roofRear = 0.12, roofFront = 1.42;
    const z1 = 0.94, z2 = 1.48, w1 = 0.76, w2 = 0.60;
    V3 side(double x, double t, double s) =>
        V3(x, s * (w1 + (w2 - w1) * t), z1 + (z2 - z1) * t);
    double back(double t) => rear + (roofRear - rear) * t;
    double fore(double t) => front + (roofFront - front) * t;
    List<V3> pane(double s, double x1, double x2, double x3, double x4) {
      const lo = 0.12, hi = 0.86;
      // Đẩy kính ra ngoài một chút để không trùng mặt thân xe.
      final p = [
        side(x1, lo, s * 1.012),
        side(x2, lo, s * 1.012),
        side(x3, hi, s * 1.012),
        side(x4, hi, s * 1.012),
      ];
      return s < 0 ? p : p.reversed.toList();
    }

    return [
      Face([
        side(rear, 0, -1),
        side(front, 0, -1),
        side(roofFront, 1, -1),
        side(roofRear, 1, -1),
      ], shade(body, 0.9)),
      Face([
        side(front, 0, 1),
        side(rear, 0, 1),
        side(roofRear, 1, 1),
        side(roofFront, 1, 1),
      ], shade(body, 0.84)),
      Face([
        side(front, 0, -1),
        side(front, 0, 1),
        side(roofFront, 1, 1),
        side(roofFront, 1, -1),
      ], _glass),
      Face([
        side(rear, 0, 1),
        side(rear, 0, -1),
        side(roofRear, 1, -1),
        side(roofRear, 1, 1),
      ], shade(_glass, 1.25)),
      for (final s in [-1.0, 1.0]) ...[
        Face(pane(s, back(0.1) + 0.16, 0.82, 0.82, back(0.9) + 0.1), _glass),
        Face(pane(s, 0.92, fore(0.1) - 0.16, fore(0.9) - 0.1, 0.92), _glass),
      ],
      const Face([], 0),
      Face(const [
        V3(roofRear, -w2, z2),
        V3(roofFront, -w2, z2),
        V3(roofFront, w2, z2),
        V3(roofRear, w2, z2),
      ], roof),
    ].where((f) => f.points.isNotEmpty).toList();
  }

  final List<Face> _body;
  final List<Face> _cabin;

  static List<V3> _disc(double x, double y, double r, int n, double turn) {
    final side = y.sign;
    final c = cos(turn), s = sin(turn);
    return [
      for (var i = 0; i < n; i++)
        () {
          final a = 2 * pi * i / n * side;
          // Bánh quay quanh trục đứng tại tâm lốp.
          final dx = -r * cos(a);
          return V3(x + dx * c, y + dx * s, 0.31 + r * sin(a));
        }(),
    ];
  }

  void paint(
    Scene scene,
    Offset position,
    double heading, {
    double z = 0,
    double grade = 0,
    double steerAngle = 0,
    bool braking = false,
    bool reversing = false,
    bool leftOn = false,
    bool rightOn = false,
    bool hoodOnly = false,
  }) {
    final c = cos(heading), s = sin(heading);
    V3 world(V3 p) => V3(
      position.dx + p.x * c - p.y * s,
      position.dy + p.x * s + p.y * c,
      z + p.z + p.x * grade,
    );
    void draw(Face f) =>
        scene.face([for (final p in f.points) world(p)], f.color);
    double depth(Face f) {
      var sum = 0.0;
      for (final p in f.points) {
        final w = world(p);
        sum += pow(w.x - scene.camera.x, 2) + pow(w.y - scene.camera.y, 2);
      }
      return sum / f.points.length;
    }

    void sorted(List<Face> faces) {
      final keyed = [for (final f in faces) (depth(f), f)]
        ..sort((a, b) => b.$1.compareTo(a.$1));
      for (final (_, f) in keyed) {
        draw(f);
      }
    }

    if (hoodOnly) {
      // Ghế lái: nắp ca pô và mặt táp lô, bỏ phần thân xe sau kính lái.
      sorted([
        for (final f in _body)
          if (f.points.every((p) => p.x >= 2.0)) f,
      ]);
      box(1.95, -1.5, 0.3, 2.3, 1.5, 0.98, 0xFF3A4047).forEach(draw);
      return;
    }

    // Bóng đổ dưới gầm.
    scene.face(
      [
        for (final (x, y) in const [
          (-1.05, -0.95),
          (3.5, -0.95),
          (3.5, 0.9),
          (-1.05, 0.9),
        ])
          world(V3(x, y, 0.01)),
      ],
      0x4D000000,
      cull: false,
    );

    // Phía nào của xe đang quay về máy quay.
    final toCamera =
        -(scene.camera.x - position.dx) * s +
        (scene.camera.y - position.dy) * c;
    void discs(double side) {
      for (final x in const [0.0, 2.6]) {
        final turn = x > 0 ? -steerAngle : 0.0;
        draw(Face(_disc(x, side * 0.853, 0.38, 14, 0), 0xFF14161A));
        draw(Face(_disc(x, side * 0.87, 0.31, 14, turn), _tyre));
        draw(Face(_disc(x, side * 0.875, 0.2, 10, turn), _hub));
      }
    }

    // Phần lốp dưới gầm, nhìn thấy từ phía trước và phía sau.
    for (final x in const [0.0, 2.6]) {
      for (final side in const [-1.0, 1.0]) {
        final y = side * 0.74;
        box(x - 0.24, y - 0.1, 0, x + 0.24, y + 0.1, 0.4, _tyre).forEach(draw);
      }
    }
    discs(toCamera > 0 ? -1 : 1);
    sorted(_body);

    void lamp(double x, double y1, double y2, double z1, double z2, int color) {
      final f = Face([
        V3(x, y1, z1),
        V3(x, y2, z1),
        V3(x, y2, z2),
        V3(x, y1, z2),
      ], color);
      draw(x > 0 ? f : Face(f.points.reversed.toList(), color));
    }

    for (final side in const [-1.0, 1.0]) {
      final on = side > 0 ? leftOn : rightOn;
      final (a, b) = side > 0 ? (0.32, 0.6) : (-0.6, -0.32);
      final (oa, ob) = side > 0 ? (0.6, 0.72) : (-0.72, -0.6);
      lamp(3.47, a, b, 0.46, 0.58, 0xFFF4F1DC);
      lamp(3.42, oa, ob, 0.44, 0.62, on ? 0xFFFFA51F : 0xFFC98B3A);
      lamp(-0.97, a, b, 0.62, 0.78, braking ? 0xFFFF2B1C : 0xFF9C1F18);
      lamp(-0.93, oa, ob, 0.6, 0.8, on ? 0xFFFFA51F : 0xFFB06A28);
    }
    if (reversing) lamp(-0.97, -0.14, 0.14, 0.62, 0.7, 0xFFFFFFFF);
    lamp(-0.98, -0.24, 0.24, 0.46, 0.57, 0xFFE9ECEF);

    sorted(_cabin);
    discs(toCamera > 0 ? 1 : -1);
  }
}

/// Xe máy có người lái. Gốc là điểm giữa hai bánh.
void paintMotorbike(Scene scene, Offset at, double heading, int shirt) {
  final d = unit(heading), l = leftOf(d);
  V3 w(double x, double y, double z) =>
      V3(at.dx + d.dx * x + l.dx * y, at.dy + d.dy * x + l.dy * y, z);
  void block(
    double x1,
    double x2,
    double half,
    double z1,
    double z2,
    int color,
  ) {
    for (final f in box(x1, -half, z1, x2, half, z2, color)) {
      scene.face([for (final p in f.points) w(p.x, p.y, p.z)], f.color);
    }
  }

  scene.ground(
    [
      for (final (x, y) in const [
        (-0.9, -0.3),
        (0.9, -0.3),
        (0.9, 0.3),
        (-0.9, 0.3),
      ])
        at + d * x + l * y,
    ],
    0x55000000,
    0.01,
  );
  block(-0.9, -0.35, 0.06, 0, 0.55, _tyre);
  block(0.45, 0.95, 0.06, 0, 0.55, _tyre);
  block(-0.7, 0.45, 0.14, 0.3, 0.75, 0xFF8C2A2A);
  block(0.45, 0.6, 0.3, 0.75, 1.0, 0xFF33373C);
  block(-0.35, 0.05, 0.22, 0.75, 1.32, shirt);
  block(-0.28, 0.02, 0.15, 1.32, 1.62, 0xFFE7E3DA);
}

void paintPerson(Scene scene, Offset at, int shirt) {
  void block(double half, double z1, double z2, int color) => scene.faces(
    box(at.dx - half, at.dy - half, z1, at.dx + half, at.dy + half, z2, color),
  );
  block(0.14, 0, 0.8, 0xFF2F3A4A);
  block(0.2, 0.8, 1.4, shirt);
  block(0.12, 1.4, 1.68, 0xFFE0B48C);
}

/// Cây tán tròn cắt gọn, kiểu trồng ở dải phân cách.
void paintBush(Scene scene, Offset at, double size) {
  if (scene.recorder case final r?) return r.prop('bush', [at.dx, at.dy, size]);
  scene.faces(
    box(
      at.dx - 0.06,
      at.dy - 0.06,
      0,
      at.dx + 0.06,
      at.dy + 0.06,
      size * 0.6,
      0xFF6B5138,
    ),
  );
  _blob(scene, V3(at.dx, at.dy, size), size * 0.55, 0xFF5E9E32);
}

void paintTree(Scene scene, Offset at, double height) {
  if (scene.recorder case final r?) {
    return r.prop('tree', [at.dx, at.dy, height]);
  }
  scene.faces(
    box(
      at.dx - 0.15,
      at.dy - 0.15,
      0,
      at.dx + 0.15,
      at.dy + 0.15,
      height * 0.6,
      0xFF6E5A45,
    ),
  );
  _blob(scene, V3(at.dx, at.dy, height * 0.78), height * 0.3, 0xFF3F7D35);
}

void _blob(Scene scene, V3 c, double r, int color) {
  const n = 7;
  const rows = [(-0.75, 0.55), (-0.1, 1.0), (0.55, 0.78), (0.95, 0.2)];
  V3 at(int row, int i) {
    final (h, k) = rows[row];
    final a = 2 * pi * i / n;
    return V3(c.x + cos(a) * r * k, c.y + sin(a) * r * k, c.z + h * r);
  }

  for (var row = 0; row < rows.length - 1; row++) {
    for (var i = 0; i < n; i++) {
      scene.face([
        at(row, i),
        at(row, i + 1),
        at(row + 1, i + 1),
        at(row + 1, i),
      ], shade(color, 0.72 + row * 0.16 + (i.isEven ? 0.05 : 0)));
    }
  }
  scene.face([for (var i = 0; i < n; i++) at(3, i)], shade(color, 1.18));
}

/// Cây cọ như ở các khu công nghiệp phía nam.
void paintPalm(Scene scene, Offset at, double height, int seed) {
  if (scene.recorder case final r?) {
    return r.prop('palm', [at.dx, at.dy, height, seed]);
  }
  scene.faces(
    box(
      at.dx - 0.28,
      at.dy - 0.28,
      0,
      at.dx + 0.28,
      at.dy + 0.28,
      height,
      0xFF5F4E3C,
    ),
  );
  for (var i = 0; i < 9; i++) {
    final a = 2 * pi * i / 9 + seed * 0.7;
    final d = unit(a), side = leftOf(d) * 0.42;
    final mid = at + d * 1.7, tip = at + d * 3.3;
    final lift = i.isEven ? 1.1 : 0.55;
    final color = i.isEven ? 0xFF4C8537 : 0xFF3A6E2E;
    final root = V3.ground(at, height - 0.1);
    final m1 = V3.ground(mid + side, height + lift - 0.25);
    final m2 = V3.ground(mid - side, height + lift - 0.25);
    final top = V3.ground(mid, height + lift);
    final end = V3.ground(tip, height + lift - 1.5);
    scene
      ..face([root, m1, top], shade(color, 0.9), cull: false)
      ..face([root, top, m2], color, cull: false)
      ..face([top, m1, end], shade(color, 1.05), cull: false)
      ..face([top, end, m2], shade(color, 0.82), cull: false);
  }
}

void paintPole(Scene scene, Offset at, Offset arm, double height) {
  if (scene.recorder case final r?) {
    return r.prop('pole', [at.dx, at.dy, arm.dx, arm.dy, height]);
  }
  scene.faces(
    box(
      at.dx - 0.13,
      at.dy - 0.13,
      0,
      at.dx + 0.13,
      at.dy + 0.13,
      height,
      0xFF9B9C98,
    ),
  );
  final tip = at + arm;
  final n = leftOf(arm / arm.distance) * 0.08;
  scene.face(
    [
      V3.ground(at + n, height),
      V3.ground(at - n, height),
      V3.ground(tip - n, height + 0.5),
      V3.ground(tip + n, height + 0.5),
    ],
    0xFF7F827F,
    cull: false,
  );
}

final Map<String, TextPainter> _labels = {};

/// Chữ căn giữa tại [center], cao [size] mét.
void label(
  Canvas canvas,
  String text,
  Offset center,
  double size,
  Color color,
) {
  // Dàn chữ ở cỡ lớn rồi thu nhỏ, vì cỡ chữ dưới 1 bị làm tròn.
  final painter = _labels.putIfAbsent(
    '$text/${color.toARGB32()}',
    () => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 40,
          height: 1.05,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..scale(size / 40);
  painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  canvas.restore();
}

/// Biển chữ nhật nền xanh trên cột, chân biển tại [at].
void paintBoard(Scene scene, V3 at, String big, String small, Offset travel) {
  if (scene.recorder case final r?) {
    return r.prop('board', [
      at.x,
      at.y,
      WorldRecorder.facing(travel),
      big,
      small,
    ]);
  }
  scene.sprite(at, (c) {
    c.drawRect(
      const Rect.fromLTRB(-0.05, -1.6, 0.05, 0),
      Paint()..color = const Color(0xFF8C9196),
    );
    final board = RRect.fromLTRBR(
      -0.95,
      -2.75,
      0.95,
      -1.45,
      const Radius.circular(0.12),
    );
    c
      ..drawRRect(board, Paint()..color = const Color(0xFFFFFFFF))
      ..drawRRect(
        board.deflate(0.05),
        Paint()..color = const Color(0xFF0B57A4),
      );
    label(c, big, const Offset(0, -2.28), 0.58, const Color(0xFFFFFFFF));
    label(c, small, const Offset(0, -1.75), 0.24, const Color(0xFFFFFFFF));
  });
}

/// Biển tròn viền đỏ ghi tốc độ tối đa.
void paintSpeedSign(Scene scene, Offset at, int limit, Offset travel) {
  if (scene.recorder case final r?) {
    return r.prop('speed', [at.dx, at.dy, WorldRecorder.facing(travel), limit]);
  }
  scene.sprite(V3.ground(at), (c) {
    c
      ..drawRect(
        const Rect.fromLTRB(-0.05, -2.2, 0.05, 0),
        Paint()..color = const Color(0xFF8C9196),
      )
      ..drawCircle(
        const Offset(0, -2.6),
        0.5,
        Paint()..color = const Color(0xFFD0261E),
      )
      ..drawCircle(
        const Offset(0, -2.6),
        0.38,
        Paint()..color = const Color(0xFFFFFFFF),
      );
    label(c, '$limit', const Offset(0, -2.6), 0.42, const Color(0xFF15181B));
  });
}

/// Đèn tín hiệu ba màu trên cột.
void paintTrafficLight(Scene scene, V3 at, int lit) {
  scene.sprite(at, (c) {
    c
      ..drawRect(
        const Rect.fromLTRB(-0.07, -3, 0.07, 0),
        Paint()..color = const Color(0xFF6D7378),
      )
      ..drawRRect(
        RRect.fromLTRBR(-0.32, -4.7, 0.32, -2.9, const Radius.circular(0.12)),
        Paint()..color = const Color(0xFF17191C),
      );
    const on = [Color(0xFFFF3B2F), Color(0xFFFFC52E), Color(0xFF35D26A)];
    for (var i = 0; i < 3; i++) {
      c.drawCircle(
        Offset(0, -4.38 + i * 0.57),
        0.22,
        Paint()..color = i == lit ? on[i] : const Color(0xFF3A3E43),
      );
    }
  });
}

/// Biển báo dùng trong sân sát hạch.
enum RoadSign { stop, walk, slopeUp, slopeDown, signal, right, park, railway }

void paintRoadSign(Scene scene, Offset at, Offset travel, RoadSign kind) {
  if (scene.recorder case final r?) {
    return r.prop('sign', [
      at.dx,
      at.dy,
      WorldRecorder.facing(travel),
      kind.name,
    ]);
  }
  Paint fill(int color) => Paint()..color = Color(color);
  scene.sprite(V3.ground(at), (c) {
    c
      ..drawRect(const Rect.fromLTRB(-0.04, -2.1, 0.04, 0), fill(0xFF8C9196))
      ..translate(0, -2.4);
    void polygon(int sides, double radius, double from, int color) =>
        c.drawPath(
          Path()..addPolygon([
            for (var i = 0; i < sides; i++)
              unit(from + 2 * pi * i / sides) * radius,
          ], true),
          fill(color),
        );
    void warning() {
      polygon(3, 0.55, -pi / 2, 0xFFD02A20);
      polygon(3, 0.4, -pi / 2, 0xFFF9C531);
    }

    const ink = 0xFF15181B;
    switch (kind) {
      case RoadSign.stop:
        polygon(8, 0.45, pi / 8, 0xFFFFFFFF);
        polygon(8, 0.41, pi / 8, 0xFFC81E1E);
        label(c, 'STOP', Offset.zero, 0.26, const Color(0xFFFFFFFF));
      case RoadSign.walk:
        warning();
        c
          ..drawCircle(const Offset(0, -0.15), 0.05, fill(ink))
          ..drawRect(const Rect.fromLTRB(-0.04, -0.1, 0.04, 0.17), fill(ink));
      case RoadSign.slopeUp || RoadSign.slopeDown:
        warning();
        final s = kind == RoadSign.slopeUp ? 1.0 : -1.0;
        c.drawPath(
          Path()..addPolygon([
            Offset(-0.2 * s, 0.15),
            Offset(0.2 * s, 0.15),
            Offset(0.2 * s, -0.04),
          ], true),
          fill(ink),
        );
      case RoadSign.signal:
        warning();
        for (final (y, color) in const [
          (-0.13, 0xFFD02A20),
          (0.0, 0xFFE8901A),
          (0.13, 0xFF1F8A4C),
        ]) {
          c.drawCircle(Offset(0, y), 0.055, fill(color));
        }
      case RoadSign.railway:
        warning();
        c.drawRect(const Rect.fromLTRB(-0.17, -0.04, 0.17, 0.14), fill(ink));
      case RoadSign.right:
        c
          ..drawCircle(Offset.zero, 0.42, fill(0xFF0B57A4))
          ..drawRect(
            const Rect.fromLTRB(-0.25, -0.05, 0.08, 0.05),
            fill(0xFFFFFFFF),
          )
          ..drawPath(
            Path()..addPolygon(const [
              Offset(0.05, -0.17),
              Offset(0.28, 0),
              Offset(0.05, 0.17),
            ], true),
            fill(0xFFFFFFFF),
          );
      case RoadSign.park:
        c.drawRect(
          const Rect.fromLTRB(-0.38, -0.38, 0.38, 0.38),
          fill(0xFF0B57A4),
        );
        label(c, 'P', Offset.zero, 0.62, const Color(0xFFFFFFFF));
    }
  });
}
