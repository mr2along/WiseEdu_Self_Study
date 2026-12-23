import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Gói Pro mua một lần để tắt quảng cáo.
///
/// Sản phẩm phải được tạo trên Play Console với đúng mã [productId]. Giao dịch
/// chỉ được kiểm tra trên máy, chưa xác minh qua máy chủ.
class ProService extends ChangeNotifier {
  ProService(this._prefs) : _isPro = _prefs.getBool(_kPro) ?? false;

  static const productId = 'pro_lifetime';
  static const _kPro = 'pro';

  final SharedPreferences _prefs;
  bool _isPro;
  ProductDetails? _product;
  String? _message;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  bool get isPro => _isPro;

  /// Giá do Google Play trả về, null nếu chưa bán được trên máy này.
  String? get price => _product?.price;
  String? get message => _message;

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> start() async {
    if (!_supported) return;
    final store = InAppPurchase.instance;
    _subscription = store.purchaseStream.listen(
      _onPurchases,
      onError: (_) => _setMessage('Không kết nối được với Google Play.'),
    );
    try {
      if (!await store.isAvailable()) return;
      final response = await store.queryProductDetails({productId});
      _product = response.productDetails.firstOrNull;
      notifyListeners();
      if (!_isPro) await store.restorePurchases();
    } catch (e) {
      debugPrint('Không tải được gói Pro: $e');
    }
  }

  Future<void> buy() async {
    final product = _product;
    if (product == null) return;
    try {
      await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
    } catch (_) {
      _setMessage('Không mở được màn hình thanh toán. Hãy thử lại.');
    }
  }

  Future<void> restore() async {
    if (!_supported) return;
    try {
      await InAppPurchase.instance.restorePurchases();
      _setMessage(
        _isPro
            ? 'Đã khôi phục gói Pro.'
            : 'Đã gửi yêu cầu. Gói Pro sẽ bật lại nếu tài khoản này từng mua.',
      );
    } catch (_) {
      _setMessage('Không khôi phục được. Hãy kiểm tra mạng.');
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.productID == productId) {
        switch (purchase.status) {
          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            _isPro = true;
            await _prefs.setBool(_kPro, true);
            _setMessage(null);
          case PurchaseStatus.pending:
            _setMessage('Giao dịch đang chờ thanh toán.');
          case PurchaseStatus.error:
            _setMessage('Giao dịch không thành công.');
          case PurchaseStatus.canceled:
            _setMessage(null);
        }
      }
      // Google hoàn tiền sau ba ngày nếu giao dịch không được xác nhận.
      if (purchase.pendingCompletePurchase) {
        await InAppPurchase.instance.completePurchase(purchase);
      }
    }
  }

  void _setMessage(String? value) {
    _message = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
