import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:local_auth/local_auth.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/goal_models.dart';
import '../utils/app_strings.dart';

typedef GoalQuickActionCallback = void Function(String goalId);

class NotificationBiometricService {
  static final NotificationBiometricService instance =
      NotificationBiometricService._();

  NotificationBiometricService._();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  final LocalAuthentication _localAuth = LocalAuthentication();

  bool _initialized = false;
  GoalQuickActionCallback? onQuickIncrementGoal;

  static const String _channelId = 'ahdafi_reminders_channel';
  static const String _iosCategoryGoalAction = 'ahdafi_goal_action_cat';
  static const String actionIncrementId = 'increment_goal';

  Future<void> init({GoalQuickActionCallback? onGoalIncrement}) async {
    onQuickIncrementGoal = onGoalIncrement;
    if (_initialized) return;

    try {
      tz_data.initializeTimeZones();
      final offsetHours = DateTime.now().timeZoneOffset.inHours;
      if (offsetHours == 3) {
        tz.setLocalLocation(tz.getLocation('Asia/Kuwait'));
      }
    } catch (_) {}

    if (kIsWeb) {
      _initialized = true;
      return;
    }

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    final iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: [
        DarwinNotificationCategory(
          _iosCategoryGoalAction,
          actions: [
            DarwinNotificationAction.plain(
              actionIncrementId,
              tr('تم اليوم (+1)', 'Done Today (+1)'),
              options: {DarwinNotificationActionOption.foreground},
            ),
          ],
        ),
      ],
    );

    final initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    try {
      await _notifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: _handleNotificationResponse,
      );
    } catch (_) {}

    _initialized = true;
  }

  void _handleNotificationResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    if (response.actionId == actionIncrementId ||
        payload.startsWith('goal:')) {
      final goalId = payload.replaceFirst('goal:', '');
      if (goalId.isNotEmpty && response.actionId == actionIncrementId) {
        onQuickIncrementGoal?.call(goalId);
      }
    }
  }

  Future<bool> requestNotificationPermissions() async {
    if (kIsWeb) return true;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin =
            _notifications.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final granted =
            await androidPlugin?.requestNotificationsPermission() ?? true;
        return granted;
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _notifications.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final granted = await iosPlugin?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            true;
        return granted;
      }
    } catch (_) {}
    return true;
  }

  NotificationDetails _buildDetails({required bool hasLinkedGoal}) {
    final androidDetails = AndroidNotificationDetails(
      _channelId,
      tr('تذكيرات الأهداف السنوية', 'Annual Goals Reminders'),
      channelDescription: tr(
        'إشعارات متابعة الأهداف السنوية والتحديث السريع',
        'Scheduled annual goal check-ins and quick progress actions',
      ),
      importance: Importance.max,
      priority: Priority.high,
      visibility: NotificationVisibility.private,
      actions: hasLinkedGoal
          ? [
              AndroidNotificationAction(
                actionIncrementId,
                tr('تم اليوم (+1)', 'Done Today (+1)'),
                showsUserInterface: true,
                cancelNotification: true,
              ),
            ]
          : null,
    );

    final iosDetails = DarwinNotificationDetails(
      categoryIdentifier: hasLinkedGoal ? _iosCategoryGoalAction : null,
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    return NotificationDetails(android: androidDetails, iOS: iosDetails);
  }

  /// Sends an immediate test notification so the user can preview it on their phone.
  Future<void> sendTestNotification({
    required String annualPctText,
    String? sampleGoalId,
    String? sampleGoalTitle,
  }) async {
    if (kIsWeb) return;
    await requestNotificationPermissions();
    final hasGoal = sampleGoalId != null && sampleGoalId.isNotEmpty;
    await _notifications.show(
      id: 999991,
      title: tr(
        '🎯 حان وقت متابعة أهدافك ($annualPctText)',
        '🎯 Time to check your goals ($annualPctText)',
      ),
      body: hasGoal
          ? tr(
              'تذكير بهدف: ${sampleGoalTitle ?? ''} — اضغط (تم اليوم +1) للتسجيل السريع!',
              'Goal reminder: ${sampleGoalTitle ?? ''} — tap (Done Today +1) to log!',
            )
          : tr(
              'حدّث أرقام أهدافك اليوم بضغطة زر — خطوة صغيرة تفرق نهاية السنة!',
              'Update your goals progress in one tap — small steps add up!',
            ),
      notificationDetails: _buildDetails(hasLinkedGoal: hasGoal),
      payload: hasGoal ? 'goal:$sampleGoalId' : 'general',
    );
  }

  /// Syncs all active reminders with the OS notification scheduler.
  Future<void> syncAllReminders(
    List<ReminderSchedule> reminders, {
    required String annualPctText,
  }) async {
    if (kIsWeb) return;
    try {
      await _notifications.cancelAll();
    } catch (_) {}

    final activeList = reminders.where((r) => r.enabled).toList();
    if (activeList.isEmpty) return;

    await requestNotificationPermissions();

    int baseNotifId = 1000;
    for (final rem in activeList) {
      baseNotifId += 20;
      final hasGoal =
          rem.linkedGoalId != null && rem.linkedGoalId!.trim().isNotEmpty;
      final details = _buildDetails(hasLinkedGoal: hasGoal);
      final payload = hasGoal ? 'goal:${rem.linkedGoalId}' : 'general';
      final title = '🎯 ${rem.displayTitle}';
      final body = hasGoal
          ? tr(
              'اضغط (تم اليوم +1) لتسجيل إنجازك فوراً أو افتح التطبيق للمراجعة ($annualPctText)',
              'Tap (Done Today +1) to log progress or open the app ($annualPctText)',
            )
          : tr(
              'نسبة إنجازك الحالية $annualPctText — راجع تقدمك اليوم!',
              'Your current annual progress is $annualPctText — check in today!',
            );

      try {
        switch (rem.repeatType) {
          case ReminderRepeatType.daily:
            final next = _nextTimeOfDay(rem.hour, rem.minute);
            await _notifications.zonedSchedule(
              id: baseNotifId,
              title: title,
              body: body,
              scheduledDate: next,
              notificationDetails: details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              matchDateTimeComponents: DateTimeComponents.time,
              payload: payload,
            );
            break;

          case ReminderRepeatType.weeklyDays:
            int sub = 0;
            for (final wd in rem.weekdays) {
              sub++;
              final next = _nextWeekdayTime(wd, rem.hour, rem.minute);
              await _notifications.zonedSchedule(
                id: baseNotifId + sub,
                title: title,
                body: body,
                scheduledDate: next,
                notificationDetails: details,
                androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
                matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
                payload: payload,
              );
            }
            break;

          case ReminderRepeatType.monthly:
            final next = _nextMonthDayTime(rem.monthDay, rem.hour, rem.minute);
            await _notifications.zonedSchedule(
              id: baseNotifId,
              title: title,
              body: body,
              scheduledDate: next,
              notificationDetails: details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
              payload: payload,
            );
            break;

          case ReminderRepeatType.intervalDays:
            final first = _nextTimeOfDay(rem.hour, rem.minute);
            for (int k = 0; k < 10; k++) {
              final occ = first.add(Duration(days: rem.intervalDays * k));
              await _notifications.zonedSchedule(
                id: baseNotifId + k,
                title: title,
                body: body,
                scheduledDate: occ,
                notificationDetails: details,
                androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
                payload: payload,
              );
            }
            break;
        }
      } catch (_) {}
    }
  }

  tz.TZDateTime _nextTimeOfDay(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  tz.TZDateTime _nextWeekdayTime(int weekday, int hour, int minute) {
    var scheduled = _nextTimeOfDay(hour, minute);
    while (scheduled.weekday != weekday) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  tz.TZDateTime _nextMonthDayTime(int dayOfMonth, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    final safeDay = dayOfMonth.clamp(1, 28);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, safeDay, hour, minute);
    if (scheduled.isBefore(now)) {
      final nextMonth = now.month == 12 ? 1 : now.month + 1;
      final nextYear = now.month == 12 ? now.year + 1 : now.year;
      scheduled =
          tz.TZDateTime(tz.local, nextYear, nextMonth, safeDay, hour, minute);
    }
    return scheduled;
  }

  Future<bool> canCheckBiometrics() async {
    if (kIsWeb) return false;
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics() async {
    if (kIsWeb) return false;
    try {
      return await _localAuth.authenticate(
        localizedReason: tr(
          'قم بتأكيد هويتك لفتح أهدافك السنوية',
          'Authenticate to unlock your Annual Goals',
        ),
        biometricOnly: false,
      );
    } catch (_) {
      return false;
    }
  }
}
