import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Đọc tiếng Việt bằng giọng có sẵn trên máy.
class SpeechService {
  final FlutterTts _tts = FlutterTts();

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
    await _tts.speak(text, focus: true);
  }

  Future<void> stop() async {
    await _tts.stop();
  }
}
