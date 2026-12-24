import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../services/speech_service.dart';
import 'question_view.dart';

/// Nghe câu hỏi và đáp án lần lượt. Nghe không tính là đã trả lời, nên không
/// làm thay đổi tiến độ.
class ListenPage extends StatefulWidget {
  const ListenPage({super.key, required this.questions, this.speech});

  final List<Question> questions;
  final SpeechService? speech;

  @override
  State<ListenPage> createState() => _ListenPageState();
}

class _ListenPageState extends State<ListenPage> with WidgetsBindingObserver {
  static const _thinkTime = Duration(seconds: 3);

  late final SpeechService _speech = widget.speech ?? SpeechService();
  int _index = 0;
  bool _reveal = false;
  bool _playing = false;
  bool _missingVoice = false;

  /// Tăng mỗi khi dừng hoặc đổi câu, để lượt đọc cũ tự kết thúc.
  int _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  Future<void> _start() async {
    final ready = await _speech.prepare();
    if (!mounted) return;
    if (!ready) return setState(() => _missingVoice = true);
    _play();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _playing) _pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _run++;
    unawaited(_speech.stop());
    unawaited(WakelockPlus.disable());
    super.dispose();
  }

  void _play() {
    unawaited(WakelockPlus.enable());
    setState(() => _playing = true);
    unawaited(_loop(++_run));
  }

  void _pause() {
    _run++;
    unawaited(_speech.stop());
    unawaited(WakelockPlus.disable());
    setState(() => _playing = false);
  }

  void _go(int index) {
    if (index < 0 || index >= widget.questions.length) return;
    final playing = _playing;
    _run++;
    unawaited(_speech.stop());
    setState(() {
      _index = index;
      _reveal = false;
    });
    if (playing) _play();
  }

  Future<void> _loop(int run) async {
    bool active() => mounted && run == _run;
    while (active()) {
      final q = widget.questions[_index];
      setState(() => _reveal = false);
      await _speech.speak(q.text);
      for (var i = 0; i < q.options.length && active(); i++) {
        await _speech.speak('${i + 1}. ${q.options[i]}');
      }
      if (!active()) return;
      await Future<void>.delayed(_thinkTime);
      if (!active()) return;
      setState(() => _reveal = true);
      await _speech.speak(
        'Đáp án đúng: ${q.answer + 1}. ${q.options[q.answer]}',
      );
      if (!active()) return;
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!active()) return;
      if (_index == widget.questions.length - 1) return _pause();
      setState(() => _index++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final question = widget.questions[_index];
    return Scaffold(
      appBar: AppBar(title: const Text('Nghe câu hỏi')),
      body: _missingVoice
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Máy chưa có giọng đọc tiếng Việt. Vào Cài đặt của điện thoại, '
                'tìm "Chuyển văn bản thành giọng nói", tải tiếng Việt rồi mở '
                'lại phần này.',
              ),
            )
          : QuestionView(
              key: ValueKey(question.id),
              question: question,
              title: 'Câu ${_index + 1}/${widget.questions.length}',
              critical: question.isCritical(state.license),
              selected: null,
              reveal: _reveal,
              onSelect: null,
            ),
      bottomNavigationBar: _missingVoice
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 24,
                  children: [
                    IconButton(
                      tooltip: 'Câu trước',
                      icon: const Icon(Icons.skip_previous),
                      onPressed: () => _go(_index - 1),
                    ),
                    IconButton.filled(
                      tooltip: _playing ? 'Tạm dừng' : 'Nghe tiếp',
                      iconSize: 32,
                      icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                      onPressed: _playing ? _pause : _play,
                    ),
                    IconButton(
                      tooltip: 'Câu sau',
                      icon: const Icon(Icons.skip_next),
                      onPressed: () => _go(_index + 1),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
