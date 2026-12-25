import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'geometry.dart';
import 'world_recorder.dart';

class V3 {
  const V3(this.x, this.y, this.z);
  V3.ground(Offset p, [this.z = 0]) : x = p.dx, y = p.dy;

  final double x, y, z;
}

/// Mặt phẳng lồi. Đỉnh xếp ngược chiều kim đồng hồ khi nhìn từ phía ngoài.
class Face {
  const Face(this.points, this.color);

  final List<V3> points;
  final int color;
}

/// Nhân độ sáng của màu ARGB.
int shade(int color, double k) {
  int f(int shift) =>
      ((((color >> shift) & 0xFF) * k).round().clamp(0, 255)) << shift;
  return (color & 0xFF000000) | f(16) | f(8) | f(0);
}

class Camera {
  const Camera({
    required this.x,
    required this.y,
    required this.z,
    required this.yaw,
    required this.pitch,
    this.zoom = 1,
  });

  final double x, y, z, yaw;

  /// Góc cúi xuống, dương là nhìn xuống đất.
  final double pitch;
  final double zoom;
}

/// Bộ dựng hình 3D nhỏ gọn chạy trên [Canvas].
///
/// Không có bộ đệm chiều sâu: mặt đất vẽ trước theo thứ tự gọi, vật thể xếp
/// từ xa đến gần. Đủ cho cảnh khối đơn giản và không cần thêm thư viện.
class Scene {
  Scene(
    this.canvas,
    this.size,
    this.camera, {
    this.fogStart = 55,
    this.fogEnd = 175,
    this.recorder,
  }) : _cy = cos(camera.yaw),
       _sy = sin(camera.yaw),
       _cp = cos(camera.pitch),
       _sp = sin(camera.pitch),
       focal = size.longestSide * 0.62 * camera.zoom;

  static const _near = 0.25;
  static const fog = 0xFFC9DCE8;

  /// Vật nhạt dần vào chân trời giữa hai khoảng cách này.
  final double fogStart;
  final double fogEnd;
  double get viewDistance => fogEnd - 5;

  /// Khác null khi đang ghi cảnh tĩnh thay vì vẽ.
  final WorldRecorder? recorder;

  final Canvas canvas;
  final Size size;
  final Camera camera;
  final double focal;
  final double _cy, _sy, _cp, _sp;
  final List<(double, void Function())> _objects = [];

  Float32List _xy = Float32List(4096);
  Int32List _colors = Int32List(2048);
  int _count = 0;

  // Đỉnh của đa giác đang xử lý, trong hệ máy quay: x phải, y lên, z tới.
  final List<double> _in = [];
  final List<double> _out = [];

  void _toCamera(V3 p) {
    final dx = p.x - camera.x, dy = p.y - camera.y, dz = p.z - camera.z;
    final f = dx * _cy + dy * _sy;
    _in
      ..add(dx * _sy - dy * _cy)
      ..add(f * _sp + dz * _cp)
      ..add(f * _cp - dz * _sp);
  }

  double distanceTo(Offset p) => recorder != null
      ? 0
      : sqrt(pow(p.dx - camera.x, 2) + pow(p.dy - camera.y, 2));

  /// Vật tròn bán kính [radius] có thể nằm trong khung hình hay không.
  bool visible(Offset p, double radius, [double? maxDistance]) {
    if (recorder != null) return true;
    final reach = maxDistance ?? viewDistance;
    final dx = p.dx - camera.x, dy = p.dy - camera.y;
    if (dx * dx + dy * dy > reach * reach) return false;
    if (_sp > 0.8) return true;
    final f = dx * _cy + dy * _sy;
    if (f < -radius - 2) return false;
    final side = (dx * _sy - dy * _cy).abs();
    return side < (f + 6) * size.width / 2 / focal * 1.25 + radius + 3;
  }

  double get horizon => size.height / 2 - focal * tan(camera.pitch);

  void sky(int ground) {
    if (recorder != null) return;
    final horizon = this.horizon;
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = Color(ground));
    if (horizon <= 0 || _sp > 0.8) return;
    canvas.drawRect(
      Rect.fromLTRB(0, 0, size.width, horizon),
      Paint()
        ..shader = Gradient.linear(
          Offset(0, horizon - size.height * 0.5),
          Offset(0, horizon),
          const [Color(0xFF6FB1E3), Color(fog)],
        ),
    );
    // Dải mờ che đường nối giữa đất và trời.
    canvas.drawRect(
      Rect.fromLTRB(0, horizon, size.width, horizon + size.height * 0.06),
      Paint()
        ..shader = Gradient.linear(
          Offset(0, horizon),
          Offset(0, horizon + size.height * 0.06),
          const [Color(fog), Color(0x00C9DCE8)],
        ),
    );
  }

  /// Vẽ đa giác lồi. [cull] bỏ mặt quay lưng về máy quay.
  void face(List<V3> points, int color, {bool cull = true}) {
    if (recorder case final recorder?) return recorder.face(points, color);
    _in.clear();
    for (final p in points) {
      _toCamera(p);
    }
    _out.clear();
    final n = points.length;
    for (var i = 0; i < n; i++) {
      final a = i * 3, b = ((i + 1) % n) * 3;
      final za = _in[a + 2], zb = _in[b + 2];
      if (za > _near) _project(_in[a], _in[a + 1], za);
      if ((za > _near) != (zb > _near)) {
        final t = (_near - za) / (zb - za);
        _project(
          _in[a] + (_in[b] - _in[a]) * t,
          _in[a + 1] + (_in[b + 1] - _in[a + 1]) * t,
          _near,
        );
      }
    }
    final m = _out.length ~/ 3;
    if (m < 3) return;
    if (cull) {
      var area = 0.0;
      for (var i = 0; i < m; i++) {
        final a = i * 3, b = ((i + 1) % m) * 3;
        area += _out[a] * _out[b + 1] - _out[b] * _out[a + 1];
      }
      // Trục y màn hình hướng xuống nên mặt trước có diện tích âm.
      if (area >= 0) return;
    }
    for (var i = 1; i < m - 1; i++) {
      _vertex(0, color);
      _vertex(i, color);
      _vertex(i + 1, color);
    }
  }

  void _project(double x, double y, double z) => _out
    ..add(size.width / 2 + x * focal / z)
    ..add(size.height / 2 - y * focal / z)
    ..add(z);

  void _vertex(int i, int color) {
    if (_count == _colors.length) {
      _xy = Float32List(_xy.length * 2)..setAll(0, _xy);
      _colors = Int32List(_colors.length * 2)..setAll(0, _colors);
    }
    _xy[_count * 2] = _out[i * 3];
    _xy[_count * 2 + 1] = _out[i * 3 + 1];
    _colors[_count++] = _fogged(color, _out[i * 3 + 2]);
  }

  int _fogged(int color, double depth) {
    if (depth <= fogStart) return color;
    final t = min(1.0, (depth - fogStart) / (fogEnd - fogStart));
    int mix(int shift) {
      final a = (color >> shift) & 0xFF, b = (fog >> shift) & 0xFF;
      return (a + (b - a) * t).round() << shift;
    }

    return (color & 0xFF000000) | mix(16) | mix(8) | mix(0);
  }

  void faces(Iterable<Face> list) {
    for (final f in list) {
      face(f.points, f.color);
    }
  }

  /// Đa giác lồi nằm trên mặt đất.
  void ground(List<Offset> points, int color, [double z = 0]) =>
      face([for (final p in points) V3.ground(p, z)], color, cull: false);

  /// Vạch kẻ thẳng rộng [width].
  void stripe(Offset a, Offset b, double width, int color, [double z = 0]) {
    final n = leftOf((b - a) / (b - a).distance) * (width / 2);
    ground([a + n, a - n, b - n, b + n], color, z);
  }

  /// Vật thể vẽ sau mặt đất, xa trước gần sau.
  void object(double distance, void Function() draw) =>
      _objects.add((distance, draw));

  /// Hình phẳng luôn quay về máy quay, đơn vị vẽ là mét, y hướng xuống.
  void sprite(V3 at, void Function(Canvas canvas) draw) {
    if (recorder != null) return;
    _in.clear();
    _toCamera(at);
    final z = _in[2];
    if (z < 1) return;
    flush();
    final scale = focal / z;
    canvas
      ..save()
      ..translate(
        size.width / 2 + _in[0] * scale,
        size.height / 2 - _in[1] * scale,
      )
      ..scale(scale);
    draw(canvas);
    canvas.restore();
  }

  void paintObjects() {
    _objects.sort((a, b) => b.$1.compareTo(a.$1));
    for (final (_, draw) in _objects) {
      draw();
    }
    _objects.clear();
    flush();
  }

  void flush() {
    if (_count == 0) return;
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_xy, 0, _count * 2),
      colors: Int32List.sublistView(_colors, 0, _count),
    );
    canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
    _count = 0;
  }
}
