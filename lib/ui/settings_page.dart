import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../services/services.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final Future<bool> _privacyRequired = Services.of(context).ads
      .privacyOptionsRequired();

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa tiến độ học?'),
        content: const Text(
          'Kết quả ôn tập và lịch sử thi sẽ mất. Câu đã lưu được giữ lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa tiến độ'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) AppScope.read(context).resetProgress();
  }

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final pro = services.pro;
    final bank = AppScope.of(context).bank;
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        children: [
          ListenableBuilder(
            listenable: pro,
            builder: (context, _) => Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.workspace_premium_outlined),
                  title: Text(pro.isPro ? 'Đã mua gói Pro' : 'Gói Pro'),
                  subtitle: Text(
                    pro.message ??
                        (pro.isPro
                            ? 'Đã tắt quảng cáo và mở phần học tự động.'
                            : 'Mua một lần: tắt quảng cáo, dùng lâu dài phần học '
                                  'tự động. Ôn theo chương và thi thử luôn '
                                  'miễn phí.'),
                  ),
                  trailing: pro.isPro
                      ? null
                      : FilledButton(
                          onPressed: pro.price == null ? null : pro.buy,
                          child: Text(pro.price ?? 'Chưa bán'),
                        ),
                ),
                if (!pro.isPro)
                  ListTile(
                    leading: const Icon(Icons.restore),
                    title: const Text('Khôi phục gói đã mua'),
                    onTap: pro.restore,
                  ),
              ],
            ),
          ),
          FutureBuilder<bool>(
            future: _privacyRequired,
            builder: (context, snapshot) => snapshot.data == true
                ? ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text('Quyền riêng tư với quảng cáo'),
                    onTap: services.ads.showPrivacyOptions,
                  )
                : const SizedBox.shrink(),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Xóa tiến độ học'),
            onTap: _reset,
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'WiseEdu GPLX là app ôn tập độc lập, không thuộc và không đại '
              'diện cho cơ quan nhà nước nào.\n\n'
              'Cấu trúc đề theo Thông tư 12/2025/TT-BCA, Công văn '
              '2262/CSGT-P5 và Thông tư 108/2026/TT-BCA.\n\n'
              'Dữ liệu câu hỏi: ${bank.version}.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
