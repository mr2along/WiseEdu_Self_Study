import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';

import 'listen_player.dart';

/// Giữ [ListenPlayer] chạy khi màn hình tắt và hiện nút điều khiển ở màn hình
/// khóa. Android chỉ cho chạy nền khi có thông báo phát âm thanh này.
class ListenBackground extends BaseAudioHandler {
  ListenBackground._();

  /// Tạm dừng lâu hơn mức này thì gỡ thông báo để máy được ngủ.
  static const _idleAfter = Duration(minutes: 10);

  static Future<ListenBackground?>? _instance;

  /// Trả về null nếu nền tảng không hỗ trợ; khi đó vẫn nghe được lúc mở app.
  static Future<ListenBackground?> instance() => _instance ??= _create();

  static Future<ListenBackground?> _create() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final handler = await AudioService.init(
        builder: ListenBackground._,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'vn.wiseedu.gplx_tuhoc.listen',
          androidNotificationChannelName: 'Nghe câu hỏi',
          androidNotificationIcon: 'drawable/ic_stat_listen',
          // Android 12 trở lên không cho mở lại dịch vụ từ nền, nên giữ nguyên
          // dịch vụ khi tạm dừng.
          androidStopForegroundOnPause: false,
        ),
      );
      await handler._listenToSession();
      return handler;
    } catch (e) {
      debugPrint('Không bật được chế độ nghe nền: $e');
      return null;
    }
  }

  late final AudioSession _session;
  ListenPlayer? _player;
  Timer? _idleTimer;
  bool _wasPlaying = false;

  /// Đang dừng vì cuộc gọi hoặc app khác, sẽ tự đọc tiếp.
  bool _interrupted = false;

  Future<void> _listenToSession() async {
    _session = await AudioSession.instance;
    await _session.configure(const AudioSessionConfiguration.speech());
    _session.interruptionEventStream.listen((event) {
      final player = _player;
      if (player == null) return;
      if (event.begin) {
        if (!player.playing) return;
        player.pause();
        _interrupted = event.type != AudioInterruptionType.unknown;
      } else if (_interrupted) {
        _interrupted = false;
        player.play();
      }
    });
    // Rút tai nghe thì dừng, tránh phát ra loa ngoài.
    _session.becomingNoisyEventStream.listen((_) => _player?.pause());
  }

  void attach(ListenPlayer player) {
    _player?.removeListener(_update);
    _player = player..addListener(_update);
    _update();
  }

  void detach(ListenPlayer player) {
    if (_player != player) return;
    player.removeListener(_update);
    _player = null;
    _wasPlaying = false;
    _interrupted = false;
    _close();
  }

  void _close() {
    _idleTimer?.cancel();
    playbackState.add(PlaybackState());
    unawaited(_session.setActive(false));
  }

  void _update() {
    final player = _player!;
    final question = player.question;
    final title = 'Câu ${player.index + 1}/${player.questions.length}';
    if (mediaItem.value case final item
        when item?.id != '${question.id}' || item?.title != title) {
      mediaItem.add(
        MediaItem(id: '${question.id}', title: title, artist: question.text),
      );
    }
    if (player.playing != _wasPlaying) {
      _wasPlaying = player.playing;
      _idleTimer?.cancel();
      if (player.playing) {
        _interrupted = false;
        unawaited(_session.setActive(true));
      } else {
        _idleTimer = Timer(_idleAfter, _close);
      }
    } else if (playbackState.value.playing == player.playing) {
      return;
    }
    playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.ready,
        playing: player.playing,
        controls: [
          MediaControl.skipToPrevious,
          player.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        androidCompactActionIndices: const [0, 1, 2],
      ),
    );
  }

  @override
  Future<void> play() async => _player?.play();

  @override
  Future<void> pause() async {
    _interrupted = false;
    _player?.pause();
  }

  @override
  Future<void> stop() async {
    _player?.pause();
    _close();
  }

  @override
  Future<void> skipToNext() async => _player?.next();

  @override
  Future<void> skipToPrevious() async => _player?.previous();

  /// Người dùng vuốt bỏ app khỏi danh sách gần đây.
  @override
  Future<void> onTaskRemoved() => stop();
}
