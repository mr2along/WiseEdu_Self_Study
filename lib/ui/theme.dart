import 'package:material_ui/material_ui.dart';

/// Xanh biển chỉ dẫn làm màu chính; đỏ và xanh lá chỉ dùng cho sai và đúng.
ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF0B57A4),
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: const AppBarThemeData(centerTitle: false),
  );
}

extension AnswerColors on ColorScheme {
  Color get correct => brightness == Brightness.light
      ? const Color(0xFF1B7F3B)
      : const Color(0xFF7BD694);
}
