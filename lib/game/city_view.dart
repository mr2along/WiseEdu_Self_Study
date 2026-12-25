import 'dart:math';
import 'dart:ui';

import 'city_session.dart';
import 'course_view.dart' show paintMapFrame, paintPlayer;
import 'geometry.dart';
import 'models.dart';
import 'scene.dart';

const _road = 0xFF8D8C86;
const _walk = 0xFFB9B6AC;
const _lawn = 0xFF7C9C58;
const _white = 0xFFF5F5F1;
const _yellow = 0xFFEBC23C;

class _Prop {
  const _Prop(this.at, this.radius, this.paint);

  final Offset at;
  final double radius;
  final void Function(Scene scene) paint;
}

/// Hình ảnh và bản đồ khu phố: đường bê tông, hàng cọ, nhà ống.
abstract final class CityView {
  static final _cars = [
    for (final color in const [0xFFE4E6E8, 0xFF8E1F22, 0xFF2D4A6E, 0xFF3A3D41])
      CarModel(body: color, roof: color),
  ];
  static const _shirts = [0xFF2F6DB2, 0xFFC94F3D, 0xFF3F8F5B, 0xFFD9A441];

  static final List<_Prop> _props = _build();

  static List<_Prop> _build() {
    final random = Random(3);
    final props = <_Prop>[];
    const pitch = City.pitch;
    const last = City.count - 1;

    // Nhà xếp dọc bốn cạnh của từng ô phố.
    for (var i = 0; i < last; i++) {
      for (var j = 0; j < last; j++) {
        final x1 = City.columns[i].at + City.columns[i].half + City.sidewalk;
        final x2 =
            City.columns[i + 1].at - City.columns[i + 1].half - City.sidewalk;
        final y1 = City.rows[j].at + City.rows[j].half + City.sidewalk;
        final y2 = City.rows[j + 1].at - City.rows[j + 1].half - City.sidewalk;
        _houses(props, random, Rect.fromLTRB(x1 + 1, y1 + 1, x2 - 1, y2 - 1));
      }
    }

    void alongRoad(Road road, bool vertical) {
      Offset at(double across, double along) => vertical
          ? Offset(road.at + across, along)
          : Offset(along, road.at + across);
      Offset arm(double v) => vertical ? Offset(v, 0) : Offset(0, v);
      for (var s = 0; s < last; s++) {
        for (var k = 0; k < 6; k++) {
          final along = s * pitch + 18 + k * 12.8;
          final middle = k == 2 || k == 3;
          if (road.divided) {
            if (k.isEven) {
              final p = at(0, along);
              props.add(_Prop(p, 2, (c) => paintBush(c, p, 1.9)));
            } else if (k == 1 || k == 5) {
              final p = at(0, along);
              final a = arm(2.4);
              props.add(_Prop(p, 3, (c) => paintPole(c, p, a, 8)));
            }
          }
          for (final side in const [-1.0, 1.0]) {
            final p = at(side * (road.half + 1.7), along + 5);
            final seed = random.nextInt(100);
            if (road.divided) {
              props.add(_Prop(p, 4, (c) => paintPalm(c, p, 4.6, seed)));
            } else if (k.isOdd && !middle) {
              final h = 5 + random.nextDouble() * 2;
              props.add(_Prop(p, 3, (c) => paintTree(c, p, h)));
            } else if (k == 0 && side > 0) {
              final a = arm(-2);
              props.add(_Prop(p, 3, (c) => paintPole(c, p, a, 7.5)));
            }
          }
        }
        // Biển tốc độ bên phải mỗi chiều.
        for (final dir in const [-1.0, 1.0]) {
          final along = s * pitch + (dir > 0 ? 16 : pitch - 16);
          final side = vertical ? dir : -dir;
          final p = at(side * (road.half + 0.8), along);
          final limit = road.limit;
          props.add(
            _Prop(p, 1, (c) {
              final d = vertical ? Offset(0, dir) : Offset(dir, 0);
              // Chỉ hiện với người đi đúng chiều của biển.
              if (c.recorder != null || dot(unit(c.camera.yaw), d) > 0) {
                paintSpeedSign(c, p, limit, d);
              }
            }),
          );
        }
      }
    }

    for (final road in City.columns) {
      alongRoad(road, true);
    }
    for (final road in City.rows) {
      alongRoad(road, false);
    }

    // Vành đai cây quanh khu phố.
    for (var k = 0; k < 160; k++) {
      final t = random.nextDouble() * (City.size + 60) - 30;
      final out = 14 + random.nextDouble() * 22;
      final p = switch (k % 4) {
        0 => Offset(t, -out),
        1 => Offset(t, City.size + out),
        2 => Offset(-out, t),
        _ => Offset(City.size + out, t),
      };
      final h = 5 + random.nextDouble() * 4;
      props.add(_Prop(p, 3, (c) => paintTree(c, p, h)));
    }
    return props;
  }

  static const _walls = [
    0xFFE9DCC3,
    0xFFD9E3E6,
    0xFFE6C9A8,
    0xFFCFDDC9,
    0xFFEDE6DA,
    0xFFD7B9A6,
    0xFFBFD3E0,
  ];

  static void _houses(List<_Prop> props, Random random, Rect block) {
    void add(Rect r, Offset facing) {
      final floors = 1 + random.nextInt(4);
      final height = floors * 3.4 + 0.6;
      final wall = _walls[random.nextInt(_walls.length)];
      final style = random.nextInt(4);
      final faces = _house(r, facing, floors, height, wall, style);
      props.add(
        _Prop(r.center, r.longestSide / 2, (scene) {
          if (scene.recorder case final recorder?) {
            final across = facing.dx != 0;
            return recorder.prop('house', [
              r.center.dx,
              r.center.dy,
              facing.direction,
              across ? r.height : r.width,
              across ? r.width : r.height,
              floors,
              wall & 0xFFFFFF,
              style,
            ]);
          }
          scene.faces(faces);
        }),
      );
    }

    const depth = 11.0;
    double width() => 5.5 + random.nextDouble() * 3;
    for (var x = block.left; x < block.right - 5;) {
      final w = min(width(), block.right - x);
      add(Rect.fromLTWH(x, block.top, w - 0.25, depth), const Offset(0, -1));
      add(
        Rect.fromLTWH(x, block.bottom - depth, w - 0.25, depth),
        const Offset(0, 1),
      );
      x += w;
    }
    for (var y = block.top + depth + 1; y < block.bottom - depth - 5;) {
      final w = min(width(), block.bottom - depth - y);
      add(Rect.fromLTWH(block.left, y, depth, w - 0.25), const Offset(-1, 0));
      add(
        Rect.fromLTWH(block.right - depth, y, depth, w - 0.25),
        const Offset(1, 0),
      );
      y += w;
    }
  }

  static List<Face> _house(
    Rect r,
    Offset facing,
    int floors,
    double height,
    int wall,
    int style,
  ) {
    final faces = box(
      r.left,
      r.top,
      0,
      r.right,
      r.bottom,
      height,
      wall,
      top: 0xFFA9685A,
    );
    // Mặt tiền: gốc ở góc trái khi nhìn từ ngoài đường vào.
    final right = leftOf(facing);
    final along = right.dx.abs() > 0.5 ? r.width : r.height;
    final front =
        r.center +
        facing * ((facing.dx.abs() > 0.5 ? r.width : r.height) / 2 + 0.04);
    void panel(double a, double b, double z1, double z2, int color) {
      final p = front + right * (a - 0.5) * along;
      final q = front + right * (b - 0.5) * along;
      faces.add(
        Face([
          V3.ground(p, z1),
          V3.ground(q, z1),
          V3.ground(q, z2),
          V3.ground(p, z2),
        ], color),
      );
    }

    const doors = [0xFF5B6B78, 0xFF7A4B36, 0xFF4F7A6A, 0xFF8C8F93];
    const signs = [0xFFB8322A, 0xFF1F5FA8, 0xFF2D7F53, 0xFFD98E1F];
    panel(0.1, 0.9, 0, 2.5, doors[style]);
    panel(0.05, 0.95, 2.7, 3.4, signs[style]);
    for (var f = 1; f < floors; f++) {
      final z = f * 3.4 + 0.9;
      panel(0.12, 0.46, z, z + 1.6, 0xFF4B6476);
      panel(0.54, 0.88, z, z + 1.6, 0xFF4B6476);
      panel(0.05, 0.95, z - 0.75, z - 0.35, shade(wall, 0.72));
    }
    return faces;
  }

  static void paintWorld(Scene scene) {
    scene.sky(_lawn);
    _ground(scene);
    for (final prop in _props) {
      if (scene.visible(prop.at, prop.radius, 135)) {
        scene.object(scene.distanceTo(prop.at), () => prop.paint(scene));
      }
    }
    if (scene.recorder != null) scene.paintObjects();
  }

  static void paint(Scene scene, CitySession session, {bool cab = false}) {
    paintWorld(scene);
    _target(scene, session);
    for (final v in session.vehicles) {
      if (!scene.visible(v.position, 3)) continue;
      scene.object(scene.distanceTo(v.position), () {
        if (v.bike) {
          paintMotorbike(scene, v.position, v.heading, _shirts[v.style]);
        } else {
          _cars[v.style].paint(
            scene,
            v.position - unit(v.heading) * 1.3,
            v.heading,
            braking: v.speed < 1,
          );
        }
      });
    }
    for (final (i, w) in session.walkers.indexed) {
      if (!scene.visible(w.position, 1, 100)) continue;
      scene.object(
        scene.distanceTo(w.position),
        () => paintPerson(scene, w.position, _shirts[i % 4]),
      );
    }
    _lights(scene, session);
    final car = session.car;
    if (!cab) {
      scene.object(
        max(0, scene.distanceTo(car.center) - 1),
        () => paintPlayer(scene, car, session.time),
      );
    }
    scene.paintObjects();
  }

  static void _rect(Scene scene, Rect r, int color) =>
      scene.ground([r.topLeft, r.topRight, r.bottomRight, r.bottomLeft], color);

  static void _ground(Scene scene) {
    const last = City.count - 1;
    // Mỗi đường chia đoạn 10 m để loại phần khuất và mờ dần theo khoảng cách.
    void strips(
      Road road,
      bool vertical,
      void Function(Rect Function(double, double, double, double) r, double a)
      paint,
    ) {
      for (var a = -10.0; a < City.size + 10; a += 10) {
        final mid = vertical ? Offset(road.at, a + 5) : Offset(a + 5, road.at);
        if (!scene.visible(mid, 13)) continue;
        paint(
          (x1, x2, y1, y2) => vertical
              ? Rect.fromLTRB(road.at + x1, y1, road.at + x2, y2)
              : Rect.fromLTRB(y1, road.at + x1, y2, road.at + x2),
          a,
        );
      }
    }

    void each(void Function(Road road, bool vertical) f) {
      for (final road in City.columns) {
        f(road, true);
      }
      for (final road in City.rows) {
        f(road, false);
      }
    }

    each(
      (road, vertical) => strips(road, vertical, (r, a) {
        final w = road.half + City.sidewalk;
        _rect(scene, r(-w, w, a, a + 10), _walk);
      }),
    );
    each(
      (road, vertical) => strips(road, vertical, (r, a) {
        if (a < 0 && a + 10 <= 0 || a >= City.size) {
          final (s, e) = a < 0 ? (-4.5, 0.0) : (City.size, City.size + 4.5);
          _rect(scene, r(-road.half, road.half, s, e), _road);
        } else {
          _rect(scene, r(-road.half, road.half, a, a + 10), _road);
        }
      }),
    );
    each((road, vertical) {
      final crossings = vertical ? City.rows : City.columns;
      for (var s = 0; s < last; s++) {
        final from = crossings[s].at + City.stopOffset(crossings[s]);
        final to = crossings[s + 1].at - City.stopOffset(crossings[s + 1]);
        _lane(scene, road, vertical, from, to);
      }
      for (var n = 0; n <= last; n++) {
        final other = (road.at / City.pitch).round();
        final (i, j) = vertical ? (other, n) : (n, other);
        if (City.hasLight(i, j)) _junction(scene, road, crossings[n], vertical);
      }
    });
    for (final (vertical, index, segment) in City.crosswalks) {
      final road = vertical ? City.columns[index] : City.rows[index];
      _zebra(scene, road, vertical, (segment + 0.5) * City.pitch, 1.6);
    }
  }

  static Offset _point(Road road, bool vertical, double across, double along) =>
      vertical
      ? Offset(road.at + across, along)
      : Offset(along, road.at + across);

  static void _lane(
    Scene scene,
    Road road,
    bool vertical,
    double from,
    double to,
  ) {
    for (var a = from; a < to; a += 6) {
      final b = min(a + 6, to);
      final mid = _point(road, vertical, 0, (a + b) / 2);
      if (!scene.visible(mid, 8, 130)) continue;
      Offset at(double across, double along) =>
          _point(road, vertical, across, along);
      if (road.divided) {
        // Dải phân cách giữa có bó vỉa.
        const m = 1.0;
        scene
          ..ground([at(-m, a), at(m, a), at(m, b), at(-m, b)], 0xFFCFCBC0)
          ..ground([
            at(-m + 0.22, a),
            at(m - 0.22, a),
            at(m - 0.22, b),
            at(-m + 0.22, b),
          ], _lawn);
        for (final side in const [-4.8, 4.8]) {
          scene.stripe(at(side, a), at(side, min(a + 2.5, b)), 0.12, _white);
        }
      } else {
        scene.stripe(at(0, a), at(0, min(a + 2.5, b)), 0.14, _yellow);
      }
      for (final side in const [-1, 1]) {
        final edge = side * (road.half + 0.1);
        scene.stripe(at(edge, a), at(edge, b), 0.25, 0xFFDAD7CD);
      }
    }
  }

  static void _zebra(
    Scene scene,
    Road road,
    bool vertical,
    double along,
    double half,
  ) {
    if (!scene.visible(_point(road, vertical, 0, along), 8, 100)) return;
    for (var x = -road.half + 0.3; x + 0.5 < road.half; x += 1.0) {
      scene.stripe(
        _point(road, vertical, x + 0.25, along - half),
        _point(road, vertical, x + 0.25, along + half),
        0.5,
        _white,
      );
    }
  }

  static void _junction(Scene scene, Road road, Road crossing, bool vertical) {
    for (final side in const [-1.0, 1.0]) {
      final line = crossing.at + side * City.stopOffset(crossing);
      if (!scene.visible(_point(road, vertical, 0, line), 8, 110)) continue;
      _zebra(
        scene,
        road,
        vertical,
        crossing.at + side * (crossing.half + 2.4),
        1.3,
      );
      // Vạch dừng nằm trên phần đường đi vào nút.
      final sign = vertical ? -side : side;
      scene.stripe(
        _point(road, vertical, sign * road.median, line - side * 0.2),
        _point(road, vertical, sign * road.half, line - side * 0.2),
        0.4,
        _white,
      );
    }
  }

  /// Chân cột đèn cho xe chạy theo hướng [d], bên phải trước nút giao.
  static Offset lightPost(Offset center, Offset d, Road road, Road crossing) =>
      center - d * (crossing.half + 1) - leftOf(d) * (road.half + 0.9);

  static void _lights(Scene scene, CitySession session) {
    for (var i = 1; i < City.count - 1; i++) {
      for (var j = 1; j < City.count - 1; j++) {
        final column = City.columns[i], row = City.rows[j];
        final center = Offset(column.at, row.at);
        if (!scene.visible(center, 16, 140)) continue;
        for (final d in const [
          Offset(0, 1),
          Offset(0, -1),
          Offset(1, 0),
          Offset(-1, 0),
        ]) {
          // Chỉ vẽ đèn quay mặt về phía người lái.
          if (dot(unit(scene.camera.yaw), d) < 0.35) continue;
          final vertical = d.dy != 0;
          final road = vertical ? column : row;
          final crossing = vertical ? row : column;
          final at = lightPost(center, d, road, crossing);
          final lamp = City.lamp(session.time, vertical: vertical);
          scene.object(
            scene.distanceTo(at),
            () => paintTrafficLight(scene, V3.ground(at), lamp.index),
          );
        }
      }
    }
  }

  static void _target(Scene scene, CitySession session) {
    final at = session.target;
    if (!scene.visible(at, 3)) return;
    final pulse = 2.2 + 0.4 * sin(session.time * 4);
    scene.ground([
      for (var i = 0; i < 16; i++) at + unit(i * pi / 8) * pulse,
    ], 0x99E8483B);
    scene.object(scene.distanceTo(at), () {
      scene.faces(
        box(
          at.dx - 0.12,
          at.dy - 0.12,
          0,
          at.dx + 0.12,
          at.dy + 0.12,
          5,
          0xFFE8483B,
        ),
      );
      scene.sprite(V3.ground(at, 5), (c) {
        c.drawCircle(
          const Offset(0, -0.7),
          0.9,
          Paint()..color = const Color(0xFFE8483B),
        );
        label(
          c,
          '${session.reached + 1}',
          const Offset(0, -0.7),
          1.1,
          const Color(0xFFFFFFFF),
        );
      });
    });
  }

  static void paintMap(Canvas canvas, Size size, CitySession session) {
    const scale = 1.15;
    paintMapFrame(canvas, size, session.car, scale, () {
      const last = City.count - 1;
      final block = Paint()..color = const Color(0xFF203C6A);
      for (var i = 0; i < last; i++) {
        for (var j = 0; j < last; j++) {
          canvas.drawRect(
            Rect.fromLTRB(
              City.columns[i].at + 14,
              -(City.rows[j + 1].at - 14),
              City.columns[i + 1].at - 14,
              -(City.rows[j].at + 14),
            ),
            block,
          );
        }
      }
      final road = Paint()..color = const Color(0xFF4C8FA8);
      for (final r in City.columns) {
        canvas.drawRect(
          Rect.fromLTRB(r.at - r.half, -City.size - 4, r.at + r.half, 4),
          road,
        );
      }
      for (final r in City.rows) {
        canvas.drawRect(
          Rect.fromLTRB(-4, -r.at - r.half, City.size + 4, -r.at + r.half),
          road,
        );
      }
      final route = Path();
      for (final (i, p) in session.route.indexed) {
        i == 0 ? route.moveTo(p.dx, -p.dy) : route.lineTo(p.dx, -p.dy);
      }
      canvas.drawPath(
        route,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF5BE0FF),
      );
      for (final v in session.vehicles) {
        canvas.drawCircle(
          Offset(v.position.dx, -v.position.dy),
          v.bike ? 1.4 : 2.2,
          Paint()..color = const Color(0xFFD7DEE8),
        );
      }
      final t = Offset(session.target.dx, -session.target.dy);
      canvas
        ..drawCircle(t, 8, Paint()..color = const Color(0xFFFFFFFF))
        ..drawCircle(t, 6.5, Paint()..color = const Color(0xFFE8483B));
    });
  }
}
