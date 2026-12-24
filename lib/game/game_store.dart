import 'package:shared_preferences/shared_preferences.dart';

import 'car.dart';

/// Lựa chọn và thành tích của phần lái xe, lưu trên máy.
class GameStore {
  GameStore(this._prefs);

  static Future<GameStore> open() async =>
      GameStore(await SharedPreferences.getInstance());

  static const _kTransmission = 'game_transmission';
  static const _kBest = 'game_course_best';
  static const _kCity = 'game_city_best';
  static const _kLessons = 'game_lessons_done';
  static const _kSound = 'game_sound';

  final SharedPreferences _prefs;

  Transmission get transmission =>
      Transmission.values.asNameMap()[_prefs.getString(_kTransmission)] ??
      Transmission.automatic;
  set transmission(Transmission value) =>
      _prefs.setString(_kTransmission, value.name);

  bool get sound => _prefs.getBool(_kSound) ?? true;
  set sound(bool value) => _prefs.setBool(_kSound, value);

  /// Điểm cao nhất của lần thi đạt, null nếu chưa đạt lần nào.
  int? get courseBest => _prefs.getInt(_kBest);
  int? get cityBest => _prefs.getInt(_kCity);
  Set<int> get lessonsDone => {
    for (final n in _prefs.getStringList(_kLessons) ?? const <String>[])
      int.parse(n),
  };

  void recordCourse(int score) {
    if (score > (courseBest ?? 0)) _prefs.setInt(_kBest, score);
  }

  void recordCity(int score) {
    if (score > (cityBest ?? 0)) _prefs.setInt(_kCity, score);
  }

  void recordLesson(int number) => _prefs.setStringList(_kLessons, [
    for (final n in {...lessonsDone, number}) '$n',
  ]);
}
