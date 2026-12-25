import 'dart:math';
import 'dart:ui';

import 'blocks.dart';
import 'car.dart';
import 'course_view.dart' show paintMapFrame;
import 'geometry.dart';
import 'haul_session.dart';
import 'highway.dart';
import 'models.dart';
import 'scene.dart';
import 'truck.dart';

const _asphalt = 0xFF6F7175;
const _concrete = 0xFF9C9A92;
const _grass = 0xFF84A85A;
const _water = 0xFF6E98A8;
const _white = 0xFFF2F2EC;

class _Prop {
  const _Prop(this.at, this.radius, this.reach, this.paint);

  final Offset at;
  final double radius;

  /// Khoảng cách xa nhất còn vẽ.
  final double reach;
  final void Function(Scene scene) paint;
}

/// Hình ảnh quốc lộ: ruộng, sông, khu dân cư, kho hàng và xe cộ.
abstract final class HaulView {
  static const _chunk = 10.0;

  static final _cars = [
    for (final color in const [0xFFE4E6E8, 0xFF8E1F22, 0xFF2D4A6E, 0xFF3A3D41])
      CarModel(body: color, roof: color),
  ];
  static final _lorries = [
    for (final (cab, cargo) in const [
      (0xFF2F6DB2, 0xFFDADDE0),
      (0xFFE4E6E8, 0xFF3F7F5B),
      (0xFFC94F3D, 0xFFE9DCC3),
      (0xFFD98E1F, 0xFF4A6A8C),
    ])
      buildLorry(cab, cargo),
  ];
  static const _shirts = [0xFF2F6DB2, 0xFFC94F3D, 0xFF3F8F5B, 0xFFD9A441];
  static final tractor = buildTractor(0xFFB3261E);
  static final Map<Cargo, BlockModel> _trailers = {};
  static BlockModel trailer(Cargo cargo) => _trailers.putIfAbsent(
    cargo,
    () => buildTrailer(cargo.color, flat: cargo.flat),
  );

  /// Vật thể ven đường, chia theo từng đoạn dài [_chunk].
  static final List<List<_Prop>> _props = _build();

  static Offset _at(double s, double right) => Highway.at(s, right);

  static List<List<_Prop>> _build() {
    final random = Random(5);
    final count = (Highway.length / _chunk).round();
    final chunks = [for (var i = 0; i < count; i++) <_Prop>[]];
    void add(
      double s,
      double right,
      double radius,
      double reach,
      void Function(Scene scene, Offset at) paint,
    ) {
      final at = _at(s, right);
      chunks[(Highway.wrap(s) / _chunk).floor() % count].add(
        _Prop(at, radius, reach, (scene) => paint(scene, at)),
      );
    }

    bool yard(double s, double right) =>
        right > 0 &&
        Highway.gap(Highway.depotNear(s).at, s).abs() < Depot.half + 14;

    for (var i = 0; i < count; i++) {
      final s = i * _chunk;
      if (Highway.river(s)) continue;
      final town = Highway.town(s);
      for (final side in const [-1.0, 1.0]) {
        if (yard(s, side)) continue;
        if (town) {
          if (i.isEven) {
            _house(add, random, s, side);
          } else if (i % 3 == 0) {
            add(s, side * 12.5, 3, 170, (c, p) => paintTree(c, p, 6));
          }
        } else {
          final pick = random.nextInt(10);
          final right = side * (13.5 + random.nextDouble() * 5);
          final h = 6 + random.nextDouble() * 4;
          if (pick < 3) {
            add(s, right, 4, 230, (c, p) => paintTree(c, p, h));
          } else if (pick < 6) {
            add(s, right, 4, 230, (c, p) => paintPalm(c, p, h, i));
          }
          if (pick == 7) {
            // Lùm cây xa giữa ruộng.
            for (var k = 0; k < 3; k++) {
              add(
                s + k * 7,
                side * (55 + random.nextDouble() * 50),
                4,
                300,
                (c, p) => paintTree(c, p, h + 2),
              );
            }
          }
        }
        if (i % 4 == 0) {
          final d = unit(Highway.heading(s));
          final arm = leftOf(d) * side * 2.6;
          if (town) {
            add(s, side * 11.4, 3, 190, (c, p) => paintPole(c, p, arm, 9));
          }
        }
      }
    }

    // Biển tốc độ ở đầu mỗi đoạn và biển chỉ kho trên cao.
    for (final depot in Highway.depots) {
      for (final (offset, limit) in const [(-262.0, 60), (262.0, 80)]) {
        add(
          depot.at + offset,
          11.6,
          2,
          120,
          (c, p) => _facing(c, depot.at + offset)
              ? paintSpeedSign(
                  c,
                  p,
                  limit,
                  unit(Highway.heading(depot.at + offset)),
                )
              : null,
        );
      }
      for (final (offset, text) in const [
        (-900.0, '900 m'),
        (-400.0, '400 m'),
        (-85.0, 'Vào kho'),
      ]) {
        _gantry(add, depot.at + offset, depot.name, text);
      }
      _warehouse(add, depot);
    }
    return chunks;
  }

  static bool _facing(Scene scene, double s) =>
      scene.recorder != null ||
      dot(unit(scene.camera.yaw), unit(Highway.heading(s))) > 0;

  static const _walls = [
    0xFFE9DCC3,
    0xFFD9E3E6,
    0xFFE6C9A8,
    0xFFCFDDC9,
    0xFFEDE6DA,
    0xFFBFD3E0,
  ];

  static void _house(
    void Function(double, double, double, double, void Function(Scene, Offset))
    add,
    Random random,
    double s,
    double side,
  ) {
    final wall = _walls[random.nextInt(_walls.length)];
    final floors = 1 + random.nextInt(3);
    final h = floors * 3.4 + 0.5;
    final half = 6 + random.nextDouble() * 2.5;
    // Trục y của khối hướng sang trái đường; mặt tiền quay ra đường.
    final face = side * 5.0;
    final style = random.nextInt(4);
    final model = BlockModel([
      [
        ...box(-half, -5, 0, half, 5, h, wall, top: 0xFFA9685A),
        panelY(face * 1.005, -half + 0.5, half - 0.5, 0, 2.6, 0xFF5B6B78),
        panelY(
          face * 1.008,
          -half + 0.2,
          half - 0.2,
          2.7,
          3.4,
          const [0xFFB8322A, 0xFF1F5FA8, 0xFF2D7F53, 0xFFD98E1F][style],
        ),
        for (var f = 1; f < floors; f++)
          for (var x = -half + 1; x < half - 2; x += 3)
            panelY(
              face * 1.005,
              x,
              x + 1.8,
              f * 3.4 + 0.9,
              f * 3.4 + 2.4,
              0xFF4B6476,
            ),
      ],
    ]);
    final heading = Highway.heading(s);
    add(s, side * (21 + random.nextDouble() * 2), 10, 260, (c, p) {
      if (c.recorder case final recorder?) {
        return recorder.prop('house', [
          p.dx,
          p.dy,
          (leftOf(unit(heading)) * side).direction,
          half * 2,
          10,
          floors,
          wall & 0xFFFFFF,
          style,
        ]);
      }
      model.paint(c, p, heading);
    });
  }

  static void _gantry(
    void Function(double, double, double, double, void Function(Scene, Offset))
    add,
    double s,
    String name,
    String text,
  ) {
    final heading = Highway.heading(s);
    final model = BlockModel([
      box(-0.15, 5.6, 0, 0.15, 5.9, 7, 0xFF8C9196),
      box(-0.15, -5.9, 0, 0.15, -5.6, 7, 0xFF8C9196),
      box(-0.12, -5.9, 6.6, 0.12, 5.9, 6.9, 0xFF8C9196),
      box(-0.1, -4, 5.1, 0.1, 4, 7.9, 0xFF0F6B3C),
    ]);
    add(s, 5.75, 7, 280, (c, p) {
      if (c.recorder case final recorder?) {
        return recorder.prop('gantry', [p.dx, p.dy, heading + pi, name, text]);
      }
      model.paint(c, p, heading);
      if (!_facing(c, s)) return;
      c.sprite(V3.ground(p - unit(heading) * 0.12, 6.5), (canvas) {
        label(canvas, name, const Offset(0, -0.55), 1.15, const Color(_white));
        label(canvas, text, const Offset(0, 0.75), 0.8, const Color(_white));
      });
    });
  }

  static void _warehouse(
    void Function(double, double, double, double, void Function(Scene, Offset))
    add,
    Depot depot,
  ) {
    for (final x in const [-36.0, -12.0, 12.0, 36.0]) {
      final heading = Highway.heading(depot.at + x);
      final model = BlockModel([
        [
          ...box(-12, -9, 0, 12, 9, 8, 0xFFD3D8DC, top: 0xFF6C7A86),
          panelY(9.03, -12, 12, 6.6, 7.6, 0xFF1F5FA8),
          for (final d in const [-7.5, 0.0, 7.5])
            panelY(9.03, d - 2.2, d + 2.2, 0.8, 4.6, 0xFF7E8A94),
        ],
      ]);
      add(depot.at + x, Depot.depth + 10.5, 15, 300, (c, p) {
        if (c.recorder case final recorder?) {
          return recorder.prop('warehouse', [
            p.dx,
            p.dy,
            leftOf(unit(heading)).direction,
            x == -12 ? 'KHO ${depot.name.toUpperCase()}' : '',
          ]);
        }
        model.paint(c, p, heading);
        if (x != -12) return;
        final board = p + leftOf(unit(heading)) * 9.2;
        c.sprite(V3.ground(board, 7.1), (canvas) {
          label(
            canvas,
            'KHO ${depot.name.toUpperCase()}',
            Offset.zero,
            0.95,
            const Color(_white),
          );
        });
      });
    }
    for (var x = -Depot.hedge + 4; x < Depot.hedge; x += 8) {
      add(depot.at + x, 11.8, 2, 150, (c, p) => paintBush(c, p, 1.8));
    }
  }

  static void paintWorld(Scene scene, HaulSession session) {
    scene.sky(_grass);
    _hills(scene);
    final (eye, _) = Highway.locate(
      Offset(scene.camera.x, scene.camera.y),
      session.s,
    );
    final reach = scene.fogEnd;
    final base = (eye / _chunk).floor() * _chunk;
    final span = (reach / _chunk).ceil();
    final visible = [
      for (var k = -span; k <= span; k++)
        if (scene.visible(_at(base + (k + 0.5) * _chunk, 0), 24, reach))
          Highway.wrap(base + k * _chunk),
    ];

    _fields(scene, base, span);
    for (final s in visible) {
      _road(scene, s);
    }
    for (final depot in Highway.depots) {
      if (scene.visible(_at(depot.at, 28), 85)) {
        _yard(scene, depot, session, depot == session.job.goal);
      }
    }
    for (final s in visible) {
      _rails(scene, s);
    }
    for (var k = -span; k <= span; k++) {
      final s = Highway.wrap(base + k * _chunk);
      for (final prop in _props[(s / _chunk).floor() % _props.length]) {
        if (scene.visible(prop.at, prop.radius, min(prop.reach, reach))) {
          scene.object(scene.distanceTo(prop.at), () => prop.paint(scene));
        }
      }
    }
    if (scene.recorder != null) scene.paintObjects();
  }

  static void paint(Scene scene, HaulSession session, {bool cab = false}) {
    paintWorld(scene, session);
    for (final v in session.traffic) {
      final at = v.position;
      if (scene.visible(at, 5)) {
        scene.object(scene.distanceTo(at), () => _traffic(scene, v, at));
      }
    }
    _player(scene, session, cab: cab);
    scene.paintObjects();
  }

  /// Dãy đồi mờ ở chân trời, cố định theo hướng la bàn.
  static void _hills(Scene scene) {
    if (scene.camera.pitch > 0.8) return;
    final w = scene.size.width;
    final horizon = scene.horizon;
    for (final (height, seed, color) in const [
      (0.075, 1.0, 0xFFB3CBD8),
      (0.045, 4.0, 0xFF9DBBB9),
    ]) {
      final path = Path()..moveTo(0, horizon + 2);
      for (var x = 0.0; x <= w + 12; x += 12) {
        final a = scene.camera.yaw - atan((x - w / 2) / scene.focal);
        final h =
            0.5 +
            0.28 * sin(a * 3 + seed) +
            0.16 * sin(a * 8 + seed * 2) +
            0.06 * sin(a * 23);
        path.lineTo(x, horizon - h * height * scene.focal);
      }
      path
        ..lineTo(w + 12, horizon + 2)
        ..close();
      scene.canvas.drawPath(path, Paint()..color = Color(color));
    }
  }

  static void _quad(
    Scene scene,
    double s1,
    double s2,
    double r1,
    double r2,
    int color,
  ) =>
      scene.ground([_at(s1, r1), _at(s1, r2), _at(s2, r2), _at(s2, r1)], color);

  static const _crops = [0xFF8DB65A, 0xFFA3BE5C, 0xFF77A650, 0xFFC2BE66];

  static void _fields(Scene scene, double base, int span) {
    const long = 40.0;
    final first = ((base - span * _chunk) / long).floor();
    final last = ((base + span * _chunk) / long).ceil();
    final count = (Highway.length / long).floor();
    for (var i = first; i <= last; i++) {
      final k = i % count;
      final s = k * long;
      final river = [
        for (final r in Highway.rivers)
          if (Highway.gap(r, s + long / 2).abs() < 80) r,
      ].firstOrNull;
      if (river != null || Highway.town(s + 20)) continue;
      for (final side in const [-1, 1]) {
        if (!scene.visible(_at(s + 20, side * 60), 60)) continue;
        for (final (row, (a, b)) in const [
          (16.0, 50.0),
          (52.0, 100.0),
        ].indexed) {
          _quad(
            scene,
            s + 1,
            s + long - 1,
            side * a,
            side * b,
            _crops[(k * 7 + row * 3 + side) % 4],
          );
        }
      }
    }
    for (final r in Highway.rivers) {
      if (!scene.visible(_at(r, 0), 150)) continue;
      const h = Highway.riverHalf;
      for (var x = -150.0; x < 150; x += 30) {
        _quad(scene, r - h - 5, r + h + 5, x, x + 30, 0xFFB59F72);
      }
      for (var x = -150.0; x < 150; x += 30) {
        _quad(scene, r - h, r + h, x, x + 30, _water);
      }
    }
  }

  static void _road(Scene scene, double s) {
    final e = s + _chunk;
    const half = Highway.half;
    final far = scene.distanceTo(_at(s + _chunk / 2, 0)) > 110;
    if (!Highway.river(s + 5)) {
      _quad(scene, s, e, -half - 2.5, half + 2.5, 0xFFA8A07A);
    }
    _quad(scene, s, e, -half, half, _asphalt);
    for (final side in const [-1.0, 1.0]) {
      scene.stripe(
        _at(s, side * Highway.roadEdge),
        _at(e, side * Highway.roadEdge),
        0.18,
        _white,
      );
      if (far) continue;
      scene
        ..stripe(
          _at(s, side * Highway.median),
          _at(e, side * Highway.median),
          0.15,
          _white,
        )
        ..stripe(
          _at(s, side * Highway.laneLine),
          _at(s + 4, side * Highway.laneLine),
          0.16,
          _white,
        );
    }
  }

  static bool _open(double s) {
    final along = Highway.gap(Highway.depotNear(s).at, s).abs();
    return along < Depot.half;
  }

  /// Dải phân cách và hộ lan, vẽ từng đoạn theo khoảng cách.
  static void _rails(Scene scene, double s) {
    final e = s + _chunk;
    void wall(double right, double low, double high, int color) {
      final a = _at(s, right), b = _at(e, right);
      final mid = (a + b) / 2;
      scene.object(scene.distanceTo(mid), () {
        scene.face(
          [
            V3.ground(a, low),
            V3.ground(b, low),
            V3.ground(b, high),
            V3.ground(a, high),
          ],
          color,
          cull: false,
        );
      });
    }

    final bridge = Highway.river(s + 5);
    // Dải phân cách bê tông: hai mặt bên và mặt trên.
    final mid = _at(s + 5, 0);
    scene.object(scene.distanceTo(mid), () {
      for (final side in const [-0.35, 0.35]) {
        final a = _at(s, side), b = _at(e, side);
        final points = [
          V3.ground(a),
          V3.ground(b),
          V3.ground(b, 0.75),
          V3.ground(a, 0.75),
        ];
        scene.face(side > 0 ? points : points.reversed.toList(), 0xFFB9B8B2);
      }
      scene.face(
        [
          V3.ground(_at(s, 0.35), 0.75),
          V3.ground(_at(e, 0.35), 0.75),
          V3.ground(_at(e, -0.35), 0.75),
          V3.ground(_at(s, -0.35), 0.75),
        ],
        0xFFD8D7D0,
        cull: false,
      );
    });
    for (final side in const [-1.0, 1.0]) {
      if (side > 0 && _open(s + 5)) continue;
      const right = Highway.half + 0.4;
      if (bridge) {
        wall(side * right, 0, 0.55, 0xFFC3C2BB);
        wall(side * right, 0.8, 0.95, 0xFF8FA0AA);
      } else if (!Highway.town(s)) {
        wall(side * right, 0.4, 0.72, 0xFFAEB4B9);
      }
    }
  }

  static void _yard(Scene scene, Depot depot, HaulSession session, bool goal) {
    const h = Depot.half;
    for (var x = -h; x < h; x += 10) {
      final s = depot.at + x;
      _quad(scene, s, s + 10, Highway.half, Depot.depth + 2, _concrete);
    }
    for (var x = -Depot.hedge; x < Depot.hedge; x += 14) {
      final s = depot.at + x;
      _quad(scene, s, s + 14, Highway.half + 0.2, Depot.hedgeDepth, _grass);
    }
    for (final right in const [20.0, Depot.bay, 36.0]) {
      final target = goal && right == Depot.bay;
      final color = target ? 0xFFF9C531 : _white;
      const l = Depot.bayHalfLength, w = Depot.bayHalfWidth;
      if (target && scene.recorder == null) {
        final pulse = 0x44 + (0x22 * sin(session.time * 4)).round();
        _quad(
          scene,
          depot.at - l,
          depot.at + l,
          right - w,
          right + w,
          pulse << 24 | 0xF9C531,
        );
      }
      for (final side in [right - w, right + w]) {
        scene.stripe(
          _at(depot.at - l, side),
          _at(depot.at + l, side),
          target ? 0.3 : 0.15,
          color,
        );
      }
      for (final end in const [-l, l]) {
        scene.stripe(
          _at(depot.at + end, right - w),
          _at(depot.at + end, right + w),
          target ? 0.3 : 0.15,
          color,
        );
      }
    }
    if (goal) {
      // Mũi tên trên lối vào.
      for (final (x, r) in const [
        (-66.0, 12.5),
        (-52.0, 18.0),
        (-38.0, 24.0),
      ]) {
        final a = _at(depot.at + x, r);
        final d = unit(Highway.heading(depot.at + x) - 0.42);
        final n = leftOf(d);
        scene.ground([a + d * 3, a + n * 1.5 - d, a - n * 1.5 - d], 0xFFF9C531);
      }
    }
  }

  static void _traffic(Scene scene, Traffic v, Offset at) {
    switch (v.kind) {
      case TrafficKind.bike:
        paintMotorbike(scene, at, v.heading, _shirts[v.style]);
      case TrafficKind.car:
        _cars[v.style].paint(
          scene,
          at - unit(v.heading) * 1.3,
          v.heading,
          braking: v.speed < v.cruise * 0.5,
        );
      case TrafficKind.lorry:
        _lorries[v.style].paint(
          scene,
          at,
          v.heading,
          shadow: const Rect.fromLTRB(-4.1, -1.4, 4.1, 1.3),
        );
    }
  }

  static List<Face> _tailLamps(Truck truck, bool blink) {
    final result = <Face>[];
    for (final side in const [-1.0, 1.0]) {
      final signal =
          truck.hazard ||
          truck.signal == (side > 0 ? Signal.left : Signal.right);
      void lamp(double a, double b, int color) => result.add(
        panelX(
          -Truck.trailerRear - 0.09,
          min(side * a, side * b),
          max(side * a, side * b),
          0.65,
          0.85,
          color,
          front: false,
        ),
      );
      if (truck.brake > 0.05) lamp(0.75, 1.0, 0xFFFF2B1C);
      if (blink && signal) {
        lamp(1.0, 1.15, 0xFFFFA51F);
        result.add(panelY(side * 1.27, -0.3, 0.1, 1.2, 1.4, 0xFFFFA51F));
      }
    }
    return result;
  }

  static void _player(Scene scene, HaulSession session, {required bool cab}) {
    final truck = session.truck;
    final blink = session.time % 0.8 < 0.45;
    final pin = truck.local(Truck.hitch, 0);
    final middle = truck.trailerLocal(4.4, 0);
    // Trong gương, thùng xe nằm sát máy quay nên luôn vẽ sau cùng.
    scene.object(cab ? 0 : scene.distanceTo(middle), () {
      trailer(session.job.cargo).paint(
        scene,
        pin,
        truck.trailerHeading,
        shadow: const Rect.fromLTRB(-10.6, -1.5, 1.4, 1.4),
        lamps: _tailLamps(truck, blink),
      );
    });
    if (cab) return;
    scene.object(
      scene.distanceTo(truck.local(3.8, 0)),
      () => tractor.paint(
        scene,
        truck.position,
        truck.heading,
        shadow: const Rect.fromLTRB(-1, -1.5, 5.3, 1.4),
      ),
    );
  }

  static final Path _mapRoad = () {
    final path = Path();
    for (var s = 0.0; s < Highway.length; s += 20) {
      final p = _at(s, 0);
      s == 0 ? path.moveTo(p.dx, -p.dy) : path.lineTo(p.dx, -p.dy);
    }
    return path..close();
  }();

  static void paintMap(Canvas canvas, Size size, HaulSession session) {
    final scale = size.height > 200 ? 0.34 : 0.2;
    paintMapFrame(canvas, size, session.truck, scale, () {
      Paint line(double width, int color) => Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width / scale
        ..color = Color(color);
      for (final r in Highway.rivers) {
        final a = _at(r, -260), b = _at(r, 260);
        canvas.drawLine(
          Offset(a.dx, -a.dy),
          Offset(b.dx, -b.dy),
          line(Highway.riverHalf * 2 * scale, 0xFF24506B),
        );
      }
      canvas.drawPath(_mapRoad, line(9, 0xFF4C8FA8));
      final left = max(0.0, session.remaining);
      final route = Path();
      for (var d = 0.0; ; d += 25) {
        final p = _at(session.s + min(d, left), 0);
        d == 0 ? route.moveTo(p.dx, -p.dy) : route.lineTo(p.dx, -p.dy);
        if (d >= left) break;
      }
      canvas.drawPath(route, line(5, 0xFF5BE0FF));
      for (final v in session.traffic) {
        final p = v.position;
        canvas.drawCircle(
          Offset(p.dx, -p.dy),
          2.2 / scale,
          Paint()..color = const Color(0xFFD7DEE8),
        );
      }
      for (final depot in Highway.depots) {
        final p = _at(depot.at, 30);
        final at = Offset(p.dx, -p.dy);
        final goal = depot == session.job.goal;
        canvas
          ..drawCircle(at, 9 / scale, Paint()..color = const Color(0xFFFFFFFF))
          ..drawCircle(
            at,
            7 / scale,
            Paint()..color = Color(goal ? 0xFFE8483B : 0xFF0B57A4),
          );
        label(
          canvas,
          depot.name,
          at + Offset(0, 18 / scale),
          13 / scale,
          const Color(0xFFFFFFFF),
        );
      }
    });
  }
}
