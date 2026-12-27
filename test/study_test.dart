import 'package:flutter_test/flutter_test.dart';
import 'package:gplx_tuhoc/data/ambient.dart';
import 'package:gplx_tuhoc/data/app_state.dart';
import 'package:gplx_tuhoc/data/models.dart';
import 'package:gplx_tuhoc/data/question_bank.dart';
import 'package:gplx_tuhoc/services/ads_service.dart';
import 'package:gplx_tuhoc/services/ambient_player.dart';
import 'package:gplx_tuhoc/services/listen_player.dart';
import 'package:gplx_tuhoc/services/pro_service.dart';
import 'package:gplx_tuhoc/services/services.dart';
import 'package:gplx_tuhoc/services/speech_service.dart';
import 'package:gplx_tuhoc/study/study_plan.dart';
import 'package:gplx_tuhoc/ui/auto_study_page.dart';
import 'package:gplx_tuhoc/ui/listen_page.dart';
import 'package:gplx_tuhoc/ui/practice_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<Question> _questions(int count) => [
  for (var i = 1; i <= count; i++)
    Question(
      id: i,
      chapter: Chapter.rules,
      text: 'Nội dung câu $i',
      options: const ['Phương án đúng', 'Phương án sai'],
      answer: 0,
      groups: BankGroup.values.toSet(),
      // Câu cuối là điểm liệt để kiểm tra thứ tự ưu tiên.
      criticalIn: i == count ? BankGroup.values.toSet() : const {},
    ),
];

DateTime _today = DateTime(2027, 1, 1);

Future<AppState> _state(
  int count, [
  Map<String, Object> prefs = const {},
]) async {
  _today = DateTime(2027, 1, 1);
  SharedPreferences.setMockInitialValues(prefs);
  return AppState(
    QuestionBank(version: 'test', questions: _questions(count)),
    await SharedPreferences.getInstance(),
    clock: () => _today,
  );
}

class _FakeSpeech extends SpeechService {
  final List<String> spoken = [];

  @override
  Future<bool> prepare() async => true;

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

class _FakeAmbient extends AmbientPlayer {
  AmbientSound? playing;
  bool disposed = false;

  @override
  Future<bool> play(AmbientSound sound, double volume) async {
    playing = sound;
    return true;
  }

  @override
  Future<void> pause() async => playing = null;

  @override
  Future<void> dispose() async => disposed = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('câu mới chia đều đến ngày thi, chừa hai ngày ôn', () async {
    final state = await _state(100);
    state.setExamDate(DateTime(2027, 1, 13));
    expect(state.plan.daysLeft, 10);
    expect(state.plan.fresh.length, 10);
    expect(state.plan.fresh.first.id, 100, reason: 'câu điểm liệt học trước');
  });

  test('học xong chỉ tiêu thì hôm nay không thêm câu mới', () async {
    final state = await _state(100);
    state.setExamDate(DateTime(2027, 1, 13));
    for (final q in state.plan.fresh) {
      state.recordAnswer(q, 0);
    }
    expect(state.plan.questions, isEmpty);
    _today = DateTime(2027, 1, 2);
    expect(state.plan.fresh.length, 10);
  });

  test(
    'câu đúng quay lại sau 3 ngày rồi 7 ngày, câu sai quay lại ngay',
    () async {
      final state = await _state(30);
      final q = state.questions.first;
      bool due() => state.plan.due.contains(q);
      state.recordAnswer(q, 0);
      expect(due(), isFalse);
      _today = DateTime(2027, 1, 4);
      expect(due(), isTrue);
      state.recordAnswer(q, 0);
      _today = DateTime(2027, 1, 10);
      expect(due(), isFalse);
      _today = DateTime(2027, 1, 11);
      expect(due(), isTrue);
      state.recordAnswer(q, 1);
      expect(due(), isTrue);
    },
  );

  test('ngày thi là hôm nay hoặc đã qua vẫn có lộ trình', () async {
    final state = await _state(60);
    state.setExamDate(DateTime(2027, 1, 1));
    expect(state.plan.fresh.length, 60);
    state.setExamDate(DateTime(2026, 12, 1));
    expect(state.plan.daysLeft, StudyPlan.defaultDays);
  });

  test('lịch ôn còn nguyên sau khi mở lại app', () async {
    final state = await _state(30);
    state.recordAnswer(state.questions.first, 1);
    final reopened = AppState(
      state.bank,
      await SharedPreferences.getInstance(),
      clock: () => _today,
    );
    expect(reopened.plan.due.map((q) => q.id), [1]);
  });

  test('học tự động chỉ khóa khi hết dùng thử và gói Pro đã bán', () async {
    final old = DateTime.now().subtract(const Duration(days: 8));
    Future<ProService> pro(Map<String, Object> values) async {
      SharedPreferences.setMockInitialValues(values);
      return ProService(await SharedPreferences.getInstance());
    }

    final trial = {'trial_start': old.toIso8601String()};
    expect((await pro({})).useAutoStudy(), isTrue);
    expect((await pro(trial)).useAutoStudy(), isTrue);
    expect(
      (await pro({...trial, 'pro_on_sale': true})).useAutoStudy(),
      isFalse,
    );
    expect(
      (await pro({...trial, 'pro_on_sale': true, 'pro': true})).useAutoStudy(),
      isTrue,
    );
  });

  Future<void> pumpPage(
    WidgetTester tester,
    AppState state,
    Widget page,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      Services(
        pro: ProService(prefs),
        ads: AdsService(isPro: () => false),
        child: AppScope(
          state: state,
          child: MaterialApp(home: page),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('tự chuyển câu, câu sai quay lại, chưa trả lời thì đứng yên', (
    tester,
  ) async {
    final state = await _state(2);
    await pumpPage(tester, state, AutoStudyPage(questions: state.questions));
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('Nội dung câu 1'), findsOneWidget);
    expect(state.lastResult(1), isNull);

    await tester.tap(find.text('Phương án sai'));
    await tester.pump(const Duration(seconds: 7));
    await tester.pump();
    expect(find.text('Nội dung câu 2'), findsOneWidget);
    await tester.tap(find.text('Phương án đúng'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('Nội dung câu 1'), findsOneWidget);
    await tester.tap(find.text('Phương án đúng'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('Xong bài hôm nay'), findsOneWidget);
  });

  testWidgets('chế độ nghe đọc lần lượt và không đổi tiến độ', (tester) async {
    final state = await _state(2);
    final speech = _FakeSpeech();
    await pumpPage(
      tester,
      state,
      ListenPage(questions: state.questions, speech: speech, background: false),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(speech.spoken.first, 'Nội dung câu 1');
    expect(speech.spoken, contains('Đáp án đúng: 1. Phương án đúng'));
    expect(speech.spoken.where((s) => s == 'Nội dung câu 2').length, 1);
    expect(state.lastResult(1), isNull);
    expect(find.byTooltip('Nghe tiếp'), findsOneWidget);
  });

  testWidgets('đổi giọng 6 Hz thì đọc lại câu đang nghe và nhớ lựa chọn', (
    tester,
  ) async {
    final state = await _state(2);
    final speech = _FakeSpeech();
    await pumpPage(
      tester,
      state,
      ListenPage(questions: state.questions, speech: speech, background: false),
    );
    await tester.pump();
    expect(speech.theta, isFalse);
    speech.spoken.clear();
    await tester.tap(find.text('Giọng đọc 6 Hz'));
    await tester.pump();
    expect(speech.theta, isTrue);
    expect(state.thetaVoice, isTrue);
    expect(speech.spoken.first, 'Nội dung câu 1');
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  });

  test('mọi câu có hình đều có lời tả, và chế độ nghe đủ 600 câu', () async {
    final bank = await QuestionBank.load();
    for (final q in bank.questions) {
      expect(
        q.imageDescription?.trim().isNotEmpty ?? false,
        q.image != null,
        reason: 'câu ${q.id}',
      );
    }
    SharedPreferences.setMockInitialValues({'license': 'b'});
    final state = AppState(bank, await SharedPreferences.getInstance());
    expect(state.listeningQuestions.length, 600);
    state.setLicense(LicenseClass.a1);
    expect(state.listeningQuestions.length, 250);
  });

  testWidgets('đọc lời tả hình trước phương án, chạy tiếp khi tắt màn hình', (
    tester,
  ) async {
    final speech = _FakeSpeech();
    const question = Question(
      id: 1,
      chapter: Chapter.signs,
      text: 'Biển nào?',
      options: ['Biển 1', 'Biển 2'],
      answer: 1,
      groups: {},
      criticalIn: {},
      image: 'hinh.webp',
      imageDescription: 'Có hai biển.',
    );
    final player = ListenPlayer(questions: [question], speech: speech)..play();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(speech.spoken, [
      'Biển nào?',
      'Hình: Có hai biển.',
      '1. Biển 1',
      '2. Biển 2',
      'Đáp án đúng: 2. Biển 2',
    ]);
    expect(player.playing, isFalse);
    player.dispose();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('mở lại chế độ nghe thì tiếp tục câu đang nghe dở', (
    tester,
  ) async {
    final state = await _state(3);
    Future<_FakeSpeech> open() async {
      final speech = _FakeSpeech();
      await pumpPage(
        tester,
        state,
        ListenPage(
          key: UniqueKey(),
          questions: state.questions,
          speech: speech,
          background: false,
        ),
      );
      await tester.pump();
      return speech;
    }

    await open();
    await tester.tap(find.byTooltip('Câu sau'));
    await tester.pump(const Duration(seconds: 1));
    final speech = await open();
    expect(speech.spoken.first, 'Nội dung câu 2');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  test('tỉ lệ nhớ tính theo âm nền lúc học, chỉ từ hôm sau', () async {
    final state = await _state(2);
    final [a, b] = state.questions;
    state.ambient = AmbientSound.pink;
    state.recordAnswer(a, 0);
    state.recordAnswer(a, 1);
    state.ambient = AmbientSound.off;
    state.recordAnswer(b, 0);
    expect(state.recallWith(AmbientSound.pink).total, 0);

    _today = DateTime(2027, 1, 2);
    state.recordAnswer(a, 1);
    state.recordAnswer(a, 0);
    state.recordAnswer(b, 0);
    final reopened = AppState(
      state.bank,
      await SharedPreferences.getInstance(),
      clock: () => _today,
    );
    final pink = reopened.recallWith(AmbientSound.pink);
    expect((pink.correct, pink.total), (0, 1));
    final off = reopened.recallWith(AmbientSound.off);
    expect((off.correct, off.total), (1, 1));

    reopened.resetProgress();
    expect(reopened.recallWith(AmbientSound.off).total, 0);
  });

  testWidgets('âm nền mặc định tắt, dừng khi rời app và khi đóng trang', (
    tester,
  ) async {
    final player = _FakeAmbient();
    AmbientPlayer.create = () => player;
    addTearDown(() => AmbientPlayer.create = AmbientPlayer.new);
    final state = await _state(2);
    await pumpPage(
      tester,
      state,
      PracticePage(title: 'Ôn', questions: state.questions),
    );
    expect(player.playing, isNull);

    await tester.tap(find.byTooltip('Âm nền'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AmbientSound.pink.label).first);
    await tester.pumpAndSettle();
    expect(player.playing, AmbientSound.pink);

    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    expect(player.playing, isNull);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    expect(player.playing, AmbientSound.pink);

    await tester.pumpWidget(const SizedBox());
    expect(player.disposed, isTrue);
  });
}
