import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models.dart';
import 'speech_service.dart';

/// Đọc lần lượt các câu hỏi. Tách khỏi giao diện để đọc tiếp được khi màn hình
/// tắt.
class ListenPlayer extends ChangeNotifier {
  ListenPlayer({
    required this.questions,
    required this.speech,
    int start = 0,
    this.onQuestion,
  }) : _index = start;

  static const _thinkTime = Duration(seconds: 3);

  final List<Question> questions;
  final SpeechService speech;

  /// Gọi mỗi khi chuyển sang câu khác, để nhớ chỗ đang nghe.
  final ValueChanged<Question>? onQuestion;

  int _index;
  bool _reveal = false;
  bool _playing = false;
  bool _disposed = false;

  /// Tăng mỗi khi dừng hoặc đổi câu, để lượt đọc cũ tự kết thúc.
  int _run = 0;

  int get index => _index;
  Question get question => questions[_index];
  bool get reveal => _reveal;
  bool get playing => _playing;

  void play() {
    if (_playing || _disposed) return;
    _playing = true;
    notifyListeners();
    unawaited(_loop(++_run));
  }

  void pause() {
    if (!_playing) return;
    _run++;
    _playing = false;
    unawaited(speech.stop());
    notifyListeners();
  }

  void next() => _go(_index + 1);
  void previous() => _go(_index - 1);

  /// Đọc lại câu đang nghe, để nghe ngay giọng vừa đổi.
  void restart() => _go(_index);

  Future<void> _go(int index) async {
    if (_disposed || index < 0 || index >= questions.length) return;
    final run = ++_run;
    _moveTo(index);
    // Đợi dừng hẳn, nếu không lệnh dừng có thể cắt luôn câu mới.
    await speech.stop();
    if (_playing && run == _run) unawaited(_loop(run));
  }

  void _moveTo(int index) {
    _index = index;
    _reveal = false;
    onQuestion?.call(question);
    notifyListeners();
  }

  Future<void> _loop(int run) async {
    bool active() => !_disposed && run == _run;
    while (active()) {
      final q = question;
      _reveal = false;
      notifyListeners();
      for (final part in [
        q.text,
        if (q.imageDescription case final text?) 'Hình: $text',
        for (final (i, option) in q.options.indexed) '${i + 1}. $option',
      ]) {
        await _speak(part);
        if (!active()) return;
      }
      await Future<void>.delayed(_thinkTime);
      if (!active()) return;
      _reveal = true;
      notifyListeners();
      await _speak('Đáp án đúng: ${q.answer + 1}. ${q.options[q.answer]}');
      if (!active()) return;
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!active()) return;
      if (_index == questions.length - 1) {
        // Hết danh sách: lần nghe sau bắt đầu lại từ đầu.
        pause();
        _moveTo(0);
        return;
      }
      _moveTo(_index + 1);
    }
  }

  /// Bộ đọc của máy đôi khi lỗi mà không báo xong. Quá thời gian thì đọc tiếp
  /// phần sau, để không đứng im khi màn hình đang tắt.
  Future<void> _speak(String text) => speech
      .speak(text)
      .timeout(
        Duration(seconds: 15, milliseconds: text.length * 250),
        onTimeout: speech.stop,
      );

  @override
  void dispose() {
    _disposed = true;
    _run++;
    unawaited(speech.dispose());
    super.dispose();
  }
}
