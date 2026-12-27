import 'dart:convert';

enum Mirror {
  left('Trái'),
  center('Giữa'),
  right('Phải');

  const Mirror(this.label);

  final String label;
}

/// Góc người lái đã chỉnh cho từng gương, tính từ vị trí chuẩn, bằng radian.
class Mirrors {
  const Mirrors([this._angles = const {}]);

  /// Dữ liệu lưu hỏng thì về vị trí chuẩn.
  factory Mirrors.decode(String? text) {
    if (text == null) return const Mirrors();
    try {
      final map = jsonDecode(text) as Map<String, dynamic>;
      return Mirrors({
        for (final m in Mirror.values)
          if (map[m.name] case [final num turn, final num tip])
            m: (turn.toDouble(), tip.toDouble()),
      });
    } catch (_) {
      return const Mirrors();
    }
  }

  static const maxTurn = 0.3;
  static const maxTip = 0.16;

  final Map<Mirror, (double, double)> _angles;

  /// Góc xoay sang phải và góc ngửa lên.
  (double turn, double tip) of(Mirror mirror) => _angles[mirror] ?? (0, 0);

  Mirrors nudge(Mirror mirror, double turn, double tip) {
    final (a, b) = of(mirror);
    return Mirrors({
      ..._angles,
      mirror: (
        (a + turn).clamp(-maxTurn, maxTurn),
        (b + tip).clamp(-maxTip, maxTip),
      ),
    });
  }

  Mirrors reset(Mirror mirror) => Mirrors({..._angles}..remove(mirror));

  String encode() => jsonEncode({
    for (final MapEntry(:key, value: (turn, tip)) in _angles.entries)
      key.name: [turn, tip],
  });
}
