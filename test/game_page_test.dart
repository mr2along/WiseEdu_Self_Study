import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gplx_tuhoc/game/cabin_view.dart';
import 'package:gplx_tuhoc/game/car.dart';
import 'package:gplx_tuhoc/game/city_session.dart';
import 'package:gplx_tuhoc/game/course.dart';
import 'package:gplx_tuhoc/game/course_session.dart';
import 'package:gplx_tuhoc/game/game_store.dart';
import 'package:gplx_tuhoc/game/geometry.dart';
import 'package:gplx_tuhoc/game/haul_session.dart';
import 'package:gplx_tuhoc/game/highway.dart';
import 'package:gplx_tuhoc/game/mirrors.dart';
import 'package:gplx_tuhoc/game/scene.dart';
import 'package:gplx_tuhoc/game/session.dart';
import 'package:gplx_tuhoc/game/ui/controls.dart';
import 'package:gplx_tuhoc/game/ui/drive_page.dart';
import 'package:gplx_tuhoc/game/ui/drive_result_page.dart';
import 'package:gplx_tuhoc/game/ui/haul_page.dart';
import 'package:gplx_tuhoc/services/ads_service.dart';
import 'package:gplx_tuhoc/services/pro_service.dart';
import 'package:gplx_tuhoc/services/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<T> _open<T extends DriveSession>(
  WidgetTester tester,
  T Function() create, {
  Size size = const Size(400, 860),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  late T session;
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    Services(
      ads: AdsService(isPro: () => false),
      pro: ProService(prefs),
      child: MaterialApp(
        home: DrivePage(
          create: () => session = create(),
          store: GameStore(prefs),
        ),
      ),
    ),
  );
  await tester.pump();
  return session;
}

Future<void> _run(WidgetTester tester, double seconds) async {
  for (var t = 0.0; t < seconds; t += 0.05) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('thắt dây, vào số, đạp ga rồi phanh bằng các nút', (
    tester,
  ) async {
    final session = await _open(
      tester,
      () => CourseSession(transmission: Transmission.automatic),
    );
    await tester.tap(find.text('Thắt dây'));
    await tester.tap(find.byTooltip('Khởi động máy'));
    await tester.tap(find.byTooltip('Nhả phanh tay'));
    await tester.tap(find.byTooltip('Xi nhan trái'));
    await tester.tap(find.text('D'));
    await tester.pump();
    expect(session.car.belt, isTrue);
    expect(session.car.signal, Signal.left);
    expect(find.text('Thắt dây'), findsNothing);

    final gas = await tester.startGesture(tester.getCenter(find.text('Ga')));
    await _run(tester, 1.5);
    expect(session.car.speed, greaterThan(1));
    await gas.up();
    final brake = await tester.startGesture(
      tester.getCenter(find.text('Phanh')),
    );
    await _run(tester, 2);
    expect(session.car.speed, 0);
    await brake.up();
    expect(session.score, 100);
  });

  testWidgets('kéo vô lăng thuận chiều kim đồng hồ thì xe rẽ phải', (
    tester,
  ) async {
    final session = await _open(
      tester,
      () => CitySession(transmission: Transmission.automatic),
    );
    final center = tester.getCenter(find.byType(SteeringWheel));
    final hold = await tester.startGesture(center - const Offset(0, 60));
    for (var i = 1; i <= 9; i++) {
      await hold.moveTo(center + unit(-north + i * north / 9) * 60);
    }
    expect(session.car.steer, closeTo(1 / 3, 0.02));
    // Xe đứng yên thì thả tay vô lăng không tự trả.
    await hold.up();
    await _run(tester, 0.5);
    expect(session.car.steer, closeTo(1 / 3, 0.02));
  });

  testWidgets('tạm dừng thì xe đứng lại, làm lại thì về vạch xuất phát', (
    tester,
  ) async {
    final session = await _open(
      tester,
      () => CourseSession(transmission: Transmission.automatic),
    );
    session.car.belt = true;
    await _run(tester, 1);
    await tester.tap(find.byTooltip('Tạm dừng'));
    await tester.pump(const Duration(milliseconds: 400));
    final time = session.time;
    await _run(tester, 1);
    expect(session.time, time);
    await tester.tap(find.text('Làm lại'));
    await tester.pump(const Duration(milliseconds: 400));
    await _run(tester, 0.3);
    expect(find.text('Thắt dây'), findsOneWidget);
  });

  testWidgets('trượt thì hiện màn hình kết quả, lái lại được', (tester) async {
    final session = await _open(
      tester,
      () => CourseSession(transmission: Transmission.automatic),
    );
    session.car
      ..belt = true
      ..place(const Offset(6, 20), east);
    await _run(tester, 1);
    expect(find.byType(DriveResultPage), findsOneWidget);
    expect(find.text('Chưa đạt'), findsOneWidget);
    await tester.tap(find.text('Lái lại'));
    await _run(tester, 1);
    expect(find.byType(DriveResultPage), findsNothing);
    expect(find.text('100 điểm'), findsOneWidget);
  });

  testWidgets('bố cục không tràn trên máy nhỏ, máy ngang và chữ to', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in const [
      Size(320, 568),
      Size(740, 360),
      Size(800, 1280),
    ]) {
      for (final transmission in Transmission.values) {
        await _open(
          tester,
          () => CourseSession(transmission: transmission),
          size: size,
        );
        await _run(tester, 0.3);
        expect(tester.takeException(), isNull, reason: '$size');
      }
    }
  });

  testWidgets('máy dọc: cảnh lái phủ kín, bản đồ nằm gọn trong táp lô', (
    tester,
  ) async {
    const size = Size(411, 890);
    await _open(
      tester,
      () => CitySession(transmission: Transmission.automatic),
      size: size,
    );
    final layout = CabinLayout.of(size);
    final wheel = tester.getRect(find.byType(SteeringWheel));
    expect(wheel.center, offsetMoreOrLessEquals(layout.wheel, epsilon: 0.1));
    // Nửa trên màn hình chỉ có bảng điểm và cột nút, không nút lái nào.
    for (final f in [find.text('Ga'), find.text('D'), find.text('Phanh')]) {
      expect(tester.getRect(f).top, greaterThan(size.height * 0.55));
      expect(tester.getRect(f).overlaps(wheel), isFalse);
    }
    expect(layout.screen.top, greaterThan(size.height * 0.5));
  });

  testWidgets('chỉnh gương thì xe đứng yên và góc gương được lưu', (
    tester,
  ) async {
    final session = await _open(
      tester,
      () => CitySession(transmission: Transmission.automatic),
    );
    session.car
      ..belt = true
      ..gear = 1;
    await _run(tester, 1);
    await tester.tap(find.byTooltip('Chỉnh gương'));
    await tester.pump();
    final time = session.time;
    await tester.tap(find.text('Phải'));
    await tester.pump();
    final hold = await tester.startGesture(
      tester.getCenter(find.byTooltip('Ngửa gương lên')),
    );
    await _run(tester, 0.5);
    await hold.up();
    await tester.tap(find.byTooltip('Xoay gương sang trái'));
    await tester.pump();
    expect(session.time, time);
    await tester.tap(find.text('Xong'));
    await _run(tester, 0.3);
    expect(session.time, greaterThan(time));

    final mirrors = (await GameStore.open()).mirrors;
    expect(mirrors.of(Mirror.left), (0, 0));
    final (turn, tip) = mirrors.of(Mirror.right);
    expect(turn, lessThan(0));
    expect(tip, greaterThan(0.02));
    expect(Mirrors.decode('hỏng').of(Mirror.right), (0, 0));
  });

  testWidgets(
    'lời nhắc của Android che lúc mới vào thì chờ, không mở tạm dừng',
    (tester) async {
      final session = await _open(
        tester,
        () => CitySession(transmission: Transmission.automatic),
      );
      void to(AppLifecycleState state) =>
          tester.binding.handleAppLifecycleStateChanged(state);
      to(AppLifecycleState.inactive);
      await _run(tester, 2);
      expect(session.time, 0);
      expect(find.text('Lái tiếp'), findsNothing);
      to(AppLifecycleState.resumed);
      await _run(tester, 2);
      expect(session.time, greaterThan(1));
      to(AppLifecycleState.inactive);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Lái tiếp'), findsOneWidget);
      to(AppLifecycleState.resumed);
    },
  );

  testWidgets('bàn phím lái được trên bản web', (tester) async {
    final session = await _open(
      tester,
      () => CitySession(transmission: Transmission.manual),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
    await _run(tester, 1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
    expect(session.car.gear, 1);
    expect(session.car.speed, greaterThan(0.5));
  });

  testWidgets('xe tải: giữ ga, giao hàng rồi nhận tiền công', (tester) async {
    final job = Job.offers(0, 0).first;
    final session = await _open(tester, () => HaulSession(job, cars: 0));
    expect(find.text('Hàng 100%'), findsOneWidget);
    await tester.tap(find.text('D'));
    session.truck.speed = 10;
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.byTooltip('Giữ tốc độ'));
    await tester.pump();
    expect(session.truck.cruise, closeTo(10, 0.2));

    session.truck.place(
      Highway.at(job.goal.at + 9, Depot.bay),
      Highway.heading(job.goal.at + 4),
    );
    session.s = job.goal.at;
    await _run(tester, 3);
    expect(find.text('Đã giao hàng'), findsOneWidget);
    expect(find.text('Tiền công ${formatMoney(job.pay)}'), findsOneWidget);
    final store = await GameStore.open();
    expect(store.haulMoney, job.pay);
    expect(store.haulTrips, 1);
    expect(store.haulCity, job.to);
  });

  testWidgets('bảng chuyến và cabin không tràn trên máy nhỏ, chữ to', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in const [Size(320, 568), Size(740, 360)]) {
      await _open(
        tester,
        () => HaulSession(Job.offers(0, 0).first),
        size: size,
      );
      await _run(tester, 0.3);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip('Đổi góc nhìn'));
        await _run(tester, 0.2);
      }
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(
        MaterialApp(home: HaulPage(store: await GameStore.open())),
      );
      await tester.pump();
      expect(find.text('Chuyến đang chờ'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  test('dựng một khung hình không quá chậm', () {
    const size = Size(400, 480);
    for (final (session, at, heading) in [
      (
        CourseSession(transmission: Transmission.automatic) as DriveSession,
        Course.spawn(6).$1,
        south,
      ),
      (
        CitySession(transmission: Transmission.automatic) as DriveSession,
        const Offset(103, 40),
        north,
      ),
    ]) {
      session.car.place(at, heading);
      final eye = at - unit(heading) * 10;
      int frame() {
        final recorder = ui.PictureRecorder();
        final watch = Stopwatch()..start();
        session.paintScene(
          Scene(
            Canvas(recorder),
            size,
            Camera(x: eye.dx, y: eye.dy, z: 3.4, yaw: heading, pitch: 0.3),
          ),
        );
        recorder.endRecording().dispose();
        return watch.elapsedMicroseconds;
      }

      for (var i = 0; i < 60; i++) {
        frame();
      }
      final times = [for (var i = 0; i < 60; i++) frame()]..sort();
      // ignore: avoid_print
      print('${session.name}: ${times[30] / 1000} ms mỗi khung');
      expect(times[30], lessThan(16000));
    }
  });
}
