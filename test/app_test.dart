import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gplx_tuhoc/data/app_state.dart';
import 'package:gplx_tuhoc/data/models.dart';
import 'package:gplx_tuhoc/data/question_bank.dart';
import 'package:gplx_tuhoc/data/signs.dart';
import 'package:gplx_tuhoc/main.dart';
import 'package:gplx_tuhoc/services/ads_service.dart';
import 'package:gplx_tuhoc/services/pro_service.dart';
import 'package:gplx_tuhoc/ui/exam_page.dart';
import 'package:gplx_tuhoc/ui/exam_result_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Question _question(int id, {bool critical = false}) => Question(
  id: id,
  chapter: Chapter.rules,
  text: 'Nội dung câu $id',
  options: const ['Đáp án đúng', 'Đáp án sai'],
  answer: 0,
  groups: BankGroup.values.toSet(),
  criticalIn: critical ? BankGroup.values.toSet() : const {},
);

Future<AppState> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final bank = QuestionBank(
    version: 'test',
    questions: [_question(1, critical: true), _question(2), _question(3)],
  );
  final state = AppState(bank, prefs);
  await tester.pumpWidget(
    GplxApp(
      state: state,
      pro: ProService(prefs),
      ads: AdsService(isPro: () => false),
    ),
  );
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('trả lời sai khi ôn thì câu vào danh sách hay sai', (
    tester,
  ) async {
    final state = await _pump(tester);
    await tester.scrollUntilVisible(
      find.text(Chapter.rules.title),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(Chapter.rules.title));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đáp án sai'));
    await tester.pumpAndSettle();
    expect(state.wrong.map((q) => q.id), [1]);
    expect(find.byIcon(Icons.check_circle), findsWidgets);
  });

  testWidgets('nộp bài trắng thì chưa đạt và được lưu lịch sử', (tester) async {
    final state = await _pump(tester);
    await tester.tap(find.text('Bắt đầu thi'));
    await tester.pumpAndSettle();
    expect(find.byType(ExamPage), findsOneWidget);
    await tester.tap(find.text('Nộp bài').first);
    await tester.pumpAndSettle();
    expect(find.text('Nộp bài?'), findsOneWidget);
    await tester.tap(find.text('Nộp bài').last);
    await tester.pumpAndSettle();
    expect(find.byType(ExamResultPage), findsOneWidget);
    expect(find.text('Chưa đạt'), findsOneWidget);
    expect(state.exams.single.passed, isFalse);
  });

  testWidgets('tiến độ còn nguyên sau khi mở lại app', (tester) async {
    final state = await _pump(tester);
    state
      ..setLicense(LicenseClass.b)
      ..recordAnswer(state.questions.first, 1)
      ..toggleSaved(2);
    final reopened = AppState(
      state.bank,
      await SharedPreferences.getInstance(),
    );
    expect(reopened.license, LicenseClass.b);
    expect(reopened.lastResult(1), isFalse);
    expect(reopened.isSaved(2), isTrue);
  });

  testWidgets('mọi biển báo đều có hình', (tester) async {
    for (final (_, signs) in signGroups) {
      for (final sign in signs) {
        expect((await rootBundle.load(sign.asset)).lengthInBytes, isPositive);
      }
    }
  });
}
