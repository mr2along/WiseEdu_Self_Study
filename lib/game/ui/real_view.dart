import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../live_state.dart';
import '../session.dart';
import '../world_recorder.dart';

/// Khung nhìn chân thật, dựng bằng WebGL trong WebView.
///
/// Chỉ lo phần hình và tiếng. Xe chạy và chấm điểm vẫn ở [DriveSession].
/// Mã nguồn trang nằm ở tool/real_view, bản đóng gói ở assets/real.
class RealView extends StatefulWidget {
  const RealView({
    super.key,
    required this.session,
    required this.frame,
    required this.view,
    required this.sound,
    required this.paused,
    required this.onShown,
    required this.onFailed,
  });

  final DriveSession session;

  /// Báo mỗi khi [session] vừa chạy thêm một khung hình.
  final Listenable frame;

  /// Góc nhìn: chase, top hoặc driver.
  final String view;
  final bool sound;
  final bool paused;
  final VoidCallback onShown;

  /// Máy không dựng được, hoặc dựng quá chậm.
  final ValueChanged<RealViewFailure> onFailed;

  static bool get supported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      WebViewPlatform.instance != null;

  @override
  State<RealView> createState() => _RealViewState();
}

enum RealViewFailure { slow, broken }

class _RealViewState extends State<RealView> {
  /// Quá lâu mà chưa có hình đầu tiên thì coi như máy không dựng được.
  /// Máy ảo không có GPU cần lâu hơn nên đặt được khi build.
  static const _patience = Duration(
    seconds: int.fromEnvironment('REAL_PATIENCE', defaultValue: 45),
  );

  late final WebViewController _web;
  late final Timer _deadline;
  bool _ready = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _deadline = Timer(_patience, () => _fail(RealViewFailure.broken));
    _web = WebViewController();
    widget.frame.addListener(_sendState);
    unawaited(_open().catchError((_) => _fail(RealViewFailure.broken)));
  }

  Future<void> _open() async {
    final platform = _web.platform;
    if (platform is AndroidWebViewController) {
      // Tiếng động cơ phát theo trạng thái xe, không chờ chạm vào trang.
      await platform.setMediaPlaybackRequiresUserGesture(false);
    }
    await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _web.setBackgroundColor(const Color(0xFFC3D4DE));
    await _web.addJavaScriptChannel(
      'RealHost',
      onMessageReceived: (m) => _onMessage(m.message),
    );
    await _web.loadFlutterAsset('assets/real/index.html');
  }

  void _onMessage(String message) {
    debugPrint('RealView: $message');
    if (!mounted || _done) return;
    switch (message) {
      case 'loaded':
        _run('Real.world(${WorldRecorder.encode(widget.session)})');
      case 'ready':
        _ready = true;
        _sendOptions();
        _sendState();
      case 'shown':
        _deadline.cancel();
        widget.onShown();
      case 'slow':
        _fail(RealViewFailure.slow);
      default:
        if (message.startsWith('error')) _fail(RealViewFailure.broken);
    }
  }

  void _fail(RealViewFailure failure) {
    if (!mounted || _done) return;
    _done = true;
    widget.onFailed(failure);
  }

  void _run(String script) =>
      unawaited(_web.runJavaScript(script).catchError((_) {}));

  void _sendState() {
    if (_ready) _run('Real.state(${LiveState.encode(widget.session)})');
  }

  void _sendOptions() {
    if (!_ready) return;
    _run(
      'Real.view("${widget.view}");Real.pause(${widget.paused});'
      'Real.sound(${widget.sound})',
    );
  }

  @override
  void didUpdateWidget(RealView old) {
    super.didUpdateWidget(old);
    if (old.frame != widget.frame) {
      old.frame.removeListener(_sendState);
      widget.frame.addListener(_sendState);
    }
    if (old.view != widget.view ||
        old.sound != widget.sound ||
        old.paused != widget.paused) {
      _sendOptions();
    }
  }

  @override
  void dispose() {
    _deadline.cancel();
    widget.frame.removeListener(_sendState);
    // Dừng hình và tiếng ngay, không chờ WebView được thu hồi.
    _run('Real.pause(true)');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: WebViewWidget(controller: _web));
}
