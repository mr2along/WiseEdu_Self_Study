import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../exam/exam.dart';
import '../exam/exam_rules.dart';
import '../game/ui/drive_menu_page.dart';
import 'ad_banner.dart';
import 'exam_page.dart';
import 'practice_page.dart';
import 'settings_page.dart';
import 'signs_page.dart';
import 'study_panel.dart';
import 'tips_page.dart';

String formatDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  static void _open(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  static void _practice(
    BuildContext context,
    String title,
    List<Question> questions,
    String emptyMessage,
  ) {
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(emptyMessage)));
      return;
    }
    _open(context, PracticePage(title: title, questions: questions));
  }

  static void _startExam(BuildContext context, AppState state) => _open(
    context,
    ExamPage(
      exam: Exam.generate(
        license: state.license,
        rules: state.rules,
        pool: state.questions,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final questions = state.questions;
    return Scaffold(
      appBar: AppBar(
        title: const Text('WiseEdu GPLX'),
        actions: [
          IconButton(
            tooltip: 'Cài đặt',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _open(context, const SettingsPage()),
          ),
        ],
      ),
      bottomNavigationBar: const AdBanner(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final license in LicenseClass.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(license.label),
                      selected: license == state.license,
                      onSelected: (_) => state.setLicense(license),
                    ),
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: StudyPanel(),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _ExamPanel(
              state: state,
              onStart: () => _startExam(context, state),
            ),
          ),
          const _Heading('Thực hành'),
          _LinkTile(
            icon: Icons.directions_car_outlined,
            title: 'Lái xe mô phỏng: sa hình và lái tự do',
            onTap: () => _open(context, const DriveMenuPage()),
          ),
          const _Heading('Ôn theo chương'),
          for (final chapter in Chapter.values)
            _ChapterTile(
              chapter: chapter,
              questions: [
                for (final q in questions)
                  if (q.chapter == chapter) q,
              ],
              state: state,
              onTap: (list) => _practice(context, chapter.shortTitle, list, ''),
            ),
          const _Heading('Ôn trọng tâm'),
          if (state.critical.isNotEmpty)
            _LinkTile(
              icon: Icons.warning_amber_rounded,
              title: 'Câu điểm liệt',
              count: state.critical.length,
              onTap: () =>
                  _practice(context, 'Câu điểm liệt', state.critical, ''),
            ),
          _LinkTile(
            icon: Icons.replay,
            title: 'Câu hay sai',
            count: state.wrong.length,
            onTap: () => _practice(
              context,
              'Câu hay sai',
              state.wrong,
              'Bạn chưa trả lời sai câu nào.',
            ),
          ),
          _LinkTile(
            icon: Icons.bookmark_border,
            title: 'Câu đã lưu',
            count: state.saved.length,
            onTap: () => _practice(
              context,
              'Câu đã lưu',
              state.saved,
              'Bấm biểu tượng dấu trang khi ôn để lưu câu.',
            ),
          ),
          const _Heading('Tra cứu'),
          _LinkTile(
            icon: Icons.signpost_outlined,
            title: 'Biển báo thường gặp',
            onTap: () => _open(context, const SignsPage()),
          ),
          _LinkTile(
            icon: Icons.lightbulb_outline,
            title: 'Con số và quy tắc cần nhớ',
            onTap: () => _open(context, const TipsPage()),
          ),
          if (state.exams.isNotEmpty) ...[
            const _Heading('Lần thi gần đây'),
            for (final e in state.exams.take(5))
              ListTile(
                title: Text(
                  'Hạng ${e.license.label}: ${e.passed ? 'Đạt' : 'Chưa đạt'}',
                ),
                subtitle: Text(formatDate(e.time)),
                trailing: Text(
                  '${e.correct}/${e.total}',
                  style: theme.textTheme.titleMedium,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ExamPanel extends StatelessWidget {
  const _ExamPanel({required this.state, required this.onStart});

  final AppState state;
  final VoidCallback onStart;

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = state.examDate;
    final picked = await showDatePicker(
      context: context,
      helpText: 'Ngày thi của bạn',
      cancelText: 'Hủy',
      confirmText: 'Chọn',
      firstDate: today,
      lastDate: DateTime(now.year + 2),
      initialDate: current == null || current.isBefore(today) ? today : current,
    );
    if (picked != null) state.setExamDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rules = state.rules;
    final date = state.examDate;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: scheme.onPrimaryContainer),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Thi thử hạng ${state.license.label}',
              style: theme.textTheme.titleLarge?.copyWith(
                color: scheme.onPrimaryContainer,
              ),
            ),
            Text(state.license.description),
            const SizedBox(height: 12),
            Text(
              '${rules.total} câu, ${rules.minutes} phút, '
              'đạt từ ${rules.passMark} câu đúng.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              rules.criticalCount > 0
                  ? 'Sai câu điểm liệt là trượt.'
                  : 'Cấu trúc mới từ ${formatDate(ExamRules.newFormatDate)}, '
                        'không còn câu điểm liệt.',
            ),
            if (!rules.officialDistribution)
              const Text(
                'Tạm dùng bộ 600 câu hiện hành. Tỉ lệ câu mỗi chương là ước '
                'lượng, chờ hướng dẫn chính thức.',
              ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  onPressed: onStart,
                  child: const Text('Bắt đầu thi'),
                ),
                TextButton(
                  onPressed: () => _pickDate(context),
                  child: Text(
                    date == null
                        ? 'Chọn ngày thi'
                        : 'Ngày thi: ${formatDate(date)}',
                  ),
                ),
                if (date != null)
                  IconButton(
                    tooltip: 'Xóa ngày thi',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => state.setExamDate(null),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class _ChapterTile extends StatelessWidget {
  const _ChapterTile({
    required this.chapter,
    required this.questions,
    required this.state,
    required this.onTap,
  });

  final Chapter chapter;
  final List<Question> questions;
  final AppState state;
  final ValueChanged<List<Question>> onTap;

  @override
  Widget build(BuildContext context) {
    if (questions.isEmpty) return const SizedBox.shrink();
    final done = state.masteredIn(questions);
    return ListTile(
      title: Text(chapter.title),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: LinearProgressIndicator(value: done / questions.length),
      ),
      trailing: Text('$done/${questions.length}'),
      onTap: () => onTap(questions),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.count,
  });

  final IconData icon;
  final String title;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    trailing: count == null
        ? const Icon(Icons.chevron_right)
        : Text('$count câu'),
    onTap: onTap,
  );
}
