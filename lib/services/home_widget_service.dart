import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class HomeWidgetService {
  static const MethodChannel _channel =
      MethodChannel('com.ahdafi.tracker/home_widget');

  /// Refreshes all placed Home Screen Widgets (1x1, 2x1, 4x1, 4x2) immediately when goals change.
  static Future<void> updateWidget() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('updateWidget');
    } catch (_) {}
  }

  /// Toggles Android FLAG_SECURE so app switcher hides sensitive goal screens when privacy lock is enabled.
  static Future<void> setSecureScreen(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('setSecureScreen', {
        'enabled': enabled,
      });
    } catch (_) {}
  }

  /// Requests Android launcher to pin the selected widget size ('1x1', '2x1', '4x1', or '4x2')
  /// directly onto the Home Screen.
  static Future<bool> requestPinWidget({String size = '4x2'}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('requestPinWidget', {
        'size': size,
      });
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
