import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../services/listen_background.dart';
import '../services/listen_player.dart';
import '../services/speech_service.dart';
import 'ambient_button.dart';
import 'question_view.dart';

/// Nghe câu hỏi, lời tả hình và đáp án lần lượt, cả khi màn hình tắt. Nghe
/// không tính là đã trả lời, nên không làm thay đổi tiến độ.
class ListenPage extends StatefulWidget {
  const ListenPage({
    super.key,
    required this.questions,
    this.speech,
    this.background = true,
  });

  final List<Question> questions;
  final SpeechService? speech;

  /// Cho đọc tiếp khi màn hình tắt.
  final bool background;

  @override
  State<ListenPage> createState() => _ListenPageState();
}

class _ListenPageState extends State<ListenPage> {
  late final ListenPlayer _player;
  ListenBackground? _background;
  bool _started = false;
  bool _missingVoice = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final state = AppScope.of(context);
    final last = state.lastListened;
    final start = widget.questions.indexWhere((q) => q.id == last);
    _player = ListenPlayer(
      questions: widget.questions,
      speech: widget.speech ?? SpeechService(),
      start: start < 0 ? 0 : start,
      onQuestion: (q) => state.lastListened = q.id,
    )..addListener(_syncScreen);
    _player.speech.theta = state.thetaVoice;
    unawaited(_start());
  }

  Future<void> _start() async {
    final ready = await _player.speech.prepare();
    if (!mounted) return;
    if (!ready) return setState(() => _missingVoice = true);
    if (widget.background) {
      final background = await ListenBackground.instance();
      if (!mounted) return;
      _background = background?..attach(_player);
    }
    _player.play();
  }

  void _setTheta(bool on) {
    AppScope.read(context).thetaVoice = on;
    _player.speech.theta = on;
    _player.restart();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            on
                ? 'Hai tai nghe giọng lệch nhau 6 Hz. Hãy đeo tai nghe hai '
                      'bên; nghe bằng loa giọng sẽ bị rung.'
                : 'Đã về giọng đọc thường.',
          ),
        ),
      );
  }

  bool _screenOn = false;

  /// Giữ màn hình sáng khi đang đọc; người dùng vẫn tắt được bằng nút nguồn.
  void _syncScreen() {
    if (_player.playing == _screenOn) return;
    _screenOn = _player.playing;
    unawaited(WakelockPlus.toggle(enable: _screenOn));
  }

  @override
  void dispose() {
    _background?.detach(_player);
    _player.dispose();
    if (_screenOn) unawaited(WakelockPlus.disable());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _player,
    builder: (context, _) => _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final state = AppScope.of(context);
    final question = _player.question;
    final playing = _player.playing;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nghe câu hỏi'),
        actions: [
          if (!_missingVoice)
            AmbientButton(active: playing, background: widget.background),
        ],
      ),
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
              title: 'Câu ${_player.index + 1}/${widget.questions.length}',
              critical: question.isCritical(state.license),
              selected: null,
              reveal: _player.reveal,
              showImageDescription: true,
              onSelect: null,
            ),
      bottomNavigationBar: _missingVoice
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('Giọng đọc 6 Hz'),
                      selected: state.thetaVoice,
                      onSelected: _setTheta,
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 24,
                      children: [
                        IconButton(
                          tooltip: 'Câu trước',
                          icon: const Icon(Icons.skip_previous),
                          onPressed: _player.previous,
                        ),
                        IconButton.filled(
                          tooltip: playing ? 'Tạm dừng' : 'Nghe tiếp',
                          iconSize: 32,
                          icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                          onPressed: playing ? _player.pause : _player.play,
                        ),
                        IconButton(
                          tooltip: 'Câu sau',
                          icon: const Icon(Icons.skip_next),
                          onPressed: _player.next,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
