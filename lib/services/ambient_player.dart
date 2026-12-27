import 'package:flutter/foundation.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

import '../data/ambient.dart';

/// Phát lặp lại một âm nền.
class AmbientPlayer {
  /// Thay được trong test.
  static AmbientPlayer Function() create = AmbientPlayer.new;

  // Chỉ tạo khi cần, vì đa số người học không bật âm nền. Mỗi âm một bộ phát
  // riêng: just_audio có thể phát lại âm cũ nếu nạp âm mới vào bộ phát cũ.
  AudioPlayer? _player;
  AmbientSound _loaded = AmbientSound.off;
  bool _on = false;

  /// Trả về false nếu máy không phát được.
  Future<bool> play(AmbientSound sound, double volume) async {
    _on = true;
    if (_loaded != sound) {
      _loaded = sound;
      _player?.dispose().ignore();
      _player = null;
    }
    final isNew = _player == null;
    AudioPlayer? player;
    try {
      player = _player ??= AudioPlayer();
      await player.setVolume(volume);
      if (isNew) {
        await player.setLoopMode(LoopMode.one);
        await player.setAsset(sound.asset!);
      }
      // Người dùng đã đổi âm khác, tắt âm hoặc đóng trang khi đang tải.
      if (_player != player || !_on) return true;
      // Lệnh play chỉ hoàn tất khi dừng, nên không đợi.
      player.play().ignore();
      return true;
    } catch (e) {
      if (_player != player) return true;
      debugPrint('Không phát được âm nền: $e');
      _player = null;
      _loaded = AmbientSound.off;
      player?.dispose().ignore();
      return false;
    }
  }

  Future<void> setVolume(double volume) async => _player?.setVolume(volume);

  Future<void> pause() async {
    _on = false;
    await _player?.pause();
  }

  Future<void> dispose() async {
    final player = _player;
    if (player == null) return;
    _player = null;
    await player.dispose();
    // Trả quyền phát âm thanh cho app khác, ví dụ app nghe nhạc.
    await (await AudioSession.instance).setActive(false);
  }
}
