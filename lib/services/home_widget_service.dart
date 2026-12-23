import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class HomeWidgetService {
  static const MethodChannel _channel =
      MethodChannel('com.ahdafi.tracker/home_widget');

  /// Refreshes all placed Home Screen Widgets immediately when goals change.
  static Future<void> updateWidget() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('updateWidget');
    } catch (_) {}
  }

  /// Requests Android launcher to pin the widget directly onto the Home Screen.
  static Future<bool> requestPinWidget() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('requestPinWidget');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Launches the native email client addressed to the developer email.
  static Future<bool> openDeveloperEmail({
    String email = 'alkandri13@gmail.com',
    String subject = 'ملاحظة أو اقتراح - تطبيق أهدافي السنوية',
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openEmail', {
        'email': email,
        'subject': subject,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
