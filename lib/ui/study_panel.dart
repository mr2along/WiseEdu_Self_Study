import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../services/pro_service.dart';
import '../services/services.dart';
import 'auto_study_page.dart';
import 'listen_page.dart';
import 'settings_page.dart';

/// Phần học tự động trên trang chính: bài hôm nay và chế độ nghe.
class StudyPanel extends StatelessWidget {
  const StudyPanel({super.key});

  void _open(BuildContext context, ProService pro, Widget page) {
    final allowed = pro.useAutoStudy();
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => allowed ? page : const SettingsPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pro = Services.of(context).pro;
    final theme = Theme.of(context);
    final plan = state.plan;
    final listening = state.listeningQuestions;
    return ListenableBuilder(
      listenable: pro,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Học hôm nay', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            plan.questions.isEmpty
                ? 'Bạn đã xong bài hôm nay.'
                : '${plan.due.length} câu ôn lại, ${plan.fresh.length} câu mới.',
          ),
          if (plan.unseen > 0)
            Text(
              state.examDate == null
                  ? 'Đang chia bài cho ${plan.daysLeft} ngày. Chọn ngày thi ở '
                        'dưới để chia sát hơn.'
                  : 'Mỗi ngày học chừng này thì kịp gặp hết câu trước ngày thi.',
              style: theme.textTheme.bodySmall,
            ),
          if (pro.autoStudyNote case final note?)
            Text(note, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                onPressed: plan.questions.isEmpty
                    ? null
                    : () => _open(
                        context,
                        pro,
                        AutoStudyPage(questions: plan.questions),
                      ),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Bắt đầu học'),
              ),
              OutlinedButton.icon(
                onPressed: listening.isEmpty
                    ? null
                    : () =>
                          _open(context, pro, ListenPage(questions: listening)),
                icon: const Icon(Icons.headphones_outlined),
                label: const Text('Nghe câu hỏi'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
