import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../exam/exam.dart';
import '../exam/exam_rules.dart';
import '../study/study_plan.dart';
import 'ambient.dart';
import 'models.dart';
import 'question_bank.dart';

class ExamRecord {
  const ExamRecord({
    required this.time,
    required this.license,
    required this.correct,
    required this.total,
    required this.passed,
  });

  factory ExamRecord.fromJson(Map<String, dynamic> json) => ExamRecord(
    time: DateTime.parse(json['time'] as String),
    license: LicenseClass.values.byName(json['license'] as String),
    correct: json['correct'] as int,
    total: json['total'] as int,
    passed: json['passed'] as bool,
  );

  final DateTime time;
  final LicenseClass license;
  final int correct;
  final int total;
  final bool passed;

  Map<String, dynamic> toJson() => {
    'time': time.toIso8601String(),
    'license': license.name,
    'correct': correct,
    'total': total,
    'passed': passed,
  };
}

/// Lựa chọn và tiến độ của người học, lưu ngay trên máy.
class AppState extends ChangeNotifier {
  AppState(this.bank, this._prefs, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now {
    final license = _prefs.getString(_kLicense);
    _license = LicenseClass.values.asNameMap()[license] ?? LicenseClass.a1;
    final date = _prefs.getString(_kExamDate);
    _examDate = date == null ? null : DateTime.tryParse(date);
    (jsonDecode(_prefs.getString(_kAnswers) ?? '{}') as Map<String, dynamic>)
        .forEach((id, ok) => _answers[int.parse(id)] = ok as bool);
    (jsonDecode(_prefs.getString(_kReviews) ?? '{}') as Map<String, dynamic>)
        .forEach(
          (id, r) => _reviews[int.parse(id)] = Review.fromJson(r as List),
        );
    (jsonDecode(_prefs.getString(_kStudied) ?? '{}') as Map<String, dynamic>)
        .forEach((id, s) => _studied[int.parse(id)] = (s as List).cast<int>());
    (jsonDecode(_prefs.getString(_kRecall) ?? '{}') as Map<String, dynamic>)
        .forEach((name, r) {
          final sound = AmbientSound.values.asNameMap()[name];
          final [correct, total] = (r as List).cast<int>();
          if (sound != null) _recall[sound] = Recall(correct, total);
        });
    _saved.addAll((_prefs.getStringList(_kSaved) ?? []).map(int.parse));
    _exams.addAll(
      (_prefs.getStringList(_kExams) ?? []).map(
        (e) => ExamRecord.fromJson(jsonDecode(e) as Map<String, dynamic>),
      ),
    );
  }

  static const _kLicense = 'license';
  static const _kExamDate = 'exam_date';
  static const _kAnswers = 'answers';
  static const _kReviews = 'reviews';
  static const _kSaved = 'saved';
  static const _kListened = 'listened';
  static const _kExams = 'exams';
  static const _kAmbient = 'ambient';
  static const _kAmbientVolume = 'ambient_volume';
  static const _kThetaVoice = 'theta_voice';
  static const _kStudied = 'studied';
  static const _kRecall = 'recall';
  static const _maxExams = 50;

  final QuestionBank bank;
  final SharedPreferences _prefs;
  final DateTime Function() _now;

  late LicenseClass _license;
  DateTime? _examDate;
  final Map<int, bool> _answers = {};
  final Map<int, Review> _reviews = {};
  final Set<int> _saved = {};

  /// Lần ôn gần nhất của từng câu: [ngày, vị trí của âm nền lúc đó].
  final Map<int, List<int>> _studied = {};
  final Map<AmbientSound, Recall> _recall = {};
  final List<ExamRecord> _exams = [];

  LicenseClass get license => _license;
  DateTime? get examDate => _examDate;

  /// Quy tắc theo ngày thi đã chọn, hoặc hôm nay nếu chưa chọn.
  ExamRules get rules => ExamRules.of(_license, _examDate ?? _now());
  bool get usesNewFormat => ExamRules.isNewFormat(_examDate ?? _now());

  List<Question> get questions => bank.forLicense(_license);
  List<Question> get critical =>
      questions.where((q) => q.isCritical(_license)).toList();
  List<Question> get wrong =>
      questions.where((q) => _answers[q.id] == false).toList();
  List<Question> get saved =>
      questions.where((q) => _saved.contains(q.id)).toList();
  List<ExamRecord> get exams => List.unmodifiable(_exams.reversed);

  /// Bài học hôm nay theo ngày thi và lịch ôn từng câu.
  StudyPlan get plan => StudyPlan.build(
    license: _license,
    questions: questions,
    reviewOf: (id) => _reviews[id],
    today: dayNumber(_now()),
    examDay: _examDate == null ? null : dayNumber(_examDate!),
  );

  /// Mọi câu của hạng đang chọn: câu sai trước, rồi câu chưa học.
  List<Question> get listeningQuestions {
    int rank(Question q) => switch (_answers[q.id]) {
      false => 0,
      null => 1,
      true => 2,
    };
    final list = questions;
    return [for (var r = 0; r < 3; r++) ...list.where((q) => rank(q) == r)];
  }

  /// Câu đang nghe dở lần trước, null nếu chưa nghe.
  int? get lastListened => _prefs.getInt(_kListened);
  set lastListened(int? id) =>
      id == null ? _prefs.remove(_kListened) : _prefs.setInt(_kListened, id);

  AmbientSound get ambient =>
      AmbientSound.values.asNameMap()[_prefs.getString(_kAmbient)] ??
      AmbientSound.off;
  set ambient(AmbientSound value) {
    _prefs.setString(_kAmbient, value.name);
    notifyListeners();
  }

  /// Đọc câu hỏi bằng giọng lệch 6 Hz giữa hai tai.
  bool get thetaVoice => _prefs.getBool(_kThetaVoice) ?? false;
  set thetaVoice(bool value) {
    _prefs.setBool(_kThetaVoice, value);
    notifyListeners();
  }

  double get ambientVolume => _prefs.getDouble(_kAmbientVolume) ?? 0.3;
  set ambientVolume(double value) {
    _prefs.setDouble(_kAmbientVolume, value);
    notifyListeners();
  }

  /// Tỉ lệ nhớ của những câu đã học cùng âm nền [sound].
  Recall recallWith(AmbientSound sound) => _recall[sound] ?? const Recall(0, 0);

  bool isSaved(int id) => _saved.contains(id);

  /// Kết quả lần trả lời gần nhất, null nếu chưa làm.
  bool? lastResult(int id) => _answers[id];

  int masteredIn(Iterable<Question> list) =>
      list.where((q) => _answers[q.id] == true).length;

  void setLicense(LicenseClass value) {
    _license = value;
    _prefs.setString(_kLicense, value.name);
    notifyListeners();
  }

  void setExamDate(DateTime? value) {
    _examDate = value;
    if (value == null) {
      _prefs.remove(_kExamDate);
    } else {
      _prefs.setString(_kExamDate, value.toIso8601String());
    }
    notifyListeners();
  }

  void recordAnswer(Question question, int choice) {
    final correct = choice == question.answer;
    _trackRecall(question.id, correct: correct);
    _record(question.id, correct: correct);
    _saveAnswers();
    _saveRecall();
    notifyListeners();
  }

  /// Ghi câu này còn nhớ hay không cho âm nền của lần học trước. Chỉ tính lần
  /// trả lời đầu tiên của một ngày sau đó. Bài thi thử không tính, vì câu bỏ
  /// trống không có nghĩa là đã quên.
  void _trackRecall(int id, {required bool correct}) {
    final today = dayNumber(_now());
    if (_studied[id] case [final day, final index] when day < today) {
      final sound = AmbientSound.values[index];
      _recall[sound] = recallWith(sound).add(correct: correct);
    }
    _studied[id] = [today, ambient.index];
  }

  void _record(int id, {required bool correct}) {
    _answers[id] = correct;
    _reviews[id] = Review.next(
      _reviews[id],
      correct: correct,
      today: dayNumber(_now()),
    );
  }

  void toggleSaved(int id) {
    if (!_saved.remove(id)) _saved.add(id);
    _prefs.setStringList(_kSaved, [for (final id in _saved) '$id']);
    notifyListeners();
  }

  void recordExam(Exam exam, ExamResult result, Map<int, int> answers) {
    // Câu bỏ trống tính là sai trong đề và cũng vào danh sách ôn lại.
    for (final q in exam.questions) {
      _record(q.id, correct: answers[q.id] == q.answer);
    }
    _exams.add(
      ExamRecord(
        time: _now(),
        license: exam.license,
        correct: result.correct,
        total: result.total,
        passed: result.passed,
      ),
    );
    if (_exams.length > _maxExams) _exams.removeAt(0);
    _saveAnswers();
    _saveExams();
    notifyListeners();
  }

  void resetProgress() {
    _answers.clear();
    _reviews.clear();
    _studied.clear();
    _recall.clear();
    _exams.clear();
    _saveAnswers();
    _saveRecall();
    _saveExams();
    notifyListeners();
  }

  void _saveAnswers() {
    _prefs.setString(
      _kAnswers,
      jsonEncode(_answers.map((id, ok) => MapEntry('$id', ok))),
    );
    _prefs.setString(
      _kReviews,
      jsonEncode(_reviews.map((id, r) => MapEntry('$id', r.toJson()))),
    );
  }

  void _saveRecall() {
    _prefs.setString(
      _kStudied,
      jsonEncode(_studied.map((id, s) => MapEntry('$id', s))),
    );
    _prefs.setString(
      _kRecall,
      jsonEncode(_recall.map((s, r) => MapEntry(s.name, [r.correct, r.total]))),
    );
  }

  void _saveExams() => _prefs.setStringList(_kExams, [
    for (final e in _exams) jsonEncode(e.toJson()),
  ]);
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Đọc mà không đăng ký vẽ lại, dùng trong hàm xử lý sự kiện.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
