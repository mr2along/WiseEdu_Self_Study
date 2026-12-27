import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../services/speech_service.dart';
import '../cabin_view.dart';
import '../car.dart';
import '../course_session.dart';
import '../game_store.dart';
import '../geometry.dart';
import '../course.dart';
import '../haul_session.dart';
import '../mirrors.dart';
import '../scene.dart';
import '../session.dart';
import '../truck.dart';
import 'controls.dart';
import 'drive_result_page.dart';
import 'mirror_panel.dart';
import 'real_view.dart';

enum _View { chase, top, driver }

/// Màn hình lái: khung nhìn phủ kín, bộ điều khiển và bảng điểm nằm đè lên.
///
/// Ngồi trong xe trên máy dọc thì vô lăng, đồng hồ và màn hình giữa của khoang
/// lái là bộ điều khiển, nên không có bảng nào che kính.
class DrivePage extends StatefulWidget {
  const DrivePage({super.key, required this.create, required this.store});

  /// Tạo lượt lái mới, gọi lại khi người chơi làm lại từ đầu.
  final DriveSession Function() create;
  final GameStore store;

  @override
  State<DrivePage> createState() => _DrivePageState();
}

class _DrivePageState extends State<DrivePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _step = 1 / 60;

  late DriveSession _session;
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier(0);
  final _hud = ValueNotifier(0);
  final _input = DriverInput();
  final _speech = SpeechService();
  final _focus = FocusNode();
  final _cabin = CabinView();
  // Giữ nguyên WebView khi xoay máy.
  GlobalKey _realKey = GlobalKey();
  bool _canSpeak = false;
  late bool _sound = widget.store.sound;
  bool _paused = false;

  /// Có cửa sổ khác che app, xe đứng yên.
  bool _away = false;
  bool _leaving = false;
  _View _view = _View.driver;

  /// Đang chỉnh gương, xe đứng yên.
  bool _adjusting = false;
  late Mirrors _mirrors = widget.store.mirrors;

  /// Chỗ vô lăng và màn hình giữa do khung nhìn chân thật báo về.
  CabinLayout? _realCabin;
  String? _report;

  /// Đang dùng khung nhìn chân thật thay cho bản vẽ nhẹ.
  late bool _real = widget.store.realistic && RealView.supported;
  bool _realShown = false;
  Duration _last = Duration.zero;
  double _pending = 0;
  double _hudClock = 0;
  double _cameraYaw = 0;
  int _seenEvents = 0;

  Car get _car => _session.car;

  /// Cảnh chân thật chưa lên hình thì xe chưa chạy.
  bool get _loading => _real && !_realShown;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _begin();
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    _ticker.start();
    unawaited(WakelockPlus.enable().catchError((_) {}));
    unawaited(_prepareSpeech());
  }

  Future<void> _prepareSpeech() async {
    final ok = await _speech.prepare();
    if (mounted) _canSpeak = ok;
  }

  void _begin() {
    _session = widget.create()..onSpeak = _say;
    _cameraYaw = _car.heading;
    _seenEvents = 0;
    _pending = 0;
    _input.release();
  }

  void _say(String text) {
    if (!_canSpeak || !_sound) return;
    unawaited(_speech.stop().then((_) => _speech.speak(text)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _away = state != AppLifecycleState.resumed;
    // Vừa vào màn hình thì có thể chỉ là lời nhắc toàn màn hình của Android,
    // chờ người chơi quay lại chứ không mở bảng tạm dừng.
    if (_away && _session.time > 1 && !_paused && !_leaving) {
      if (_adjusting) _stopAdjusting();
      unawaited(_pause());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    if (_report case final report?) widget.store.realReport = report;
    _ticker.dispose();
    _cabin.dispose();
    _frame.dispose();
    _hud.dispose();
    _focus.dispose();
    if (_canSpeak) unawaited(_speech.stop());
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }

  void _tick(Duration now) {
    final dt = min(0.1, (now - _last).inMicroseconds / 1e6);
    _last = now;
    if (_adjusting) {
      // Vẽ tiếp để thấy gương đang xoay.
      _frame.value++;
      return;
    }
    if (_paused || _leaving || _loading || _away) return;
    _pending += dt;
    while (_pending >= _step) {
      _pending -= _step;
      _input.apply(_car, _step);
      _session.step(_step);
    }
    _cameraYaw += wrapAngle(_car.heading - _cameraYaw) * min(1, dt * 5);
    _frame.value++;

    final events = _session.events.length;
    if (events != _seenEvents) {
      if (_session.events.last.points > 0) {
        unawaited(HapticFeedback.heavyImpact());
      }
      _seenEvents = events;
      _hud.value++;
    }
    _hudClock += dt;
    if (_hudClock > 0.1) {
      _hudClock = 0;
      _hud.value++;
    }
    if (_session.ended) unawaited(_showResult());
  }

  Future<void> _showResult() async {
    setState(() => _leaving = true);
    _input.release();
    final session = _session, store = widget.store;
    if (session is CourseSession) {
      if (session.practice case final number?) {
        if (session.passed) store.recordLesson(number);
      } else if (session.passed) {
        store.recordCourse(session.score);
      }
    } else if (session is HaulSession) {
      if (session.passed) {
        store.recordHaul(city: session.job.to, earned: session.earned);
      }
    } else if (session.passed) {
      store.recordCity(session.score);
    }
    final again = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => DriveResultPage(session: session)),
    );
    if (!mounted) return;
    if (again == true) {
      setState(() {
        _begin();
        _leaving = false;
      });
    } else {
      Navigator.pop(context);
    }
  }

  void _onRealFailed(RealViewFailure failure) {
    final store = widget.store;
    final String text;
    if (store.realHybrid) {
      // Có máy chỉ chậm hoặc không lên hình vì cách ghép WebView, nên thử cách
      // còn lại trước.
      store.realHybrid = false;
      text = 'App đang thử cách dựng hình khác cho hợp máy.';
      setState(() {
        _realKey = GlobalKey();
        _realShown = false;
        _realCabin = null;
      });
    } else {
      final slow = failure == RealViewFailure.slow;
      // Máy yếu thì lần sau vào thẳng đồ họa nhẹ, người chơi vẫn bật lại được.
      if (slow) store.realistic = false;
      store.realReport =
          '${slow ? 'dựng chậm' : 'không dựng được'}, ${_report ?? 'chưa có số đo'}';
      _report = null;
      text = slow
          ? 'Máy dựng hình chậm nên đã chuyển sang đồ họa nhẹ.'
          : 'Máy này chưa dựng được đồ họa chân thật, đã chuyển sang bản nhẹ.';
      setState(() => _real = false);
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _setMirrors(Mirrors value) => setState(() => _mirrors = value);

  void _startAdjusting() {
    _input.release();
    setState(() => _adjusting = true);
  }

  void _stopAdjusting() {
    widget.store.mirrors = _mirrors;
    setState(() => _adjusting = false);
    _focus.requestFocus();
  }

  void _toggleSound() {
    setState(() => _sound = !_sound);
    widget.store.sound = _sound;
    if (!_sound && _canSpeak) unawaited(_speech.stop());
  }

  Future<void> _pause() async {
    setState(() => _paused = true);
    _input.release();
    if (_canSpeak) unawaited(_speech.stop());
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tạm dừng'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text('${_session.name}: còn ${_session.score} điểm.'),
            StatefulBuilder(
              builder: (context, update) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Âm thanh'),
                value: _sound,
                onChanged: (_) => update(_toggleSound),
              ),
            ),
            if (_real && _report != null)
              Text(
                'Hình: $_report',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'exit'),
            child: const Text('Thoát'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'restart'),
            child: const Text('Làm lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Lái tiếp'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'exit') {
      _leaving = true;
      Navigator.pop(context);
      return;
    }
    setState(() {
      if (choice == 'restart') _begin();
      _paused = false;
    });
    _focus.requestFocus();
  }

  void _shift(int gear) {
    if (!_car.shift(gear)) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Dừng xe hẳn rồi mới đổi giữa tiến và lùi.'),
            duration: Duration(seconds: 2),
          ),
        );
    }
    _hud.value++;
  }

  void _signal(Signal side) {
    _car.signal = _car.signal == side ? Signal.none : side;
    _hud.value++;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_paused || _leaving || _adjusting) return KeyEventResult.ignored;
    if (_input.onKey(event)) return KeyEventResult.handled;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.keyQ) {
      _signal(Signal.left);
    } else if (key == LogicalKeyboardKey.keyE) {
      _signal(Signal.right);
    } else if (key == LogicalKeyboardKey.keyR) {
      _shift(_car.gear - 1);
    } else if (key == LogicalKeyboardKey.keyF) {
      _shift(_car.gear + 1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Camera _truckCamera(Truck truck, Size size) {
    switch (_view) {
      case _View.chase:
        final at = truck.center - unit(_cameraYaw) * 21;
        return Camera(x: at.dx, y: at.dy, z: 8.5, yaw: _cameraYaw, pitch: 0.27);
      case _View.top:
        final at = truck.local(-3, 0);
        return Camera(
          x: at.dx,
          y: at.dy,
          z: 34,
          yaw: truck.heading,
          pitch: 1.5,
          zoom: 1.3,
        );
      case _View.driver:
        return CabinView.eye(_session, size);
    }
  }

  void _toggleCruise(Truck truck) {
    if (truck.cruise != null) {
      truck.cruise = null;
    } else if (truck.gear == 1 && truck.kmh >= 20) {
      truck.cruise = truck.speed;
    } else {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Chạy từ 20 km/h trở lên mới giữ ga được.'),
            duration: Duration(seconds: 2),
          ),
        );
    }
    _hud.value++;
  }

  Camera _camera(Size size) {
    final car = _car;
    if (car is Truck) return _truckCamera(car, size);
    // Máy dọc hẹp ngang nên lùi ống kính để thấy cả hai bên xe.
    final wider = size.height > size.width ? 0.72 : 1.0;
    final ground = _session is CourseSession ? Course.height(car.center) : 0.0;
    switch (_view) {
      case _View.chase:
        final at = car.center - unit(_cameraYaw) * 7.2;
        return Camera(
          x: at.dx,
          y: at.dy,
          z: ground + 3.4,
          yaw: _cameraYaw,
          pitch: 0.3 - car.grade * 0.5,
          zoom: wider,
        );
      case _View.top:
        // Lùi máy quay một chút vì góc nhìn không thẳng đứng hoàn toàn.
        final at = car.center - unit(car.heading) * 1.6;
        return Camera(
          x: at.dx,
          y: at.dy,
          z: ground + 15,
          yaw: car.heading,
          pitch: 1.47,
          zoom: 1.35 * wider,
        );
      case _View.driver:
        return CabinView.eye(_session, size);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_paused && !_leaving) unawaited(_pause());
    },
    child: Scaffold(
      backgroundColor: const Color(0xFF1C2130),
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            fit: StackFit.expand,
            children: [
              _real ? _realView() : _lightView(),
              if (box.maxWidth > box.maxHeight)
                ..._wide(box.biggest)
              else
                ..._tall(box.biggest),
              if (_adjusting)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: SafeArea(
                    minimum: const EdgeInsets.all(12),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: MirrorPanel(
                        mirrors: _mirrors,
                        choices: [
                          for (final m in Mirror.values)
                            // Xe tải không có gương trong.
                            if (m != Mirror.center || _car is! Truck) m,
                        ],
                        onChanged: _setMirrors,
                        onDone: _stopAdjusting,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _wide(Size size) => [
    Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(width: 150, height: 100, child: _map()),
        ),
      ),
    ),
    SafeArea(child: _overlay(size.width * 0.34)),
    if (!_adjusting)
      Align(
        alignment: Alignment.bottomCenter,
        child: SafeArea(child: _controls(size.width)),
      ),
  ];

  /// Máy dọc: vô lăng bên trái, một cột nút hẹp bên phải, còn lại là cảnh.
  List<Widget> _tall(Size size) {
    final inside = _view == _View.driver;
    final cabin = (_real ? _realCabin : null) ?? CabinLayout.of(size);
    const gap = 10.0;
    final left = cabin.wheel.dx + cabin.radius * 1.12;
    return [
      if (inside) Positioned.fromRect(rect: cabin.screen, child: _map(6)),
      SafeArea(bottom: false, child: _overlay(size.width - 76, map: !inside)),
      if (!_adjusting) ...[
        Positioned.fromRect(
          rect: Rect.fromCircle(
            center: cabin.wheel,
            radius: cabin.radius * (inside ? 1.12 : 0.9),
          ),
          child: SteeringWheel(
            car: _car,
            input: _input,
            size: cabin.radius * 2 * (inside ? 1.12 : 0.9),
            repaint: _frame,
            painted: !inside,
          ),
        ),
        Positioned(
          left: left,
          right: 0,
          top: inside ? cabin.screen.bottom : size.height * 0.45,
          bottom: 0,
          child: SafeArea(
            top: false,
            left: false,
            minimum: const EdgeInsets.fromLTRB(gap, gap, gap, gap),
            child: ListenableBuilder(
              listenable: _hud,
              builder: (context, _) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomRight,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 8,
                  children: [
                    if (!inside || _car.stalled)
                      SizedBox(
                        width: 148,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: _Dashboard(car: _car),
                        ),
                      ),
                    if (!_car.belt) _belt(),
                    if (_car case final Truck truck) _cruise(truck),
                    _ignition(),
                    _signals(const Size(44, 48)),
                    _car.isManual ? _gears() : _lever(),
                    _pedals(67, 112),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ];
  }

  Widget _map([double radius = 12]) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _MapPainter(this)),
    ),
  );

  Widget _lightView() => RepaintBoundary(
    child: CustomPaint(size: Size.infinite, painter: _WorldPainter(this)),
  );

  Widget _realView() => Stack(
    fit: StackFit.expand,
    children: [
      RealView(
        key: _realKey,
        mirrors: _mirrors,
        hybrid: widget.store.realHybrid,
        onCabin: (v) => setState(() => _realCabin = v),
        onStats: (v) => _report = v,
        session: _session,
        frame: _frame,
        view: _view.name,
        sound: _sound,
        paused: _paused || _leaving,
        onShown: () => setState(() => _realShown = true),
        onFailed: _onRealFailed,
      ),
      if (!_realShown)
        const ColoredBox(
          color: Color(0xFFC3D4DE),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                CircularProgressIndicator(),
                Text(
                  'Đang dựng cảnh',
                  style: TextStyle(color: Color(0xFF1C2130)),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _overlay(double bannerWidth, {bool map = false}) => Padding(
    padding: const EdgeInsets.all(8),
    child: Stack(
      children: [
        Align(
          alignment: Alignment.topLeft,
          // Thu nhỏ khi máy thấp hoặc chữ to, để không tràn khung nhìn.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: bannerWidth,
              child: ListenableBuilder(
                listenable: _hud,
                builder: (_, _) => _Hud(session: _session),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 6,
            children: [
              PanelButton(
                icon: Icons.pause,
                tooltip: 'Tạm dừng',
                onPressed: _adjusting ? null : _pause,
              ),
              PanelButton(
                icon: Icons.videocam_outlined,
                tooltip: 'Đổi góc nhìn',
                onPressed: _adjusting
                    ? null
                    : () => setState(
                        () => _view = _View
                            .values[(_view.index + 1) % _View.values.length],
                      ),
              ),
              if (_view == _View.driver)
                PanelButton(
                  icon: Icons.flip_outlined,
                  tooltip: 'Chỉnh gương',
                  active: _adjusting,
                  onPressed: _adjusting ? _stopAdjusting : _startAdjusting,
                ),
              if (map) SizedBox.square(dimension: 104, child: _map()),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _controls(double width) {
    final wheel = min(168.0, width * 0.4);
    final pedal = min(64.0, width * 0.155);
    // Trong khoang lái đã có đồng hồ trên táp lô.
    final gauges = _view != _View.driver || _car.stalled;
    return Padding(
      padding: const EdgeInsets.all(10),
      child: ListenableBuilder(
        listenable: _hud,
        builder: (context, _) => Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _fit(
              Alignment.bottomLeft,
              Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  _signals(),
                  SteeringWheel(
                    car: _car,
                    input: _input,
                    size: wheel,
                    repaint: _frame,
                  ),
                ],
              ),
            ),
            _fit(
              Alignment.bottomRight,
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 8,
                children: [
                  if (!_car.belt) _belt(),
                  if (_car case final Truck truck)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        _cruise(truck),
                        if (gauges) _Dashboard(car: _car),
                      ],
                    )
                  else if (gauges)
                    _Dashboard(car: _car),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [_ignition(), _gears()],
                  ),
                  _pedals(pedal, 88),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Thu nhỏ cụm nút khi máy hẹp hoặc người dùng để chữ to.
  static Widget _fit(Alignment alignment, Widget child) => Flexible(
    child: FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: child),
  );

  Widget _signals([Size size = const Size.square(48)]) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      PanelButton(
        icon: Icons.arrow_back,
        tooltip: 'Xi nhan trái',
        size: size,
        active: _car.signal == Signal.left,
        onPressed: () => _signal(Signal.left),
      ),
      PanelButton(
        icon: Icons.warning_amber_rounded,
        tooltip: 'Đèn khẩn cấp',
        size: size,
        active: _car.hazard,
        activeColor: const Color(0xFFD63A2C),
        onPressed: () {
          _car.hazard = !_car.hazard;
          _hud.value++;
        },
      ),
      PanelButton(
        icon: Icons.arrow_forward,
        tooltip: 'Xi nhan phải',
        size: size,
        active: _car.signal == Signal.right,
        onPressed: () => _signal(Signal.right),
      ),
    ],
  );

  /// Nút khởi động máy và phanh tay.
  Widget _ignition() => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      PanelButton(
        icon: Icons.power_settings_new,
        tooltip: _car.engine ? 'Tắt máy' : 'Khởi động máy',
        active: _car.engine,
        onPressed: () {
          _car.toggleEngine();
          _hud.value++;
        },
      ),
      PanelButton(
        icon: Icons.local_parking,
        tooltip: _car.handbrake ? 'Nhả phanh tay' : 'Kéo phanh tay',
        active: _car.handbrake,
        activeColor: const Color(0xFFD63A2C),
        onPressed: () {
          _car.handbrake = !_car.handbrake;
          _hud.value++;
        },
      ),
    ],
  );

  Widget _belt() => FilledButton.icon(
    onPressed: () {
      _car.belt = true;
      _hud.value++;
    },
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xFFF2C230),
      foregroundColor: const Color(0xFF15181B),
    ),
    icon: const Icon(Icons.airline_seat_recline_normal),
    label: const Text('Thắt dây'),
  );

  Widget _cruise(Truck truck) => PanelButton(
    icon: Icons.speed,
    tooltip: 'Giữ tốc độ',
    active: truck.cruise != null,
    onPressed: () => _toggleCruise(truck),
  );

  Widget _pedals(double width, double height) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 8,
    children: [
      Pedal(
        label: 'Phanh',
        color: const Color(0xFFD63A2C),
        width: width,
        height: height,
        onChanged: (v) => _input.brake = v,
      ),
      Pedal(
        label: 'Ga',
        color: const Color(0xFF2FA35C),
        width: width,
        height: height,
        onChanged: (v) => _input.gas = v,
      ),
    ],
  );

  /// Cần số tự động gọn cho cột nút hẹp của máy dọc.
  Widget _lever() => Container(
    decoration: BoxDecoration(
      color: const Color(0xE61B1E22),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (gear, text, name) in const [
          (-1, 'R', 'Số lùi'),
          (0, 'N', 'Số mo'),
          (1, 'D', 'Số tiến'),
        ])
          Tooltip(
            message: name,
            child: TextButton(
              onPressed: () => _shift(gear),
              style: TextButton.styleFrom(
                fixedSize: const Size(48, 48),
                minimumSize: const Size(48, 48),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: _car.gear == gear
                    ? const Color(0xFFF2F2EE)
                    : null,
                foregroundColor: _car.gear == gear
                    ? const Color(0xFF15181B)
                    : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(text),
            ),
          ),
      ],
    ),
  );

  Widget _gears() {
    final car = _car;
    if (car.isManual) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          PanelButton(
            icon: Icons.keyboard_arrow_down,
            tooltip: 'Về số thấp hơn',
            onPressed: car.gear > -1 ? () => _shift(car.gear - 1) : null,
          ),
          PanelButton(
            icon: Icons.keyboard_arrow_up,
            tooltip: 'Lên số cao hơn',
            onPressed: car.gear < car.topGear
                ? () => _shift(car.gear + 1)
                : null,
          ),
        ],
      );
    }
    return SegmentedButton<int>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        backgroundColor: const Color(0xE61B1E22),
        foregroundColor: Colors.white,
        selectedBackgroundColor: const Color(0xFFF2F2EE),
        selectedForegroundColor: const Color(0xFF15181B),
        side: const BorderSide(color: Color(0xFF59606A)),
        padding: EdgeInsets.zero,
      ),
      segments: const [
        ButtonSegment(value: -1, label: Text('R'), tooltip: 'Số lùi'),
        ButtonSegment(value: 0, label: Text('N'), tooltip: 'Số mo'),
        ButtonSegment(value: 1, label: Text('D'), tooltip: 'Số tiến'),
      ],
      selected: {car.gear},
      onSelectionChanged: (v) => _shift(v.first),
    );
  }
}

class _WorldPainter extends CustomPainter {
  _WorldPainter(this.state) : super(repaint: state._frame);

  final _DrivePageState state;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    final session = state._session, camera = state._camera(size);
    final inside = state._view == _View.driver;
    session.paintScene(
      session is HaulSession
          ? Scene(canvas, size, camera, fogStart: 90, fogEnd: 330)
          : Scene(canvas, size, camera),
      cab: inside,
    );
    if (inside) state._cabin.paint(canvas, size, session, state._mirrors);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WorldPainter old) => true;
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.state) : super(repaint: state._frame);

  final _DrivePageState state;

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.isEmpty) state._session.paintMap(canvas, size);
  }

  @override
  bool shouldRepaint(_MapPainter old) => true;
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.car});

  final Car car;

  @override
  Widget build(BuildContext context) {
    final hot = car.isManual && car.rpm > Car.redline;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xE61B1E22),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontSize: 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${car.kmh.round()}',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const TextSpan(text: ' km/h   Số '),
                  TextSpan(
                    text: car.gearLabel,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFF2C230),
                    ),
                  ),
                ],
              ),
            ),
            if (car.isManual)
              Text(
                car.stalled ? 'Chết máy' : '${car.rpm ~/ 100 * 100} vòng/phút',
                style: TextStyle(
                  color: hot || car.stalled
                      ? const Color(0xFFFF7A6B)
                      : Colors.white70,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bảng tên bài, điểm và lỗi vừa mắc.
class _Hud extends StatelessWidget {
  const _Hud({required this.session});

  final DriveSession session;

  @override
  Widget build(BuildContext context) {
    final status = session.status;
    final recent = session.events
        .where((e) => session.time - e.time < 3.5)
        .toList()
        .reversed
        .take(2);
    const white = Colors.white;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: BoxDecoration(
            color: Color(status.alert ? 0xFFC62F24 : 0xFF0B57A4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: white, width: 2),
          ),
          child: Row(
            spacing: 10,
            children: [
              if (status.number != null)
                Text(
                  '${status.number}',
                  style: const TextStyle(
                    color: Color(0xFFF9C531),
                    fontSize: 34,
                    height: 1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.title,
                      style: const TextStyle(
                        color: white,
                        fontSize: 17,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      status.hint,
                      style: const TextStyle(color: white, height: 1.2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _Chip(
              session is HaulSession
                  ? 'Hàng ${session.score}%'
                  : '${session.score} điểm',
            ),
            if (session is! HaulSession) _Chip(formatDuration(session.time)),
            if (status.lamp case final lamp?) _Lamp(lamp),
            if (status.chip case final chip?) _Chip(chip),
          ],
        ),
        for (final event in recent)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Color(event.points > 0 ? 0xFFC62F24 : 0xFF23272C),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              event.points > 0 ? '−${event.points}  ${event.text}' : event.text,
              style: const TextStyle(color: white, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xF2FFFFFF),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Color(0xFF15181B),
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _Lamp extends StatelessWidget {
  const _Lamp(this.lamp);

  final LampColor lamp;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (lamp) {
      LampColor.red => ('Đèn đỏ', 0xFFD63A2C),
      LampColor.yellow => ('Đèn vàng', 0xFFB87A00),
      LampColor.green => ('Đèn xanh', 0xFF1F8A4C),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Color(color),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

String formatDuration(double seconds) {
  final s = seconds.floor();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
