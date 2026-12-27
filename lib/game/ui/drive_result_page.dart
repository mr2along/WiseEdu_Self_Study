import 'package:material_ui/material_ui.dart';

import '../../services/services.dart';
import '../../ui/theme.dart';
import '../course_session.dart';
import '../haul_session.dart';
import '../session.dart';
import 'drive_page.dart' show formatDuration;
import 'haul_page.dart' show formatMoney;

/// Kết quả một lượt lái. Trả về true nếu người chơi muốn làm lại.
class DriveResultPage extends StatelessWidget {
  const DriveResultPage({super.key, required this.session});

  final DriveSession session;

  bool get _isPractice =>
      session is CourseSession && (session as CourseSession).practice != null;

  void _leave(BuildContext context, bool again) {
    // Luyện từng bài rất ngắn nên không chèn quảng cáo.
    if (!_isPractice) Services.of(context).ads.showAfterExam();
    Navigator.pop(context, again);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final faults = [
      for (final e in session.events)
        if (e.points > 0) e,
    ];
    final haul = switch (session) {
      final HaulSession s => s,
      _ => null,
    };
    final title = haul != null
        ? (session.passed ? 'Đã giao hàng' : 'Chuyến hàng hỏng')
        : _isPractice
        ? (session.passed ? 'Làm tốt' : 'Cần luyện thêm')
        : (session.passed ? 'Đạt' : 'Chưa đạt');
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave(context, false);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(session.name)),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              title,
              style: theme.textTheme.displaySmall?.copyWith(
                color: session.passed ? scheme.correct : scheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text('${session.endReason}.', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            if (haul != null) ...[
              Text(
                'Tiền công ${formatMoney(haul.earned)}',
                style: theme.textTheme.headlineSmall,
              ),
              Text(
                'Giá chuyến ${formatMoney(haul.job.pay)}, hàng còn nguyên '
                '${session.score}%, chạy ${formatDuration(session.time)} phút '
                '(hạn ${formatDuration(haul.job.deadline)}).'
                '${haul.passed && haul.late ? ' Trễ hẹn bị trừ 20%.' : ''}',
              ),
            ] else
              Text(
                '${session.score}/100 điểm, '
                '${formatDuration(session.time)} phút.'
                '${_isPractice ? '' : ' Đạt từ 80 điểm.'}',
              ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (haul != null && haul.passed)
                  FilledButton(
                    onPressed: () => _leave(context, false),
                    child: const Text('Nhận chuyến mới'),
                  )
                else ...[
                  FilledButton(
                    onPressed: () => _leave(context, true),
                    child: const Text('Lái lại'),
                  ),
                  OutlinedButton(
                    onPressed: () => _leave(context, false),
                    child: Text(
                      haul == null ? 'Về danh sách bài' : 'Chọn chuyến khác',
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),
            Text(
              faults.isEmpty ? 'Không có lỗi trừ điểm' : 'Lỗi đã mắc',
              style: theme.textTheme.titleMedium,
            ),
            for (final e in faults)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(e.text),
                subtitle: Text('Lúc ${formatDuration(e.time)}'),
                trailing: Text(
                  '−${e.points}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
