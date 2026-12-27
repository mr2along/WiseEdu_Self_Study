import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../study/study_plan.dart';
import 'ambient_button.dart';
import 'question_view.dart';

/// Buổi học hôm nay: người học trả lời, app chấm rồi tự sang câu kế tiếp.
class AutoStudyPage extends StatefulWidget {
  const AutoStudyPage({super.key, required this.questions});

  final List<Question> questions;

  @override
  State<AutoStudyPage> createState() => _AutoStudyPageState();
}

class _AutoStudyPageState extends State<AutoStudyPage> {
  static const _afterCorrect = Duration(seconds: 2);
  // Câu sai dừng lâu hơn để kịp đọc đáp án đúng.
  static const _afterWrong = Duration(seconds: 6);

  late final StudySession _session = StudySession(widget.questions);
  Timer? _timer;
  int? _choice;
  bool _auto = true;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _answer(Question question, int choice) {
    AppScope.read(context).recordAnswer(question, choice);
    setState(() => _choice = choice);
    if (_auto) _schedule();
  }

  void _schedule() {
    final correct = _choice == _session.current?.answer;
    _timer = Timer(correct ? _afterCorrect : _afterWrong, _next);
  }

  void _next() {
    _timer?.cancel();
    final question = _session.current;
    if (question == null || _choice == null) return;
    setState(() {
      _session.answered(correct: _choice == question.answer);
      _choice = null;
    });
  }

  void _toggleAuto() {
    setState(() => _auto = !_auto);
    _timer?.cancel();
    if (_auto && _choice != null) _schedule();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final question = _session.current;
    final choice = _choice;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Học hôm nay'),
        actions: [
          const AmbientButton(),
          if (question != null)
            IconButton(
              tooltip: _auto ? 'Tắt tự chuyển câu' : 'Bật tự chuyển câu',
              icon: Icon(_auto ? Icons.pause : Icons.play_arrow),
              onPressed: _toggleAuto,
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(value: _session.done / _session.total),
        ),
      ),
      body: question == null
          ? _Finished(total: _session.total)
          : QuestionView(
              // Khóa theo câu để vị trí cuộn không giữ lại từ câu trước.
              key: ValueKey((question.id, _session.done)),
              question: question,
              title:
                  'Đã xong ${_session.done}/${_session.total} · '
                  '${question.chapter.shortTitle}',
              critical: question.isCritical(state.license),
              selected: choice,
              reveal: choice != null,
              onSelect: choice != null ? null : (i) => _answer(question, i),
            ),
      bottomNavigationBar: question == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  onPressed: choice == null ? null : _next,
                  child: Text(
                    choice == null
                        ? 'Chọn một đáp án'
                        : choice == question.answer
                        ? 'Câu tiếp theo'
                        : 'Đã hiểu, câu này sẽ quay lại',
                  ),
                ),
              ),
            ),
    );
  }
}

class _Finished extends StatelessWidget {
  const _Finished({required this.total});

  final int total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Xong bài hôm nay',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          'Bạn đã trả lời đúng cả $total câu. Câu nào đến hạn ôn sẽ tự xuất '
          'hiện trong bài của những ngày tới.',
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Về trang chính'),
        ),
      ],
    ),
  );
}
