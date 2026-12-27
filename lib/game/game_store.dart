import 'package:shared_preferences/shared_preferences.dart';

import 'car.dart';
import 'mirrors.dart';

/// Lựa chọn và thành tích của phần lái xe, lưu trên máy.
class GameStore {
  GameStore(this._prefs);

  static Future<GameStore> open() async =>
      GameStore(await SharedPreferences.getInstance());

  static const _kTransmission = 'game_transmission';
  static const _kBest = 'game_course_best';
  static const _kCity = 'game_city_best';
  static const _kLessons = 'game_lessons_done';
  static const _kHaulMoney = 'game_haul_money';
  static const _kHaulTrips = 'game_haul_trips';
  static const _kHaulCity = 'game_haul_city';
  static const _kSound = 'game_sound';
  // Khóa cũ `game_realistic` bị bản 1.2.0 tắt oan trên máy đủ sức, nên bỏ.
  static const _kRealistic = 'game_realistic_2';
  static const _kHybrid = 'game_real_hybrid';
  static const _kReport = 'game_real_report';
  static const _kMirrors = 'game_mirrors';

  final SharedPreferences _prefs;

  Transmission get transmission =>
      Transmission.values.asNameMap()[_prefs.getString(_kTransmission)] ??
      Transmission.automatic;
  set transmission(Transmission value) =>
      _prefs.setString(_kTransmission, value.name);

  bool get sound => _prefs.getBool(_kSound) ?? true;
  set sound(bool value) => _prefs.setBool(_kSound, value);

  /// Dựng cảnh chân thật, hay dùng bản vẽ nhẹ cho máy yếu.
  bool get realistic => _prefs.getBool(_kRealistic) ?? true;
  set realistic(bool value) => _prefs.setBool(_kRealistic, value);

  /// Cách ghép WebView vào màn hình. Máy nào chậm với cách này thì thử cách kia.
  bool get realHybrid => _prefs.getBool(_kHybrid) ?? true;
  set realHybrid(bool value) => _prefs.setBool(_kHybrid, value);

  /// Số đo của lần dựng cảnh chân thật gần nhất, để biết vì sao máy chậm.
  String? get realReport => _prefs.getString(_kReport);
  set realReport(String? value) => value == null
      ? _prefs.remove(_kReport)
      : _prefs.setString(_kReport, value);

  Mirrors get mirrors => Mirrors.decode(_prefs.getString(_kMirrors));
  set mirrors(Mirrors value) => _prefs.setString(_kMirrors, value.encode());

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

  /// Tiền công trong game, nghìn đồng.
  int get haulMoney => _prefs.getInt(_kHaulMoney) ?? 0;
  int get haulTrips => _prefs.getInt(_kHaulTrips) ?? 0;

  /// Kho nơi xe tải đang đỗ.
  int get haulCity => _prefs.getInt(_kHaulCity) ?? 0;

  void recordHaul({required int city, required int earned}) {
    _prefs
      ..setInt(_kHaulMoney, haulMoney + earned)
      ..setInt(_kHaulTrips, haulTrips + 1)
      ..setInt(_kHaulCity, city);
  }

  void recordLesson(int number) => _prefs.setStringList(_kLessons, [
    for (final n in {...lessonsDone, number}) '$n',
  ]);
}
