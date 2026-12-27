import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';

import 'theta_voice.dart';

/// Đọc tiếng Việt bằng giọng có sẵn trên máy.
class SpeechService {
  final FlutterTts _tts = FlutterTts();

  /// Đọc bằng giọng lệch 6 Hz giữa hai tai, xem [thetaVoice].
  bool theta = false;

  AudioPlayer? _player;
  int _files = 0;

  /// Hoàn tất khi có lệnh [stop], vì bộ đọc không báo lại khi đang ghi file.
  Completer<void> _stopped = Completer();

  /// Trả về false nếu máy chưa có giọng đọc tiếng Việt.
  Future<bool> prepare() async {
    try {
      if (await _tts.isLanguageAvailable('vi-VN') != true) return false;
      await _tts.setLanguage('vi-VN');
      await _tts.awaitSpeakCompletion(true);
      return true;
    } catch (e) {
      debugPrint('Không dùng được giọng đọc: $e');
      return false;
    }
  }

  /// Hoàn tất khi đọc xong hoặc khi bị [stop].
  Future<void> speak(String text) async {
    final stopped = _stopped = Completer();
    if (theta && !kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final done = await _speakTheta(text, stopped);
      if (done || stopped.isCompleted) return;
      // Máy không xử lý được giọng thì đọc bằng giọng thường.
    }
    await _tts.speak(text);
  }

  Future<bool> _speakTheta(String text, Completer<void> stopped) async {
    final path = '${Directory.systemTemp.path}/giong-${_files++ % 2}.wav';
    final file = File(path);
    try {
      if (await file.exists()) await file.delete();
      await _tts.awaitSynthCompletion(true);
      await Future.any([
        _tts.synthesizeToFile(text, path, true),
        stopped.future,
      ]).timeout(const Duration(seconds: 12));
      if (stopped.isCompleted) return true;
      final voice = await compute(thetaVoice, await file.readAsBytes());
      if (stopped.isCompleted) return true;
      if (voice == null) return false;
      await file.writeAsBytes(voice);
      // Phần nghe tự xử lý cuộc gọi và quyền phát âm thanh.
      final player = _player ??= AudioPlayer(
        handleInterruptions: false,
        handleAudioSessionActivation: false,
      );
      await player.setFilePath(path);
      if (stopped.isCompleted) return true;
      await player.play();
      await player.pause();
      return true;
    } catch (e) {
      if (stopped.isCompleted) return true;
      debugPrint('Không tạo được giọng 6 Hz: $e');
      await _tts.stop();
      return false;
    }
  }

  Future<void> stop() async {
    if (!_stopped.isCompleted) _stopped.complete();
    await _player?.pause();
    await _tts.stop();
  }

  Future<void> dispose() async {
    await stop();
    await _player?.dispose();
    _player = null;
  }
}
