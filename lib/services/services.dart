import 'package:flutter/widgets.dart';

import 'ads_service.dart';
import 'pro_service.dart';

class Services extends InheritedWidget {
  const Services({
    super.key,
    required this.ads,
    required this.pro,
    required super.child,
  });

  final AdsService ads;
  final ProService pro;

  static Services of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<Services>()!;

  @override
  bool updateShouldNotify(Services old) => ads != old.ads || pro != old.pro;
}
