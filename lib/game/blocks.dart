import 'dart:math';
import 'dart:ui';

import 'geometry.dart';
import 'models.dart';
import 'scene.dart';

/// Mô hình ghép từ các khối lồi, xếp khối xa trước gần sau khi vẽ.
class BlockModel {
  /// [under] khối đầu tiên là gầm và bánh, luôn vẽ trước phần thân.
  BlockModel(this.blocks, {this.under = 0})
    : _centers = [
        for (final block in blocks)
          () {
            final points = [for (final f in block) ...f.points];
            var x = 0.0, y = 0.0;
            for (final p in points) {
              x += p.x / points.length;
              y += p.y / points.length;
            }
            return Offset(x, y);
          }(),
      ];

  /// Mỗi khối gồm các mặt nhìn ra ngoài. Trục x là hướng đầu, y là bên trái.
  final List<List<Face>> blocks;
  final int under;
  final List<Offset> _centers;

  void paint(
    Scene scene,
    Offset at,
    double heading, {
    Rect? shadow,
    Iterable<Face> lamps = const [],
  }) {
    final c = cos(heading), s = sin(heading);
    V3 world(V3 p) =>
        V3(at.dx + p.x * c - p.y * s, at.dy + p.x * s + p.y * c, p.z);
    if (shadow != null) {
      scene.face(
        [
          for (final p in [
            shadow.topLeft,
            shadow.topRight,
            shadow.bottomRight,
            shadow.bottomLeft,
          ])
            world(V3.ground(p, 0.02)),
        ],
        0x4D000000,
        cull: false,
      );
    }
    final order =
        [
          for (var i = 0; i < blocks.length; i++)
            (
              scene.distanceTo(
                at +
                    unit(heading) * _centers[i].dx +
                    leftOf(unit(heading)) * _centers[i].dy,
              ),
              i,
            ),
        ]..sort((a, b) {
          final la = a.$2 < under, lb = b.$2 < under;
          return la == lb ? b.$1.compareTo(a.$1) : (la ? -1 : 1);
        });
    for (final (_, i) in order) {
      for (final f in blocks[i]) {
        scene.face([for (final p in f.points) world(p)], f.color);
      }
    }
    for (final f in lamps) {
      scene.face([for (final p in f.points) world(p)], f.color);
    }
  }
}

/// Hình chữ nhật đứng ở mặt trước hoặc mặt sau, tại [x].
Face panelX(
  double x,
  double y1,
  double y2,
  double z1,
  double z2,
  int color, {
  bool front = true,
}) {
  final p = [V3(x, y1, z1), V3(x, y2, z1), V3(x, y2, z2), V3(x, y1, z2)];
  return Face(front ? p : p.reversed.toList(), color);
}

/// Hình chữ nhật đứng ở hông, [y] dương là bên trái.
Face panelY(double y, double x1, double x2, double z1, double z2, int color) {
  final p = [V3(x1, y, z1), V3(x2, y, z1), V3(x2, y, z2), V3(x1, y, z2)];
  return Face(y < 0 ? p : p.reversed.toList(), color);
}

/// Cụm bánh hai bên của một trục.
List<List<Face>> axle(double x, double half, [double radius = 0.5]) => [
  for (final side in const [-1.0, 1.0])
    [
      ...box(
        x - radius * 0.8,
        min(side * half, side * (half - 0.35)),
        0,
        x + radius * 0.8,
        max(side * half, side * (half - 0.35)),
        radius * 1.8,
        0xFF1E2023,
      ),
      for (final (r, color) in [
        (radius, 0xFF25282C),
        (radius * 0.55, 0xFFA9AFB5),
      ])
        Face([
          for (var i = 0; i < 12; i++)
            V3(
              x + r * cos(2 * pi * i / 12) * -side,
              side * (half + 0.01 + (radius - r) * 0.02),
              radius + r * sin(2 * pi * i / 12),
            ),
        ], color),
    ],
];

/// Đầu kéo mũi bằng.
BlockModel buildTractor(int body) => BlockModel([
  box(-0.9, -0.45, 0.5, 2.6, 0.45, 0.95, 0xFF33383E),
  box(-0.5, -0.7, 0.95, 0.9, 0.7, 1.05, 0xFF23272B),
  for (final x in const [0.0, 3.8]) ...axle(x, 1.22),
  [
    ...box(2.6, -1.22, 0.55, 5.1, 1.22, 3.5, body, top: shade(body, 1.05)),
    // Kính lái, mặt ca lăng, cản trước.
    panelX(5.12, -1.1, 1.1, 1.85, 2.95, 0xFF26323E),
    panelX(5.12, -0.8, 0.8, 0.95, 1.65, 0xFF23272B),
    panelX(5.13, -0.7, 0.7, 1.1, 1.18, 0xFFB4BAC0),
    panelX(5.13, -0.7, 0.7, 1.4, 1.48, 0xFFB4BAC0),
    panelX(5.14, -1.2, 1.2, 0.5, 0.88, 0xFF3A4047),
    for (final side in const [-1.0, 1.0]) ...[
      panelX(
        5.15,
        min(side * 0.72, side * 1.12),
        max(side * 0.72, side * 1.12),
        0.62,
        0.84,
        0xFFF4F1DC,
      ),
      panelY(side * 1.235, 3.7, 4.95, 1.85, 2.85, 0xFF26323E),
      panelY(side * 1.235, 2.7, 5.0, 1.55, 1.7, shade(body, 0.6)),
    ],
  ],
  // Chụp cản gió trên nóc.
  box(2.7, -1.1, 3.5, 4.4, 1.1, 3.95, shade(body, 0.95)),
  for (final side in const [-1.0, 1.0])
    box(
      4.75,
      min(side * 1.3, side * 1.52),
      1.9,
      4.9,
      max(side * 1.3, side * 1.52),
      2.75,
      0xFF1B1E22,
    ),
], under: 6);

/// Rơ moóc, gốc là chốt kéo.
BlockModel buildTrailer(int color, {bool flat = false}) => BlockModel([
  box(-9.8, -0.5, 0.75, -0.2, 0.5, 1.05, 0xFF2B3036),
  for (final x in const [-6.2, -7.4, -8.6]) ...axle(x, 1.2),
  if (flat) ...[
    box(-10.4, -1.25, 1.05, 1.5, 1.25, 1.3, 0xFF5E4A36),
    for (final x in const [-8.6, -5.8, -3.0, -0.2])
      box(x - 0.9, -0.85, 1.3, x + 0.9, 0.85, 2.6, color),
  ] else
    [
      ...box(-10.4, -1.25, 1.05, 1.5, 1.25, 3.95, color),
      for (final side in const [-1.0, 1.0]) ...[
        panelY(side * 1.26, -10.2, 1.3, 1.2, 1.55, 0xFFC62F24),
        for (var x = -9.2; x < 1; x += 1.6)
          panelY(side * 1.26, x, x + 0.08, 1.6, 3.85, shade(color, 0.68)),
      ],
      // Cửa thùng phía sau.
      panelX(-10.42, -0.04, 0.04, 1.2, 3.85, 0xFF5B6269, front: false),
      for (final y in const [-0.6, 0.6])
        panelX(-10.42, y - 0.04, y + 0.04, 1.2, 3.85, 0xFF9BA1A7, front: false),
    ],
  [
    ...box(-10.45, -1.2, 0.6, -10.3, 1.2, 0.9, 0xFF23272B),
    for (final side in const [-1.0, 1.0])
      panelX(
        -10.47,
        min(side * 0.75, side * 1.15),
        max(side * 0.75, side * 1.15),
        0.65,
        0.85,
        0xFF9C1F18,
        front: false,
      ),
  ],
], under: 7);

/// Xe tải thùng nhỏ của người khác, gốc ở giữa xe.
BlockModel buildLorry(int cab, int cargo) => BlockModel([
  box(-3.9, -0.5, 0.5, 3.6, 0.5, 0.95, 0xFF2B3036),
  for (final x in const [-2.4, 2.8]) ...axle(x, 1.1, 0.45),
  [
    ...box(-4, -1.2, 0.95, 1.9, 1.2, 3.3, cargo),
    panelX(-4.02, -0.04, 0.04, 1, 3.2, shade(cargo, 0.5), front: false),
    for (final side in const [-1.0, 1.0])
      panelX(
        -4.02,
        min(side * 0.8, side * 1.1),
        max(side * 0.8, side * 1.1),
        1,
        1.2,
        0xFFB3261E,
        front: false,
      ),
  ],
  [
    ...box(2.1, -1.1, 0.5, 4, 1.1, 2.6, cab),
    panelX(4.02, -1, 1, 1.5, 2.4, 0xFF26323E),
    for (final side in const [-1.0, 1.0]) ...[
      panelY(side * 1.11, 2.8, 3.8, 1.5, 2.3, 0xFF26323E),
      panelX(
        4.02,
        min(side * 0.65, side * 1.0),
        max(side * 0.65, side * 1.0),
        0.75,
        1,
        0xFFF4F1DC,
      ),
    ],
  ],
], under: 5);
