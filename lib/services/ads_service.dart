import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Mã quảng cáo. Mặc định là mã thử của Google; bản phát hành truyền mã thật
/// qua `--dart-define`, xem README.
const _bannerId = String.fromEnvironment(
  'ADMOB_BANNER_ID',
  defaultValue: 'ca-app-pub-3940256099942544/9214589741',
);
const _interstitialId = String.fromEnvironment(
  'ADMOB_INTERSTITIAL_ID',
  defaultValue: 'ca-app-pub-3940256099942544/1033173712',
);

class AdsService extends ChangeNotifier {
  AdsService({required this.isPro});

  final bool Function() isPro;

  static const _minGap = Duration(minutes: 3);

  bool _ready = false;
  bool _started = false;
  bool _loading = false;
  InterstitialAd? _interstitial;
  DateTime? _lastShown;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get canShow => _ready && !isPro();
  String get bannerId => _bannerId;

  /// Hỏi sự đồng ý (nếu khu vực yêu cầu) rồi mới khởi tạo quảng cáo.
  void start() {
    if (!supported || isPro()) return;
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired(
        (_) => unawaited(_initialize()),
      ),
      (_) => unawaited(_initialize()),
    );
  }

  Future<void> _initialize() async {
    if (_started || !await ConsentInformation.instance.canRequestAds()) return;
    _started = true;
    await MobileAds.instance.initialize();
    _ready = true;
    notifyListeners();
    _loadInterstitial();
  }

  void _loadInterstitial() {
    if (!canShow || _loading || _interstitial != null) return;
    _loading = true;
    InterstitialAd.load(
      adUnitId: _interstitialId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loading = false;
          _interstitial = ad;
        },
        onAdFailedToLoad: (_) => _loading = false,
      ),
    );
  }

  /// Chỉ gọi khi rời màn hình kết quả, không bao giờ trong lúc làm bài.
  void showAfterExam() {
    final ad = _interstitial;
    if (!canShow) return;
    if (ad == null) return _loadInterstitial();
    final last = _lastShown;
    if (last != null && DateTime.now().difference(last) < _minGap) return;
    _interstitial = null;
    _lastShown = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _loadInterstitial();
      },
    );
    ad.show();
  }

  Future<bool> privacyOptionsRequired() async =>
      supported &&
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;

  void showPrivacyOptions() =>
      ConsentForm.showPrivacyOptionsForm((_) => unawaited(_initialize()));
}
