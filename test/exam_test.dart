import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gplx_tuhoc/data/models.dart';
import 'package:gplx_tuhoc/data/question_bank.dart';
import 'package:gplx_tuhoc/exam/exam.dart';
import 'package:gplx_tuhoc/exam/exam_rules.dart';

final _before = DateTime(2027, 2, 28);
final _after = DateTime(2027, 3, 1);

/// Ngân hàng giả đủ lớn: 100 câu mỗi chương, 5 câu đầu là điểm liệt.
List<Question> _pool() => [
  for (final chapter in Chapter.values)
    for (var i = 0; i < 100; i++)
      Question(
        id: chapter.index * 100 + i,
        chapter: chapter,
        text: 'Câu $i',
        options: const ['a', 'b'],
        answer: 0,
        groups: BankGroup.values.toSet(),
        criticalIn: i < 5 ? BankGroup.values.toSet() : const {},
      ),
];

Exam _exam(LicenseClass license, DateTime date) => Exam.generate(
  license: license,
  rules: ExamRules.of(license, date),
  pool: _pool(),
  random: Random(1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('tổng số câu khớp với cách chia chương ở mọi hạng', () {
    for (final license in LicenseClass.values) {
      for (final date in [_before, _after]) {
        final rules = ExamRules.of(license, date);
        final sum = rules.distribution.values.fold(0, (a, b) => a + b);
        expect(
          sum + rules.criticalCount,
          rules.total,
          reason: '$license $date',
        );
      }
    }
  });

  test('cấu trúc đề đổi đúng ngày 1/3/2027', () {
    final old = ExamRules.of(LicenseClass.a1, _before);
    expect((old.total, old.minutes, old.passMark), (25, 19, 21));
    final now = ExamRules.of(LicenseClass.a1, _after);
    expect((now.total, now.minutes, now.passMark), (40, 27, 36));
    expect(now.criticalCount, 0);
  });

  test('đề có đủ câu, không trùng và đúng một câu điểm liệt', () {
    for (final license in LicenseClass.values) {
      final exam = _exam(license, _before);
      final rules = ExamRules.of(license, _before);
      expect(exam.questions.length, rules.total);
      expect(exam.questions.toSet().length, rules.total);
      expect(exam.questions.where((q) => q.isCritical(license)).length, 1);
    }
  });

  test('sai câu điểm liệt là trượt dù đủ điểm', () {
    final exam = _exam(LicenseClass.b, _before);
    final answers = {for (final q in exam.questions) q.id: 0};
    expect(exam.grade(answers).passed, isTrue);
    answers[exam.criticalIds.single] = 1;
    final result = exam.grade(answers);
    expect(result.correct, 29);
    expect(result.passed, isFalse);
  });

  test('điểm đạt tính đúng ở ngưỡng, câu bỏ trống là sai', () {
    final exam = _exam(LicenseClass.a1, _after);
    Map<int, int> correct(int n) => {
      for (final q in exam.questions.take(n)) q.id: 0,
    };
    expect(exam.grade(correct(36)).passed, isTrue);
    expect(exam.grade(correct(35)).passed, isFalse);
  });

  test('ngân hàng câu hỏi trong app hợp lệ', () async {
    final bank = await QuestionBank.load();
    for (final q in bank.questions) {
      if (q.image case final image?) await rootBundle.load(image);
    }
    expect(
      bank.questions.map((q) => q.id).toSet().length,
      bank.questions.length,
    );
    for (final license in LicenseClass.values) {
      final pool = bank.forLicense(license);
      final size = switch (license.bank) {
        BankGroup.motorcycle => (250, 20),
        BankGroup.b1 => (300, 30),
        BankGroup.car => (600, 60),
      };
      final critical = pool.where((q) => q.isCritical(license)).length;
      expect((pool.length, critical), size, reason: license.label);
    }
  });
}
