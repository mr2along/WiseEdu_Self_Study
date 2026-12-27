import 'package:material_ui/material_ui.dart';

import '../exam/exam.dart';
import '../services/services.dart';
import 'question_view.dart';
import 'theme.dart';

class ExamResultPage extends StatelessWidget {
  const ExamResultPage({
    super.key,
    required this.exam,
    required this.result,
    required this.answers,
  });

  final Exam exam;
  final ExamResult result;
  final Map<int, int> answers;

  String get _reason {
    if (result.passed) return 'Bạn đủ điểm đạt cho hạng ${exam.license.label}.';
    if (result.failedCritical && result.correct >= exam.passMark) {
      return 'Bạn đủ điểm nhưng sai câu điểm liệt, nên vẫn trượt.';
    }
    return 'Cần đúng ít nhất ${exam.passMark} câu để đạt.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = result.passed
        ? theme.colorScheme.correct
        : theme.colorScheme.error;
    final wrong = result.wrongIds.toSet();
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) Services.of(context).ads.showAfterExam();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Kết quả thi thử')),
        body: ListView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.passed ? 'Đạt' : 'Chưa đạt',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Đúng ${result.correct}/${result.total} câu',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(_reason),
                  const SizedBox(height: 24),
                  Text('Xem lại bài', style: theme.textTheme.titleMedium),
                ],
              ),
            ),
            for (final (i, q) in exam.questions.indexed)
              ListTile(
                leading: wrong.contains(q.id)
                    ? Icon(
                        Icons.cancel,
                        color: theme.colorScheme.error,
                        semanticLabel: 'Sai',
                      )
                    : Icon(
                        Icons.check_circle,
                        color: theme.colorScheme.correct,
                        semanticLabel: 'Đúng',
                      ),
                title: Text(
                  'Câu ${i + 1}. ${q.text}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: exam.criticalIds.contains(q.id)
                    ? const Text('Câu điểm liệt')
                    : null,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: Text('Câu ${i + 1}')),
                      body: QuestionView(
                        question: q,
                        title: q.chapter.title,
                        critical: exam.criticalIds.contains(q.id),
                        selected: answers[q.id],
                        reveal: true,
                        onSelect: null,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
