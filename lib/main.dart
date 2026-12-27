import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/app_state.dart';
import 'data/question_bank.dart';
import 'services/ads_service.dart';
import 'services/pro_service.dart';
import 'services/services.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final (bank, prefs) = await (
    QuestionBank.load(),
    SharedPreferences.getInstance(),
  ).wait;
  final pro = ProService(prefs)..start();
  final ads = AdsService(isPro: () => pro.isPro)..start();
  runApp(GplxApp(state: AppState(bank, prefs), pro: pro, ads: ads));
}

class GplxApp extends StatelessWidget {
  const GplxApp({
    super.key,
    required this.state,
    required this.pro,
    required this.ads,
  });

  final AppState state;
  final ProService pro;
  final AdsService ads;

  @override
  Widget build(BuildContext context) => Services(
    ads: ads,
    pro: pro,
    child: AppScope(
      state: state,
      child: MaterialApp(
        title: 'WiseEdu GPLX',
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: const HomePage(),
      ),
    ),
  );
}
