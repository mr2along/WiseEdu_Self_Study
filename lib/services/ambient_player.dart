import 'package:flutter/foundation.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

import '../data/ambient.dart';

/// Phát lặp lại một âm nền.
class AmbientPlayer {
  /// Thay được trong test.
  static AmbientPlayer Function() create = AmbientPlayer.new;

  // Chỉ tạo khi cần, vì đa số người học không bật âm nền.
  AudioPlayer? _player;
  AmbientSound _loaded = AmbientSound.off;

  /// Trả về false nếu máy không phát được.
  Future<bool> play(AmbientSound sound, double volume) async {
    try {
      final player = _player ??= AudioPlayer();
      await player.setVolume(volume);
      if (_loaded != sound) {
        _loaded = sound;
        await player.setAsset(sound.asset!);
        await player.setLoopMode(LoopMode.one);
      }
      // Lệnh play chỉ hoàn tất khi dừng, nên không đợi.
      player.play().ignore();
      return true;
    } on PlayerInterruptedException {
      // Người dùng đổi âm khác khi đang tải.
      return true;
    } catch (e) {
      debugPrint('Không phát được âm nền: $e');
      _loaded = AmbientSound.off;
      return false;
    }
  }

  Future<void> setVolume(double volume) async => _player?.setVolume(volume);

  Future<void> pause() async => _player?.pause();

  Future<void> dispose() async {
    final player = _player;
    if (player == null) return;
    _player = null;
    await player.dispose();
    // Trả quyền phát âm thanh cho app khác, ví dụ app nghe nhạc.
    await (await AudioSession.instance).setActive(false);
  }
}
