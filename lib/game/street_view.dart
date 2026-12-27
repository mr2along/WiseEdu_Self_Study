import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Mở màn hình Street View viết bằng mã Android gốc.
abstract final class StreetView {
  static const _channel = MethodChannel('gplx/street_view');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// True nếu app được build kèm khóa Google Maps.
  static Future<bool> available() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> open() => _channel.invokeMethod<void>('open');
}
