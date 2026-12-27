import 'dart:math';

import '../data/models.dart';
import 'exam_rules.dart';

/// Một đề thi thử đã bốc xong.
class Exam {
  const Exam({
    required this.license,
    required this.questions,
    required this.criticalIds,
    required this.duration,
    required this.passMark,
  });

  factory Exam.generate({
    required LicenseClass license,
    required ExamRules rules,
    required List<Question> pool,
    Random? random,
  }) {
    final rng = random ?? Random();
    final shuffled = [...pool]..shuffle(rng);
    final critical = shuffled
        .where((q) => q.isCritical(license))
        .take(rules.criticalCount)
        .toList();
    // Câu điểm liệt chỉ được bốc ở nhóm riêng, trừ khi đề không còn nhóm này.
    final rest = [
      for (final q in shuffled)
        if (rules.criticalCount == 0 || !q.isCritical(license)) q,
    ];
    final picked = <Question>[];
    for (final chapter in Chapter.values) {
      picked.addAll(
        rest
            .where((q) => _slot(q, rules) == chapter)
            .take(rules.distribution[chapter]!),
      );
    }
    // Bù từ chương khác nếu một chương thiếu câu.
    final missing = rules.total - critical.length - picked.length;
    if (missing > 0) {
      final used = picked.toSet();
      picked.addAll(rest.where((q) => !used.contains(q)).take(missing));
    }
    final questions = [...picked, ...critical]
      ..sort((a, b) => a.chapter.index.compareTo(b.chapter.index));
    // Ngân hàng thiếu câu thì thời gian và điểm đạt giảm theo tỉ lệ.
    final ratio = questions.length / rules.total;
    return Exam(
      license: license,
      questions: questions,
      criticalIds: {for (final q in critical) q.id},
      duration: Duration(seconds: (rules.minutes * 60 * ratio).ceil()),
      passMark: (rules.passMark * ratio).ceil(),
    );
  }

  /// Đề xe máy gộp kỹ thuật lái và cấu tạo vào một suất.
  static Chapter _slot(Question q, ExamRules rules) =>
      q.chapter == Chapter.vehicle && rules.distribution[Chapter.vehicle] == 0
      ? Chapter.driving
      : q.chapter;

  final LicenseClass license;
  final List<Question> questions;
  final Set<int> criticalIds;
  final Duration duration;
  final int passMark;

  ExamResult grade(Map<int, int> answers) {
    final wrong = [
      for (final q in questions)
        if (answers[q.id] != q.answer) q.id,
    ];
    final correct = questions.length - wrong.length;
    final failedCritical = wrong.any(criticalIds.contains);
    return ExamResult(
      correct: correct,
      total: questions.length,
      wrongIds: wrong,
      failedCritical: failedCritical,
      passed: correct >= passMark && !failedCritical,
    );
  }
}

class ExamResult {
  const ExamResult({
    required this.correct,
    required this.total,
    required this.wrongIds,
    required this.failedCritical,
    required this.passed,
  });

  final int correct;
  final int total;
  final List<int> wrongIds;
  final bool failedCritical;
  final bool passed;
}
