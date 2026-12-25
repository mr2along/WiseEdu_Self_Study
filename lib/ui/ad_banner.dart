import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../services/ads_service.dart';
import '../services/services.dart';

/// Banner cuối trang. Không chiếm chỗ khi chưa có quảng cáo hoặc đã mua Pro.
class AdBanner extends StatefulWidget {
  const AdBanner({super.key});

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _requested = false;
  late final AdsService _ads = Services.of(context).ads;
  late final Listenable _changes = Listenable.merge([
    _ads,
    Services.of(context).pro,
  ]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _changes.removeListener(_update);
    _changes.addListener(_update);
    _load();
  }

  void _update() {
    if (!mounted) return;
    _load();
    setState(() {});
  }

  Future<void> _load() async {
    if (_requested || !_ads.canShow) return;
    _requested = true;
    final width = MediaQuery.sizeOf(context).width.truncate();
    final size = await AdSize.getLargeAnchoredAdaptiveBannerAdSize(width);
    if (size == null || !mounted) return;
    _ad = BannerAd(
      adUnitId: _ads.bannerId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          _ad = null;
        },
      ),
    )..load();
  }

  @override
  void dispose() {
    _changes.removeListener(_update);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null || !_loaded || !_ads.canShow) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}
