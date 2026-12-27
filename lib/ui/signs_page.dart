import 'package:material_ui/material_ui.dart';

import '../data/signs.dart';
import 'ad_banner.dart';
import 'question_view.dart';

class SignsPage extends StatelessWidget {
  const SignsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Biển báo thường gặp')),
      bottomNavigationBar: const AdBanner(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          for (final (title, signs) in signGroups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
            for (final sign in signs)
              ListTile(
                minVerticalPadding: 10,
                leading: SizedBox(
                  width: 56,
                  child: Center(child: QuestionImage(sign.asset, height: 52)),
                ),
                title: Text(sign.name),
                subtitle: Text(sign.code),
              ),
          ],
        ],
      ),
    );
  }
}
