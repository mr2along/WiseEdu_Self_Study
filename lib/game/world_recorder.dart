import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'geometry.dart';
import 'scene.dart';
import 'session.dart';

/// Ghi lại cảnh tĩnh thành dữ liệu để bộ dựng hình chân thật vẽ.
///
/// Khi [Scene.recorder] khác null, các hàm vẽ sẵn có không vẽ mà gọi vào đây,
/// nên hai kiểu đồ họa luôn dùng chung một sân, một khu phố, một quốc lộ.
class WorldRecorder {
  /// Tam giác theo màu, xếp theo lần xuất hiện đầu tiên. Màu quyết định vật
  /// liệu, thứ tự quyết định lớp nào đè lên lớp nào.
  final Map<int, List<num>> _ground = {};
  final Map<int, List<num>> _solid = {};
  final Map<String, List<List<Object>>> _props = {};

  static num _round(double v) => (v * 100).round() / 100;

  void face(List<V3> points, int color) {
    if (points.length < 3) return;
    final flat = points.every((p) => p.z.abs() < 0.06);
    final out = (flat ? _ground : _solid).putIfAbsent(color, () => []);
    void add(V3 p) {
      out
        ..add(_round(p.x))
        ..add(_round(p.y));
      if (!flat) out.add(_round(p.z));
    }

    var order = points;
    if (flat) {
      // Mặt đất luôn ngửa lên trên.
      var area = 0.0;
      for (var i = 0; i < points.length; i++) {
        final a = points[i], b = points[(i + 1) % points.length];
        area += a.x * b.y - b.x * a.y;
      }
      if (area < 0) order = points.reversed.toList();
    }
    for (var i = 1; i < order.length - 1; i++) {
      add(order[0]);
      add(order[i]);
      add(order[i + 1]);
    }
  }

  /// Vật thể có mô hình riêng ở phía dựng hình.
  void prop(String kind, List<Object> values) => _props
      .putIfAbsent(kind, () => [])
      .add([for (final v in values) v is double ? _round(v) : v]);

  static String encode(DriveSession session) {
    final recorder = WorldRecorder();
    final canvas = Canvas(PictureRecorder());
    session.paintWorld(
      Scene(
        canvas,
        const Size(100, 100),
        Camera(
          x: session.car.position.dx,
          y: session.car.position.dy,
          z: 2,
          yaw: 0,
          pitch: 0,
        ),
        fogEnd: session.worldRadius,
        recorder: recorder,
      ),
    );
    List<Object> groups(Map<int, List<num>> from) => [
      for (final e in from.entries) {'c': e.key & 0xFFFFFF, 'p': e.value},
    ];
    return jsonEncode({
      'mode': session.worldName,
      'ground': groups(recorder._ground),
      'solid': groups(recorder._solid),
      'props': recorder._props,
    });
  }

  /// Hướng đầy đủ của biển đặt cạnh đường, quay mặt về phía xe chạy tới.
  static double facing(Offset travel) => wrapAngle(travel.direction + pi);
}
