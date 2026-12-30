import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class HomeWidgetService {
  static const MethodChannel _channel =
      MethodChannel('com.ahdafi.tracker/home_widget');

  /// Registers a live listener invoked whenever a paired Wear OS watch updates a goal (+1 / -0.1 kg).
  static void registerWatchUpdateListener(VoidCallback onWatchUpdated) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWatchDataUpdated') {
        onWatchUpdated();
      }
    });
  }

  /// Refreshes all placed Home Screen Widgets (1x1, 2x1, 4x1, 4x2) AND syncs paired Wear OS watches.
  static Future<void> updateWidget() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('updateWidget');
    } catch (_) {}
  }

  /// Triggers an immediate Bluetooth Data Layer sync to paired Wear OS watches (Pixel Watch / Galaxy Watch)
  /// and returns the number and display names of currently connected watch nodes.
  static Future<({int connectedCount, String watchNames})>
      syncSmartWatch() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return (connectedCount: 0, watchNames: '');
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('syncWatch');
      final count = (res?['connectedCount'] as num?)?.toInt() ?? 0;
      final names = (res?['watchNames'] as String?) ?? '';
      return (connectedCount: count, watchNames: names);
    } catch (_) {
      return (connectedCount: 0, watchNames: '');
    }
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
