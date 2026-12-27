import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../exam/exam.dart';
import 'exam_result_page.dart';
import 'question_view.dart';

/// Thi thử tính giờ. Không có quảng cáo và không chấm cho đến khi nộp bài.
class ExamPage extends StatefulWidget {
  const ExamPage({super.key, required this.exam});

  final Exam exam;

  @override
  State<ExamPage> createState() => _ExamPageState();
}

class _ExamPageState extends State<ExamPage> with WidgetsBindingObserver {
  final PageController _controller = PageController();
  final Map<int, int> _answers = {};
  // Tính theo giờ kết thúc để đồng hồ vẫn đúng khi app bị đưa xuống nền.
  late final DateTime _deadline = DateTime.now().add(widget.exam.duration);
  late Duration _left = widget.exam.duration;
  Timer? _timer;
  int _index = 0;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _deadline;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  void _tick() {
    if (_submitted) return;
    final left = _deadline.difference(DateTime.now());
    if (left <= Duration.zero) return _submit();
    setState(() => _left = left);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_submitted) return;
    _submitted = true;
    _timer?.cancel();
    final result = widget.exam.grade(_answers);
    AppScope.read(context).recordExam(widget.exam, result, _answers);
    final navigator = Navigator.of(context);
    // Đóng hộp thoại hoặc bảng câu hỏi đang mở trên trang thi khi hết giờ.
    navigator.popUntil((route) => route == ModalRoute.of(context));
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ExamResultPage(
          exam: widget.exam,
          result: result,
          answers: _answers,
        ),
      ),
    );
  }

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Làm tiếp'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _askSubmit() async {
    final blank = widget.exam.questions.length - _answers.length;
    final ok = await _confirm(
      'Nộp bài?',
      blank == 0
          ? 'Bạn đã trả lời hết các câu.'
          : 'Còn $blank câu chưa trả lời. Câu bỏ trống tính là sai.',
      'Nộp bài',
    );
    if (ok && mounted) _submit();
  }

  Future<void> _askLeave() async {
    final ok = await _confirm(
      'Bỏ bài thi này?',
      'Bài đang làm sẽ không được lưu.',
      'Bỏ bài thi',
    );
    if (ok && mounted && !_submitted) {
      _submitted = true;
      Navigator.pop(context);
    }
  }

  void _showGrid() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        shrinkWrap: true,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 56,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        itemCount: widget.exam.questions.length,
        itemBuilder: (context, i) {
          final done = _answers.containsKey(widget.exam.questions[i].id);
          void open() {
            Navigator.pop(context);
            _controller.jumpToPage(i);
          }

          final label = Text('${i + 1}');
          const style = ButtonStyle(
            padding: WidgetStatePropertyAll(EdgeInsets.zero),
          );
          return Semantics(
            label: done ? 'Đã trả lời' : 'Chưa trả lời',
            child: done
                ? FilledButton(onPressed: open, style: style, child: label)
                : OutlinedButton(onPressed: open, style: style, child: label),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exam = widget.exam;
    final scheme = Theme.of(context).colorScheme;
    final minutes = _left.inMinutes.toString().padLeft(2, '0');
    final seconds = (_left.inSeconds % 60).toString().padLeft(2, '0');
    final last = _index == exam.questions.length - 1;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            '$minutes:$seconds',
            style: TextStyle(
              fontFeatures: const [FontFeature.tabularFigures()],
              color: _left.inSeconds < 60 ? scheme.error : null,
            ),
          ),
          actions: [
            TextButton(onPressed: _askSubmit, child: const Text('Nộp bài')),
            const SizedBox(width: 8),
          ],
        ),
        body: PageView.builder(
          controller: _controller,
          itemCount: exam.questions.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) {
            final q = exam.questions[i];
            return QuestionView(
              question: q,
              title: 'Câu ${i + 1}/${exam.questions.length}',
              selected: _answers[q.id],
              reveal: false,
              onSelect: (value) => setState(() => _answers[q.id] = value),
            );
          },
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _showGrid,
                    icon: const Icon(Icons.grid_view, size: 18),
                    label: Text('${_answers.length}/${exam.questions.length}'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: last
                        ? _askSubmit
                        : () => _controller.nextPage(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                          ),
                    child: Text(last ? 'Nộp bài' : 'Câu sau'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
