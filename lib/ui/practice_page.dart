import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import 'ambient_button.dart';
import 'question_view.dart';

/// Ôn từng câu, chấm ngay sau khi chọn.
class PracticePage extends StatefulWidget {
  const PracticePage({super.key, required this.title, required this.questions});

  final String title;

  /// Danh sách cố định khi mở trang, để câu không biến mất lúc vừa trả lời đúng.
  final List<Question> questions;

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage> {
  late final PageController _controller;
  final Map<int, int> _choices = {};
  late int _index;

  @override
  void initState() {
    super.initState();
    // Mở ở câu đầu tiên chưa làm.
    final state = AppScope.read(context);
    final next = widget.questions.indexWhere(
      (q) => state.lastResult(q.id) == null,
    );
    _index = next < 0 ? 0 : next;
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int index) => _controller.animateToPage(
    index,
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final questions = widget.questions;
    final current = questions[_index];
    final saved = state.isSaved(current.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          const AmbientButton(),
          IconButton(
            tooltip: saved ? 'Bỏ lưu câu này' : 'Lưu câu này',
            icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
            onPressed: () => state.toggleSaved(current.id),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_index + 1) / questions.length,
          ),
        ),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: questions.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) {
          final q = questions[i];
          final choice = _choices[q.id];
          return QuestionView(
            question: q,
            title: 'Câu ${i + 1}/${questions.length}',
            critical: q.isCritical(state.license),
            selected: choice,
            reveal: choice != null,
            onSelect: choice != null
                ? null
                : (value) {
                    setState(() => _choices[q.id] = value);
                    state.recordAnswer(q, value);
                  },
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _index == 0 ? null : () => _go(_index - 1),
                  child: const Text('Câu trước'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _index == questions.length - 1
                      ? () => Navigator.pop(context)
                      : () => _go(_index + 1),
                  child: Text(
                    _index == questions.length - 1 ? 'Xong' : 'Câu sau',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
