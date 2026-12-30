import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'models/goal_models.dart';
import 'screens/category_detail_screen.dart';
import 'screens/charts_analytics_screen.dart';
import 'screens/onboarding_wizard_screen.dart';
import 'screens/quick_review_screen.dart';
import 'screens/reminders_screen.dart';
import 'screens/settings_backup_screen.dart';
import 'services/home_widget_service.dart';
import 'services/notification_biometric_service.dart';
import 'services/storage_backup_service.dart';
import 'utils/app_snackbar.dart';
import 'utils/app_strings.dart';
import 'utils/pin_security.dart';
import 'utils/smart_motto_generator.dart';
import 'utils/stitch_theme.dart';
import 'widgets/confetti_overlay.dart';
import 'widgets/number_ticker_text.dart';
import 'widgets/pie_chart_widget.dart';
import 'widgets/quick_value_dialog.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kReleaseMode) {
    ErrorWidget.builder = (_) => Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              tr(
                'حدث خطأ غير متوقع في العرض — يرجى إعادة فتح الشاشة',
                'An unexpected display error occurred — please reopen the screen',
              ),
              textAlign: TextAlign.center,
            ),
          ),
        );
  }
  runApp(const AhdafiAnnualGoalsApp());
}

class AhdafiAnnualGoalsApp extends StatefulWidget {
  const AhdafiAnnualGoalsApp({super.key});

  @override
  State<AhdafiAnnualGoalsApp> createState() => _AhdafiAnnualGoalsAppState();
}

class _AhdafiAnnualGoalsAppState extends State<AhdafiAnnualGoalsApp>
    with WidgetsBindingObserver {
  final StorageBackupService _storageService = StorageBackupService();

  AppDatabasePayload? _db;
  bool _isLocked = false;
  bool _forceShowOnboarding = false;
  int _activeTabIndex = 0; // 0 = Home, 1 = Charts, 2 = Reminders, 3 = Settings
  String? _selectedCategoryId;
  String? _highlightedCategoryId;
  bool _reorderCategoriesMode = false;
  CelebrationEvent? _celebrationEvent;
  DateTime? _backgroundedAt;

  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HomeWidgetService.registerWatchUpdateListener(_reloadDatabaseFromWatch);
    _bootApp();
  }

  Future<void> _reloadDatabaseFromWatch() async {
    final reloaded = await _storageService.loadDatabase();
    if (!mounted) return;
    AppLang.setCode(reloaded.languageCode);
    setState(() {
      _db = reloaded;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _syncScreenSecurity() async {
    final db = _db;
    final blockScreenshots =
        db != null && (_isLocked || db.preventScreenshots);
    await HomeWidgetService.setSecureScreen(blockScreenshots);
  }

  void _setLanguage(String newCode) {
    HapticFeedback.lightImpact();
    final normalized = newCode == 'en' ? 'en' : 'ar';
    AppLang.setCode(normalized);
    final db = _db;
    if (db != null) {
      setState(() {
        db.languageCode = normalized;
      });
      _persistAndSync(syncNotifications: true);
    } else {
      setState(() {});
    }
  }

  void _togglePrivacyNumbers(AppDatabasePayload db) {
    HapticFeedback.lightImpact();
    setState(() {
      db.privacyHideNumbers = !db.privacyHideNumbers;
    });
    _persistAndSync();
    showAppSnackBarWithMessenger(
      _messengerKey.currentState,
      message: db.privacyHideNumbers
          ? tr(
              'تم إخفاء المبالغ والأوزان الخاصة (النسب ظاهرة)',
              'Private amounts & weights hidden (% visible)',
            )
          : tr(
              'تم إظهار المبالغ والأوزان',
              'Amounts & weights are now visible',
            ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reloadDatabaseFromWatch();
    }
    final db = _db;
    if (db == null || !db.biometricLockEnabled) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final bgTime = _backgroundedAt;
      _backgroundedAt = null;
      if (bgTime != null &&
          DateTime.now().difference(bgTime).inSeconds >= 60 &&
          !_isLocked) {
        setState(() => _isLocked = true);
        _syncScreenSecurity();
        _attemptBiometricUnlock();
      }
    }
  }

  Future<void> _bootApp() async {
    await NotificationBiometricService.instance.init(
      onGoalIncrement: _handleQuickIncrementFromNotification,
    );
    final loaded = await _storageService.loadDatabase();
    AppLang.setCode(loaded.languageCode);
    setState(() {
      _db = loaded;
      _isLocked = loaded.biometricLockEnabled;
    });

    await _syncScreenSecurity();
    if (loaded.biometricLockEnabled) {
      _attemptBiometricUnlock();
    }
    await HomeWidgetService.updateWidget();
  }

  Future<void> _attemptBiometricUnlock() async {
    final ok = await NotificationBiometricService.instance
        .authenticateWithBiometrics();
    if (ok && mounted) {
      await _storageService.savePinLockoutState(
        failedAttempts: 0,
        lockoutUntilMs: 0,
      );
      setState(() => _isLocked = false);
      await _syncScreenSecurity();
    }
  }

  Future<void> _persistAndSync({bool syncNotifications = false}) async {
    final db = _db;
    if (db == null) return;
    AppLang.setCode(db.languageCode);
    await _storageService.saveDatabase(db);
    await _syncScreenSecurity();
    await HomeWidgetService.updateWidget();
    if (syncNotifications) {
      final annualText =
          '${db.currentYearPlan.annualPercentage(capAt100: db.capAt100).toStringAsFixed(1)}%';
      await NotificationBiometricService.instance.syncAllReminders(
        db.reminders,
        annualPctText: annualText,
      );
    }
  }

  void _handleQuickIncrementFromNotification(String goalId) {
    final db = _db;
    if (db == null) return;
    for (final cat in db.currentYearPlan.categories) {
      for (final goal in cat.goals) {
        if (goal.id == goalId) {
          if (goal.isPaused) return;
          final prevGoalPct = goal.rawPercentage;
          final prevCatPct = cat.categoryPercentage(capAt100: true);
          final step = goal.isDecimal ? 0.1 : 1.0;
          final oldVal = goal.current;
          setState(() {
            goal.current = ((goal.current + step) * 100).round() / 100.0;
            goal.recordProgressUpdate(oldVal, goal.current);
          });
          _persistAndSync();
          _checkAndTriggerCelebration(cat, goal, prevGoalPct, prevCatPct);
          return;
        }
      }
    }
  }

  Future<void> _openQuickReview(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
  ) async {
    final updatedCount = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => QuickReviewScreen(
          yearPlan: plan,
          capAt100: db.capAt100,
          hideNumbers: db.privacyHideNumbers,
          onDataChanged: () {
            setState(() {});
            _persistAndSync();
          },
          onGoalProgressUpdated: (cat, goal, prevGoalPct, prevCatTruePct) {
            _checkAndTriggerCelebration(
                cat, goal, prevGoalPct, prevCatTruePct);
          },
        ),
      ),
    );
    if (updatedCount != null && updatedCount > 0) {
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: tr(
          'كفو! أنجزت الجرد السريع وحدّثت $updatedCount أهداف ⚡',
          'Awesome! Quick review done — updated $updatedCount goals ⚡',
        ),
      );
    }
  }

  void _checkAndTriggerCelebration(
    GoalCategory cat,
    GoalItem goal,
    double prevGoalPct,
    double prevCatTruePct,
  ) {
    final nowGoalPct = goal.rawPercentage;
    final nowCatTruePct = cat.categoryPercentage(capAt100: true);

    if (prevCatTruePct < 100.0 &&
        nowCatTruePct >= 100.0 &&
        cat.goals.isNotEmpty) {
      HapticFeedback.heavyImpact();
      setState(() {
        _celebrationEvent = CelebrationEvent(
          title: tr(
            'ما شاء الله! ختمت مجال ${cat.displayName} بالكامل 100%',
            'Amazing! Completed ${cat.displayName} 100%',
          ),
          subtitle: tr(
            'أكملت جميع أهداف هذا المجال بنجاح باهر',
            'You achieved every goal in this category!',
          ),
          isCategoryMilestone: true,
        );
      });
    } else if (prevGoalPct < 100.0 && nowGoalPct >= 100.0) {
      HapticFeedback.heavyImpact();
      setState(() {
        _celebrationEvent = CelebrationEvent(
          title: tr(
            'كفو! حققت الهدف بنجاح 100%',
            'Well done! Goal 100% achieved',
          ),
          subtitle: tr(
            'أتممت: ${goal.title}',
            'Completed: ${goal.title}',
          ),
          isCategoryMilestone: false,
        );
      });
    }
  }

  void _preserveDeviceLockOnRestore(AppDatabasePayload restored) {
    final existing = _db;
    if (existing != null && existing.hasPinConfigured) {
      restored.pinHash = existing.pinHash;
      restored.pinSalt = existing.pinSalt;
      restored.biometricLockEnabled = existing.biometricLockEnabled;
    }
  }

  Future<void> _restoreFromFile() async {
    try {
      final restored = await _storageService.pickAndRestoreBackupFile();
      if (restored == null) return;
      _preserveDeviceLockOnRestore(restored);
      AppLang.setCode(restored.languageCode);
      await _storageService.saveDatabase(restored);
      setState(() {
        _db = restored;
        _forceShowOnboarding = false;
        _selectedCategoryId = null;
        _activeTabIndex = 0;
      });
      await _persistAndSync(syncNotifications: true);
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: tr(
          'تمت استعادة جميع أهدافك وسنواتك بنجاح ✅',
          'All your goals and years have been restored ✅',
        ),
      );
    } on FormatException catch (fe) {
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: fe.message,
      );
    } catch (_) {
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: tr(
          'تعذرت استعادة الملف، تأكد من اختيار نسخة احتياطية صالحة',
          'Could not restore file — please choose a valid backup file',
        ),
      );
    }
  }

  Future<void> _restoreFromText(String jsonText) async {
    try {
      final restored = _storageService.parseAndValidateBackupJson(jsonText);
      _preserveDeviceLockOnRestore(restored);
      AppLang.setCode(restored.languageCode);
      await _storageService.saveDatabase(restored);
      setState(() {
        _db = restored;
        _forceShowOnboarding = false;
        _selectedCategoryId = null;
        _activeTabIndex = 0;
      });
      await _persistAndSync(syncNotifications: true);
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: tr(
          'تمت استعادة أهدافك من الكود بنجاح ✅',
          'Your goals were restored from the backup code ✅',
        ),
      );
    } on FormatException catch (fe) {
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: fe.message,
      );
    } catch (_) {
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: tr(
          'كود النسخة الاحتياطية غير صالح',
          'Invalid backup JSON code',
        ),
      );
    }
  }

  ThemeData _buildTheme({required String preset, required bool isDark}) {
    return StitchPalette.resolve(preset: preset, isDark: isDark).toThemeData();
  }

  @override
  Widget build(BuildContext context) {
    final db = _db;
    if (db != null) {
      AppLang.setCode(db.languageCode);
    }
    final isDark = db?.darkMode ?? false;
    final preset = db?.themePreset ?? StitchThemeCatalog.emerald;

    return MaterialApp(
      title: tr('أهدافي السنوية', 'Ahdafi Annual Goals'),
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messengerKey,
      locale: AppLang.locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: _buildTheme(preset: preset, isDark: false),
      darkTheme: _buildTheme(preset: preset, isDark: true),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: Builder(
        builder: (ctx) {
          if (db == null) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          if (_isLocked) {
            return AppLockScreen(
              db: db,
              storageService: _storageService,
              onUnlockSuccess: () {
                setState(() => _isLocked = false);
                _syncScreenSecurity();
              },
              onRetryBiometric: _attemptBiometricUnlock,
            );
          }

          if (!db.onboardingCompleted || _forceShowOnboarding) {
            return OnboardingWizardScreen(
              initialYear: db.activeYear,
              languageCode: db.languageCode,
              onLanguageChanged: _setLanguage,
              onRestoreFromFile: _restoreFromFile,
              onRestoreFromText: _restoreFromText,
              onCompleteOnboarding: ({
                required String year,
                required List<GoalCategory> categories,
                ReminderSchedule? initialReminder,
              }) async {
                setState(() {
                  final existingYrIdx =
                      db.years.indexWhere((y) => y.year == year);
                  if (existingYrIdx >= 0) {
                    if (db.years[existingYrIdx].categories.isEmpty) {
                      db.years[existingYrIdx].categories = categories;
                    }
                  } else {
                    db.years.add(YearPlan(year: year, categories: categories));
                  }
                  db.activeYear = year;
                  db.onboardingCompleted = true;
                  _forceShowOnboarding = false;
                  if (initialReminder != null && db.reminders.isEmpty) {
                    db.reminders.add(initialReminder);
                  }
                });
                await _persistAndSync(syncNotifications: true);
              },
            );
          }

          return ConfettiCelebrationOverlay(
            activeEvent: _celebrationEvent,
            onDismiss: () => setState(() => _celebrationEvent = null),
            child: _buildMainShell(ctx, db),
          );
        },
      ),
    );
  }

  Widget _buildStitchFloatingNav(BuildContext context) {
    final palette = StitchPalette.of(context);
    final items = <({IconData icon, IconData activeIcon, String label})>[
      (
        icon: Icons.pie_chart_outline_rounded,
        activeIcon: Icons.pie_chart_rounded,
        label: tr('الرئيسية', 'Home'),
      ),
      (
        icon: Icons.bar_chart_rounded,
        activeIcon: Icons.insert_chart_rounded,
        label: tr('الإحصائيات', 'Analytics'),
      ),
      (
        icon: Icons.notifications_none_rounded,
        activeIcon: Icons.notifications_rounded,
        label: tr('الإشعارات', 'Reminders'),
      ),
      (
        icon: Icons.settings_outlined,
        activeIcon: Icons.settings_rounded,
        label: tr('الإعدادات', 'Settings'),
      ),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: palette.navBg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: palette.border),
            boxShadow: palette.subtleShadow,
          ),
          child: Row(
            children: List.generate(items.length, (idx) {
              final it = items[idx];
              final active = _activeTabIndex == idx;
              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    if (_activeTabIndex != idx ||
                        (idx == 0 && _selectedCategoryId != null)) {
                      HapticFeedback.selectionClick();
                    }
                    _messengerKey.currentState?.clearSnackBars();
                    setState(() {
                      _activeTabIndex = idx;
                      if (idx == 0) _selectedCategoryId = null;
                    });
                  },
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 3, horizontal: 3),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? palette.primarySoft
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Icon(
                            active ? it.activeIcon : it.icon,
                            size: 19,
                            color: active ? palette.primary : palette.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            it.label,
                            style: TextStyle(
                              fontSize: 11.2,
                              fontWeight:
                                  active ? FontWeight.w900 : FontWeight.w700,
                              color: active ? palette.primary : palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildMainShell(BuildContext context, AppDatabasePayload db) {
    final plan = db.currentYearPlan;
    final selectedCat = _selectedCategoryId == null
        ? null
        : plan.categories
            .where((c) => c.id == _selectedCategoryId)
            .firstOrNull;

    if (_selectedCategoryId != null && selectedCat == null) {
      _selectedCategoryId = null;
    }

    return PopScope(
      canPop: _selectedCategoryId == null && _activeTabIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _messengerKey.currentState?.clearSnackBars();
        setState(() {
          if (_selectedCategoryId != null) {
            _selectedCategoryId = null;
          } else {
            _activeTabIndex = 0;
          }
        });
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_activeTabIndex != 1) ...[
                  _buildTopBar(context, db, plan, selectedCat),
                  const SizedBox(height: 10),
                ],
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 190),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final slide = Tween<Offset>(
                        begin: const Offset(0.0, 0.022),
                        end: Offset.zero,
                      ).animate(animation);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: slide,
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey<String>(
                        'shell_${_activeTabIndex}_${selectedCat?.id ?? "home"}_$_reorderCategoriesMode',
                      ),
                      child: _buildCurrentTabContent(
                        context,
                        db,
                        plan,
                        selectedCat,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: _buildStitchFloatingNav(context),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
    GoalCategory? selectedCat,
  ) {
    final palette = StitchPalette.of(context);

    Widget buildPrivacyToggleBtn() {
      final hidden = db.privacyHideNumbers;
      return Tooltip(
        message: hidden
            ? tr('إظهار المبالغ والأوزان', 'Show amounts & weights')
            : tr('إخفاء المبالغ والأوزان الخاصة', 'Hide private amounts & weights'),
        child: InkWell(
          key: const ValueKey('topbar_privacy_toggle'),
          borderRadius: BorderRadius.circular(11),
          onTap: () => _togglePrivacyNumbers(db),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: hidden
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.16)
                  : palette.surface,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: hidden
                    ? const Color(0xFFF59E0B).withValues(alpha: 0.65)
                    : palette.border,
              ),
            ),
            child: Icon(
              hidden
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_outlined,
              size: 16.5,
              color: hidden ? const Color(0xFFD97706) : palette.muted,
            ),
          ),
        ),
      );
    }

    Widget buildLangToggleBtn({required bool compact}) {
      final label = compact
          ? (AppLang.isEn ? 'عربي' : 'EN')
          : (AppLang.isEn ? 'العربية' : 'English');
      return InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () => _setLanguage(AppLang.isEn ? 'ar' : 'en'),
        child: Container(
          height: 31,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: palette.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: compact ? 11.2 : 11.5,
              fontWeight: FontWeight.w900,
              color: palette.primary,
            ),
          ),
        ),
      );
    }

    if (_activeTabIndex == 0 && selectedCat != null) {
      return Row(
        key: const ValueKey('topbar_cat_detail'),
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  HapticFeedback.selectionClick();
                  _messengerKey.currentState?.clearSnackBars();
                  setState(() => _selectedCategoryId = null);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.arrow_back_rounded,
                          size: 17, color: palette.text),
                      const SizedBox(width: 6),
                      Text(
                        tr('رجوع للرئيسية', 'Back to Home'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    onPressed: () => _openCategoryEditorDialog(
                      context,
                      plan,
                      existing: selectedCat,
                    ),
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 16,
                      color: palette.primary,
                    ),
                    label: Text(
                      tr('تعديل / مسح المجال', 'Edit / Delete Category'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: palette.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  buildPrivacyToggleBtn(),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (_activeTabIndex == 0) {
      return Row(
        key: const ValueKey('topbar_home'),
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            flex: 6,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 33,
                    height: 33,
                    decoration: BoxDecoration(
                      color: palette.primary,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.track_changes_rounded,
                      color: Colors.white,
                      size: 18.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    tr('أهدافي', 'Ahdafi'),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                    decoration: BoxDecoration(
                      color: palette.primarySoft,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: db.activeYear,
                        isDense: true,
                        iconSize: 16,
                        iconEnabledColor: palette.primary,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: palette.primary,
                          fontSize: 12.5,
                        ),
                        items: db.years
                            .map(
                              (y) => DropdownMenuItem(
                                value: y.year,
                                child: Text(y.year),
                              ),
                            )
                            .toList(),
                        onChanged: (yr) {
                          if (yr == null) return;
                          setState(() {
                            db.activeYear = yr;
                            _selectedCategoryId = null;
                            _highlightedCategoryId = null;
                          });
                          _persistAndSync();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 5,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (db.shouldShowMonthlyBackupReminder()) ...[
                    Tooltip(
                      message: tr('نسخة احتياطية', 'Backup Reminder'),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: () =>
                            _showMonthlyBackupReminderDialog(context, db),
                        child: Container(
                          width: 32,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: Colors.amber.withValues(alpha: 0.65),
                            ),
                          ),
                          child: const Icon(
                            Icons.shield_outlined,
                            size: 16.5,
                            color: Color(0xFFD97706),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (plan.totalGoalsCount > 0) ...[
                    Tooltip(
                      message: tr('بحث فوري في الأهداف', 'Instant Goal Search'),
                      child: InkWell(
                        key: const ValueKey('topbar_goal_search'),
                        borderRadius: BorderRadius.circular(11),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _openGoalSearchSheet(context, db, plan);
                        },
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: palette.border),
                          ),
                          child: Icon(
                            Icons.search_rounded,
                            size: 17,
                            color: palette.muted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  buildPrivacyToggleBtn(),
                  if (plan.activeGoalsCount > 0) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: tr('المراجعة السريعة', 'Quick Review'),
                      child: InkWell(
                        key: const ValueKey('topbar_quick_review'),
                        borderRadius: BorderRadius.circular(11),
                        onTap: () => _openQuickReview(context, db, plan),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: palette.primarySoft,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: palette.primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Icon(
                            Icons.bolt_rounded,
                            size: 17.5,
                            color: palette.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Padding(
      key: const ValueKey('topbar_secondary'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                _activeTabIndex == 2
                    ? tr('إشعارات المتابعة', 'Goal Reminders')
                    : tr('الإعدادات والنسخ الاحتياطي', 'Settings & Backup'),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: palette.text,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          buildLangToggleBtn(compact: false),
        ],
      ),
    );
  }

  Widget _buildCurrentTabContent(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
    GoalCategory? selectedCat,
  ) {
    if (_activeTabIndex == 1) {
      return ChartsAnalyticsScreen(
        db: db,
        onDataChanged: () {
          setState(() {});
          _persistAndSync();
        },
        onOpenCategory: (cat) {
          setState(() {
            _activeTabIndex = 0;
            _selectedCategoryId = cat.id;
          });
        },
        onGoalProgressUpdated: (cat, goal, prevGoalPct, prevCatTruePct) {
          _checkAndTriggerCelebration(
              cat, goal, prevGoalPct, prevCatTruePct);
        },
      );
    }

    if (_activeTabIndex == 2) {
      final annualText =
          '${plan.annualPercentage(capAt100: db.capAt100).toStringAsFixed(1)}%';
      return RemindersScreen(
        reminders: db.reminders,
        currentYearPlan: plan,
        annualPctText: annualText,
        onRemindersChanged: () => _persistAndSync(syncNotifications: true),
      );
    }

    if (_activeTabIndex == 3) {
      return SettingsBackupScreen(
        db: db,
        storageService: _storageService,
        onSettingsChanged: () {
          AppLang.setCode(db.languageCode);
          setState(() {});
          _persistAndSync(syncNotifications: true);
        },
        onRestoreFromFile: _restoreFromFile,
        onRestoreFromText: _restoreFromText,
        onOpenQuickReview: plan.activeGoalsCount > 0
            ? () => _openQuickReview(context, db, plan)
            : null,
        onOpenMottoEditor: () => _openAnnualMottoSheet(context, db, plan),
        onCreateNewYear: (newYear, copyCategories) async {
          setState(() {
            final existing =
                db.years.where((y) => y.year == newYear).firstOrNull;
            if (existing == null) {
              final clonedCats = copyCategories
                  ? plan.categories
                      .map((c) => c.copy(zeroGoalsForNewYear: true))
                      .toList()
                  : <GoalCategory>[];
              db.years.add(YearPlan(year: newYear, categories: clonedCats));
            }
            db.activeYear = newYear;
            _activeTabIndex = 0;
            _selectedCategoryId = null;
          });
          await _persistAndSync();
          showAppSnackBarWithMessenger(
            _messengerKey.currentState,
            message: tr(
              'تم الانتقال إلى سنة $newYear 📅',
              'Switched to year $newYear 📅',
            ),
          );
        },
        onReopenOnboardingGuide: () =>
            setState(() => _forceShowOnboarding = true),
      );
    }

    if (selectedCat != null) {
      return CategoryDetailScreen(
        category: selectedCat,
        planYear: plan.year,
        capAt100: db.capAt100,
        hideNumbers: db.privacyHideNumbers,
        onDataChanged: () {
          setState(() {});
          _persistAndSync();
        },
        onGoalProgressUpdated: (goal, prevGoalPct, prevCatTruePct) {
          _checkAndTriggerCelebration(
              selectedCat, goal, prevGoalPct, prevCatTruePct);
        },
        onEditOrDeleteCategory: () =>
            _openCategoryEditorDialog(context, plan, existing: selectedCat),
      );
    }

    return _buildPieHomeOverview(context, db, plan);
  }

  ({GoalCategory cat, GoalItem goal, double pct})? _findClosestGoal(
      YearPlan plan) {
    ({GoalCategory cat, GoalItem goal, double pct})? best;
    for (final c in plan.categories) {
      for (final g in c.goals) {
        if (g.isPaused) continue;
        final p = g.rawPercentage;
        if (p >= 65.0 && p < 100.0) {
          if (best == null || p > best.pct) {
            best = (cat: c, goal: g, pct: p);
          }
        }
      }
    }
    return best;
  }

  String _formatSmartCategoryPct(double pct) {
    final rounded1 = (pct * 10).round() / 10.0;
    if ((rounded1 - rounded1.roundToDouble()).abs() >= 0.05 &&
        rounded1.abs() < 100) {
      return '${rounded1.toStringAsFixed(1)}%';
    }
    return '${rounded1.round()}%';
  }

  void _openCategoryQuickPeekSheet(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
    GoalCategory cat,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final palette = StitchPalette.of(sheetCtx);
          final catPct = cat.categoryPercentage(capAt100: db.capAt100);
          final activeGoals = cat.activeGoals;

          void stepGoalInSheet(GoalItem g, double delta) {
            HapticFeedback.lightImpact();
            final prevGoalPct = g.rawPercentage;
            final prevCatTruePct = cat.categoryPercentage(capAt100: true);
            final oldVal = g.current;
            setState(() {
              final next = ((g.current + delta) * 100).round() / 100.0;
              g.current = next < 0 ? 0 : next;
              g.recordProgressUpdate(oldVal, g.current);
            });
            setSheetState(() {});
            _persistAndSync();
            _checkAndTriggerCelebration(cat, g, prevGoalPct, prevCatTruePct);
          }

          void toggleSubInSheet(GoalItem g, GoalSubTask sub) {
            HapticFeedback.lightImpact();
            final prevGoalPct = g.rawPercentage;
            final prevCatTruePct = cat.categoryPercentage(capAt100: true);
            setState(() {
              g.toggleSubTask(sub);
            });
            setSheetState(() {});
            _persistAndSync();
            _checkAndTriggerCelebration(cat, g, prevGoalPct, prevCatTruePct);
          }

          return Padding(
            key: ValueKey('quick_peek_sheet_${cat.id}'),
            padding: EdgeInsets.only(
              left: 18,
              right: 18,
              top: 12,
              bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 18,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: cat.color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(cat.iconData, color: cat.color, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(
                              'تحديث سريع: ${cat.displayName}',
                              'Quick Update: ${cat.displayName}',
                            ),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: palette.text,
                            ),
                          ),
                          Text(
                            tr(
                              'تعديل فوري بدون مغادرة الرئيسية ⚡',
                              'Instant update right from Home ⚡',
                            ),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: cat.color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: NumberTickerText(
                          value: catPct,
                          smartDecimals: true,
                          suffix: '%',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: cat.color,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        setState(() => _selectedCategoryId = cat.id);
                      },
                      child: Text(
                        tr('فتح', 'Open'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: palette.primary,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(sheetCtx),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (activeGoals.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: palette.surfaceAlt,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Text(
                          tr(
                            'لا توجد أهداف نشطة بعد في ${cat.displayName}',
                            'No active goals yet in ${cat.displayName}',
                          ),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: palette.muted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: cat.color,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            setState(() => _selectedCategoryId = cat.id);
                          },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(
                            tr('فتح المجال لإضافة هدف', 'Open to Add Goal'),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(sheetCtx).size.height * 0.52,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: activeGoals.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 9),
                      itemBuilder: (_, idx) {
                        final g = activeGoals[idx];
                        final gPct =
                            g.effectivePercentage(capAt100: db.capAt100);
                        final gRatio = (gPct / 100.0).clamp(0.0, 1.0);
                        final isWeight = g.mode == GoalCalcMode.reverse ||
                            g.mode == GoalCalcMode.excelReverse;
                        final step = g.isDecimal ? 0.1 : 1.0;
                        final wUnit = g.unit.trim().isEmpty
                            ? tr('كجم', 'kg')
                            : trUnit(g.unit);

                        Widget quickBtn({
                          required String label,
                          required Color bg,
                          required Color fg,
                          required VoidCallback onTap,
                        }) {
                          return Material(
                            color: bg,
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: onTap,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 30,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                alignment: Alignment.center,
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      color: fg,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }

                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: palette.surfaceAlt,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: palette.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${g.rawPercentage >= 100 ? "🏅 " : ""}${g.title}',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: palette.text,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () async {
                                      await showQuickGoalValueDialog(
                                        context: sheetCtx,
                                        category: cat,
                                        goal: g,
                                        onApply: (newValue, journalNote) {
                                          HapticFeedback.lightImpact();
                                          final prevGoalPct = g.rawPercentage;
                                          final prevCatTruePct = cat
                                              .categoryPercentage(
                                                  capAt100: true);
                                          final oldVal = g.current;
                                          setState(() {
                                            g.current =
                                                (newValue * 100).round() /
                                                    100.0;
                                            g.recordProgressUpdate(
                                              oldVal,
                                              g.current,
                                              note: journalNote,
                                            );
                                          });
                                          setSheetState(() {});
                                          _persistAndSync();
                                          _checkAndTriggerCelebration(
                                            cat,
                                            g,
                                            prevGoalPct,
                                            prevCatTruePct,
                                          );
                                        },
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: palette.surface,
                                        borderRadius: BorderRadius.circular(8),
                                        border:
                                            Border.all(color: palette.border),
                                      ),
                                      child: Text(
                                        isWeight
                                            ? '${g.formatMaskedValue(g.current, hideNumbers: db.privacyHideNumbers)} / ${g.formatMaskedValue(g.target, hideNumbers: db.privacyHideNumbers)} $wUnit ✎'
                                            : '${g.progressFractionDisplayText(hideNumbers: db.privacyHideNumbers)} ✎',
                                        style: TextStyle(
                                          fontSize: 11.8,
                                          fontWeight: FontWeight.w900,
                                          color: cat.color,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (g.checklist.isNotEmpty) ...[
                                const SizedBox(height: 7),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: g.checklist.map((sub) {
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(9),
                                      onTap: () => toggleSubInSheet(g, sub),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: sub.done
                                              ? cat.color
                                                  .withValues(alpha: 0.14)
                                              : palette.surface,
                                          borderRadius:
                                              BorderRadius.circular(9),
                                          border: Border.all(
                                            color: sub.done
                                                ? cat.color
                                                : palette.border,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              sub.done
                                                  ? Icons.check_circle_rounded
                                                  : Icons
                                                      .radio_button_unchecked_rounded,
                                              size: 13.5,
                                              color: sub.done
                                                  ? cat.color
                                                  : palette.muted,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              sub.title,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: sub.done
                                                    ? cat.color
                                                    : palette.text,
                                                decoration: sub.done
                                                    ? TextDecoration.lineThrough
                                                    : null,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: AnimatedProgressBar(
                                      value: gRatio,
                                      minHeight: 6,
                                      backgroundColor: palette.surface,
                                      color: cat.color,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  if (isWeight) ...[
                                    quickBtn(
                                      label: '-0.1 $wUnit',
                                      bg: cat.color,
                                      fg: Colors.white,
                                      onTap: () => stepGoalInSheet(g, -step),
                                    ),
                                    const SizedBox(width: 6),
                                    quickBtn(
                                      label: '+0.1',
                                      bg: palette.surface,
                                      fg: palette.text,
                                      onTap: () => stepGoalInSheet(g, step),
                                    ),
                                  ] else ...[
                                    quickBtn(
                                      label: g.isDecimal ? '-0.1' : '-',
                                      bg: palette.surface,
                                      fg: palette.text,
                                      onTap: () => stepGoalInSheet(g, -step),
                                    ),
                                    const SizedBox(width: 6),
                                    quickBtn(
                                      label: g.isDecimal
                                          ? '+0.1'
                                          : tr('+1', '+1'),
                                      bg: cat.color,
                                      fg: Colors.white,
                                      onTap: () => stepGoalInSheet(g, step),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openGoalSearchSheet(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
  ) {
    final searchCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final palette = StitchPalette.of(sheetCtx);
          final q = searchCtrl.text.trim().toLowerCase();

          final matches = <({GoalCategory cat, GoalItem goal})>[];
          for (final cat in plan.categories) {
            for (final g in cat.goals) {
              if (q.isEmpty) {
                matches.add((cat: cat, goal: g));
                continue;
              }
              final latestHistoryNote =
                  g.history.isNotEmpty ? g.history.last.note : '';
              final haystack = [
                g.title,
                cat.displayName,
                cat.name,
                g.unit,
                g.note,
                latestHistoryNote,
              ].join(' ').toLowerCase();
              if (haystack.contains(q)) {
                matches.add((cat: cat, goal: g));
              }
            }
          }

          void stepSearchedGoal(GoalCategory cat, GoalItem g, double delta) {
            HapticFeedback.lightImpact();
            final prevGoalPct = g.rawPercentage;
            final prevCatTruePct = cat.categoryPercentage(capAt100: true);
            final oldVal = g.current;
            setState(() {
              final next = ((g.current + delta) * 100).round() / 100.0;
              g.current = next < 0 ? 0 : next;
              g.recordProgressUpdate(oldVal, g.current);
            });
            setSheetState(() {});
            _persistAndSync();
            _checkAndTriggerCelebration(cat, g, prevGoalPct, prevCatTruePct);
          }

          return Padding(
            key: const ValueKey('goal_search_sheet'),
            padding: EdgeInsets.only(
              left: 18,
              right: 18,
              top: 12,
              bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.search_rounded, color: palette.primary, size: 21),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr(
                          'بحث فوري في أهداف ${plan.year}',
                          'Instant Search (${plan.year})',
                        ),
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          color: palette.text,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: palette.primarySoft,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        tr('${matches.length} هدف', '${matches.length} goals'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          color: palette.primary,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(sheetCtx),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('goal_search_input'),
                  controller: searchCtrl,
                  autofocus: true,
                  onChanged: (_) => setSheetState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    hintText: tr(
                      'اكتب اسم الهدف، المجال، أو الملاحظة...',
                      'Type goal name, category, or note...',
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    suffixIcon: searchCtrl.text.isNotEmpty
                        ? IconButton(
                            onPressed: () =>
                                setSheetState(() => searchCtrl.clear()),
                            icon: const Icon(Icons.clear_rounded, size: 18),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 12),
                if (matches.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: palette.surfaceAlt,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      tr(
                        'لا يوجد هدف مطابق لبحثك حالياً',
                        'No matching goals found',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: palette.muted,
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(sheetCtx).size.height * 0.48,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: matches.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final item = matches[idx];
                        final cat = item.cat;
                        final g = item.goal;
                        final gPct =
                            g.effectivePercentage(capAt100: db.capAt100);
                        final isWeight = g.mode == GoalCalcMode.reverse ||
                            g.mode == GoalCalcMode.excelReverse;
                        final step = g.isDecimal ? 0.1 : 1.0;
                        final wUnit = g.unit.trim().isEmpty
                            ? tr('كجم', 'kg')
                            : trUnit(g.unit);

                        return InkWell(
                          borderRadius: BorderRadius.circular(15),
                          onTap: () {
                            Navigator.pop(sheetCtx);
                            setState(() => _selectedCategoryId = cat.id);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surfaceAlt,
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(color: palette.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            cat.color.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            cat.iconData,
                                            size: 12.5,
                                            color: cat.color,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            cat.displayName,
                                            style: TextStyle(
                                              fontSize: 10.8,
                                              fontWeight: FontWeight.w800,
                                              color: cat.color,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (g.isPaused) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        tr('⏸️ مجمّد', '⏸️ Paused'),
                                        style: const TextStyle(
                                          fontSize: 10.8,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFFD97706),
                                        ),
                                      ),
                                    ],
                                    const Spacer(),
                                    Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: NumberTickerText(
                                        value: gPct,
                                        decimals: g.isDecimal ? 1 : 0,
                                        suffix: '%',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                          color: cat.color,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${g.rawPercentage >= 100 ? "🏅 " : ""}${g.title}',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: palette.text,
                                        ),
                                      ),
                                    ),
                                    if (!g.isPaused) ...[
                                      const SizedBox(width: 6),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () => stepSearchedGoal(
                                          cat,
                                          g,
                                          isWeight ? -step : -step,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isWeight
                                                ? cat.color
                                                : palette.surface,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: isWeight
                                                  ? cat.color
                                                  : palette.border,
                                            ),
                                          ),
                                          child: Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Text(
                                              isWeight
                                                  ? '-0.1'
                                                  : (g.isDecimal
                                                      ? '-0.1'
                                                      : '-'),
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w900,
                                                color: isWeight
                                                    ? Colors.white
                                                    : palette.text,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      InkWell(
                                        key: ValueKey('search_tap_val_${g.id}'),
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () async {
                                          await showQuickGoalValueDialog(
                                            context: sheetCtx,
                                            category: cat,
                                            goal: g,
                                            onApply: (newValue, journalNote) {
                                              HapticFeedback.lightImpact();
                                              final prevGoalPct =
                                                  g.rawPercentage;
                                              final prevCatTruePct = cat
                                                  .categoryPercentage(
                                                      capAt100: true);
                                              final oldVal = g.current;
                                              setState(() {
                                                g.current =
                                                    (newValue * 100).round() /
                                                        100.0;
                                                g.recordProgressUpdate(
                                                  oldVal,
                                                  g.current,
                                                  note: journalNote,
                                                );
                                              });
                                              setSheetState(() {});
                                              _persistAndSync();
                                              _checkAndTriggerCelebration(
                                                cat,
                                                g,
                                                prevGoalPct,
                                                prevCatTruePct,
                                              );
                                            },
                                          );
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7.5,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: palette.surface,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: palette.border,
                                            ),
                                          ),
                                          child: Text(
                                            isWeight
                                                ? '${g.formatMaskedValue(g.current, hideNumbers: db.privacyHideNumbers)} $wUnit ✎'
                                                : g.progressFractionDisplayText(
                                                    hideNumbers:
                                                        db.privacyHideNumbers,
                                                  ),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: palette.text,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () =>
                                            stepSearchedGoal(cat, g, step),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isWeight
                                                ? palette.surface
                                                : cat.color,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: isWeight
                                                  ? palette.border
                                                  : cat.color,
                                            ),
                                          ),
                                          child: Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Text(
                                              g.isDecimal ? '+0.1' : '+1',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w900,
                                                color: isWeight
                                                    ? palette.text
                                                    : Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openAnnualMottoSheet(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
  ) {
    final autoPrimary = SmartMottoGenerator.suggestPrimaryMotto(plan);
    final initialText = plan.customMotto.trim().isNotEmpty
        ? plan.customMotto.trim()
        : autoPrimary;
    final mottoCtrl = TextEditingController(text: initialText);
    final suggestions = SmartMottoGenerator.generateSuggestions(plan);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final palette = StitchPalette.of(sheetCtx);
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 12,
              bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        color: palette.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr(
                            'شعار / نية سنة ${plan.year}',
                            'Annual Motto for ${plan.year}',
                          ),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: palette.text,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(sheetCtx),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      'اقترحنا لك شعاراً مستوحى من أهدافك الحالية — يمكنك اختيار أحد المقترحات الذكية، تعديله بكلماتك، أو إلغاؤه وإخفاؤه:',
                      'Tailored automatically from your goals — pick a smart suggestion, write your own, or remove and hide it:',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: palette.muted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('motto_input_field'),
                    controller: mottoCtrl,
                    maxLength: 110,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: tr('شعار سنتك', 'Your Annual Motto'),
                      hintText: autoPrimary,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      suffixIcon: mottoCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () =>
                                  setSheetState(() => mottoCtrl.clear()),
                              icon: const Icon(Icons.clear_rounded, size: 18),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      '✨ مقترحات ذكية بناءً على أهدافك (اضغط للاختيار):',
                      '✨ Smart suggestions based on your goals (tap to pick):',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...suggestions.map((sug) {
                    final selected = mottoCtrl.text.trim() == sug;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setSheetState(() => mottoCtrl.text = sug);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? palette.primarySoft
                                : palette.surfaceAlt,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color:
                                  selected ? palette.primary : palette.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '❝ $sug ❞',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: selected
                                        ? FontWeight.w900
                                        : FontWeight.w700,
                                    color: selected
                                        ? palette.primary
                                        : palette.text,
                                  ),
                                ),
                              ),
                              if (selected)
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 17,
                                  color: palette.primary,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const ValueKey('motto_auto_btn'),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            setState(() {
                              plan.mottoDisabled = false;
                              plan.customMotto = '';
                            });
                            _persistAndSync();
                            Navigator.pop(sheetCtx);
                          },
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              tr('اقتراح تلقائي ✨', 'Auto Suggest ✨'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey('motto_save_btn'),
                          style: FilledButton.styleFrom(
                            backgroundColor: palette.primary,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            final typed = mottoCtrl.text.trim();
                            setState(() {
                              if (typed.isEmpty) {
                                plan.mottoDisabled = true;
                                plan.customMotto = '';
                              } else {
                                plan.mottoDisabled = false;
                                plan.customMotto =
                                    (typed == autoPrimary) ? '' : typed;
                              }
                            });
                            _persistAndSync();
                            Navigator.pop(sheetCtx);
                          },
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              tr('اعتماد الشعار', 'Save Motto'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: TextButton.icon(
                      key: const ValueKey('motto_hide_btn'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        setState(() {
                          plan.mottoDisabled = true;
                          plan.customMotto = '';
                        });
                        _persistAndSync();
                        Navigator.pop(sheetCtx);
                        showAppSnackBarWithMessenger(
                          _messengerKey.currentState,
                          message: tr(
                            'تم إلغاء وإخفاء الشعار (يمكنك تفعيله متى شئت من الإعدادات)',
                            'Motto hidden (re-enable anytime from Settings)',
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.visibility_off_outlined,
                        size: 16,
                      ),
                      label: Text(
                        tr('إلغاء وإخفاء الشعار', 'Remove & Hide Motto'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBentoCategoryCard(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
    StitchPalette palette,
    GoalCategory cat,
    double pct,
  ) {
    final barRatio = (pct / 100.0).clamp(0.0, 1.0);
    final isHighlighted = _highlightedCategoryId == cat.id;
    final activeCount = cat.activeGoals.length;
    final doneCount =
        cat.activeGoals.where((g) => g.rawPercentage >= 100.0).length;
    final allDone = activeCount > 0 && doneCount == activeCount;
    final goalsCountLabel = activeCount == 0
        ? tr('0 أهداف', '0 goals')
        : tr('$doneCount/$activeCount مكتمل', '$doneCount/$activeCount done');

    return LayoutBuilder(
      builder: (ctx, tileConstraints) {
        final h = tileConstraints.maxHeight;
        // When height >= 56px (normal 2-column Bento row), dedicate an entire full-width row to cat.displayName!
        final multiRow = h >= 56;
        final iconBox = multiRow ? 24.0 : 22.0;

        Widget buildProgressWithCountRow({required double barHeight}) {
          return Row(
            children: [
              Expanded(
                child: AnimatedProgressBar(
                  value: barRatio,
                  minHeight: barHeight,
                  backgroundColor: palette.surfaceAlt,
                  color: cat.color,
                ),
              ),
              const SizedBox(width: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  goalsCountLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: allDone ? const Color(0xFF10B981) : palette.muted,
                  ),
                ),
              ),
            ],
          );
        }

        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _selectedCategoryId = cat.id);
          },
          onLongPress: () {
            HapticFeedback.mediumImpact();
            _openCategoryQuickPeekSheet(context, db, plan, cat);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.symmetric(
              horizontal: 10,
              vertical: multiRow ? 6.5 : 4.5,
            ),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isHighlighted ? cat.color : palette.border,
                width: isHighlighted ? 1.8 : 1.0,
              ),
              boxShadow: palette.subtleShadow,
            ),
            child: multiRow
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: iconBox,
                            height: iconBox,
                            decoration: BoxDecoration(
                              color: cat.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              cat.iconData,
                              color: cat.color,
                              size: 14.5,
                            ),
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: NumberTickerText(
                              value: pct,
                              smartDecimals: true,
                              suffix: '%',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12.5,
                                color: cat.color,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            cat.displayName,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: palette.text,
                            ),
                          ),
                        ),
                      ),
                      buildProgressWithCountRow(barHeight: 4.5),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: iconBox,
                            height: iconBox,
                            decoration: BoxDecoration(
                              color: cat.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Icon(
                              cat.iconData,
                              color: cat.color,
                              size: 13.5,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                cat.displayName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.2,
                                  color: palette.text,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: NumberTickerText(
                              value: pct,
                              smartDecimals: true,
                              suffix: '%',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 11.8,
                                color: cat.color,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (h >= 36) buildProgressWithCountRow(barHeight: 4.0),
                    ],
                  ),
          ),
        );
      },
    );
  }

  void _showMonthlyBackupReminderDialog(
    BuildContext context,
    AppDatabasePayload db,
  ) {
    final days = db.daysSinceLastBackup();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.shield_rounded, color: Color(0xFFD97706)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr(
                  'تذكير حماية أهدافك (كل 30 يوم)',
                  '30-Day Local Backup Reminder',
                ),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          days != null
              ? tr(
                  'مرّ $days يوم على آخر نسخة احتياطية خارجية. لأن بياناتك محفوظة محلياً 100% على جهازك لخصوصيتك، يُنصح بحفظ نسخة احتياطية سريعة حتى لا تضيع أهدافك لو تعطل الهاتف.',
                  'It has been $days days since your last external backup. Since your data is 100% offline on your phone, save a quick backup file to keep your annual goals safe.',
                )
              : tr(
                  'مرّ أكثر من 30 يوم بدون حفظ نسخة احتياطية خارجية. احفظ نسخة سريعة الآن لحماية أهداف سنتك من الضياع لو تعطل الهاتف.',
                  'Over 30 days have passed without an external backup. Save a quick backup file now to protect your annual goals.',
                ),
          style: const TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => db.snoozeBackupReminder7Days());
              _persistAndSync();
              Navigator.pop(ctx);
            },
            child: Text(tr('تذكيري بعد 7 أيام', 'Remind in 7 days')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0D9488),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await _storageService.exportAndShareBackup(db);
              if (mounted) {
                setState(() {});
              }
            },
            icon: const Icon(Icons.save_alt_rounded, size: 18),
            label: Text(tr('حفظ نسخة الآن', 'Backup Now')),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroDonutSummaryCard({
    required BuildContext context,
    required StitchPalette palette,
    required AppDatabasePayload db,
    required YearPlan plan,
    required double annualPct,
    required double donutSize,
  }) {
    final activeGoals = plan.activeGoalsCount;
    final activeMotto = SmartMottoGenerator.resolveActiveMotto(plan);
    int completedGoals = 0;
    GoalCategory? topCat;
    double topCatPct = 0.0;

    for (final c in plan.categories) {
      final cp = c.categoryPercentage(capAt100: db.capAt100);
      if (c.activeGoals.isNotEmpty && cp > topCatPct) {
        topCatPct = cp;
        topCat = c;
      }
      for (final g in c.goals) {
        if (!g.isPaused && g.rawPercentage >= 100.0) {
          completedGoals++;
        }
      }
    }

    final highlightedCat = _highlightedCategoryId == null
        ? null
        : plan.categories
            .where((c) => c.id == _highlightedCategoryId)
            .firstOrNull;
    final closest = _findClosestGoal(plan);
    final timeBalance = plan.computeTimeBalance(capAt100: db.capAt100);
    final streakWeeks = plan.computeWeeklyStreak();
    final showStreak = streakWeeks > 0 && annualPct > 0;
    final timeBalanceColor = switch (timeBalance.status) {
      TimeBalanceStatus.ahead => const Color(0xFF10B981),
      TimeBalanceStatus.behind => const Color(0xFFD97706),
      _ => palette.primary,
    };

    final headlineText = activeGoals == 0
        ? tr(
            'ابدأ بإضافة أهدافك لـ ${plan.year}',
            'Start adding goals for ${plan.year}',
          )
        : (completedGoals == 0
            ? tr(
                '0 من $activeGoals هدف مكتمل',
                '0 of $activeGoals goals done',
              )
            : tr(
                '$completedGoals من $activeGoals هدف مكتمل 🎉',
                '$completedGoals of $activeGoals goals done 🎉',
              ));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.border),
        boxShadow: palette.subtleShadow,
      ),
      child: Row(
        children: [
          InteractiveGoalsPieChart(
            categories: plan.categories,
            year: plan.year,
            annualPercentage: annualPct,
            capAt100: db.capAt100,
            highlightedCategoryId: highlightedCat?.id,
            size: donutSize,
            onCenterTap: () {
              if (_highlightedCategoryId != null) {
                setState(() => _highlightedCategoryId = null);
              }
            },
            onCategoryTap: (cat) {
              setState(() {
                if (_highlightedCategoryId == cat.id) {
                  _selectedCategoryId = cat.id;
                } else {
                  _highlightedCategoryId = cat.id;
                }
              });
            },
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          headlineText,
                          style: TextStyle(
                            fontSize: 13.8,
                            fontWeight: FontWeight.w900,
                            color: palette.text,
                          ),
                        ),
                      ),
                    ),
                    if (showStreak) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          tr(
                            '🔥 $streakWeeks أسبوع',
                            '🔥 ${streakWeeks}w',
                          ),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFD97706),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                if (highlightedCat != null)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: highlightedCat.color,
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => setState(
                        () => _selectedCategoryId = highlightedCat.id,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tr(
                            'فتح ${highlightedCat.displayName} ←',
                            'Open ${highlightedCat.displayName} →',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  )
                else if (activeMotto.isNotEmpty)
                  InkWell(
                    key: const ValueKey('home_annual_motto_banner'),
                    borderRadius: BorderRadius.circular(9),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _openAnnualMottoSheet(context, db, plan);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Icon(
                            SmartMottoGenerator.isUsingAutoMotto(plan)
                                ? Icons.auto_awesome_rounded
                                : Icons.format_quote_rounded,
                            size: 13.5,
                            color: palette.primary,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '❝ $activeMotto ❞',
                              maxLines: 2,
                              style: TextStyle(
                                fontSize: 11.6,
                                height: 1.32,
                                fontWeight: FontWeight.w700,
                                color: palette.muted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.edit_outlined,
                            size: 13,
                            color: palette.muted,
                          ),
                        ],
                      ),
                    ),
                  )
                else if (closest != null)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () =>
                        setState(() => _selectedCategoryId = closest.cat.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        tr(
                          '🔥 أقرب للختم: ${closest.goal.title} (${closest.pct.round()}%)',
                          '🔥 Almost done: ${closest.goal.title} (${closest.pct.round()}%)',
                        ),
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 11.4,
                          fontWeight: FontWeight.w800,
                          color: palette.primary,
                        ),
                      ),
                    ),
                  )
                else if (topCat != null)
                  Text(
                    tr(
                      'الأعلى إنجازاً: ${topCat.displayName} (${_formatSmartCategoryPct(topCatPct)})',
                      'Top category: ${topCat.displayName} (${_formatSmartCategoryPct(topCatPct)})',
                    ),
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 11.4,
                      fontWeight: FontWeight.w700,
                      color: palette.muted,
                    ),
                  )
                else if (activeGoals > 0)
                  Text(
                    timeBalance.shortBadgeText,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 11.4,
                      fontWeight: FontWeight.w800,
                      color: timeBalanceColor,
                    ),
                  )
                else
                  Text(
                    tr(
                      'اضغط على أي مجال بالأسفل لإضافة أهدافك',
                      'Tap any category below to add your goals',
                    ),
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 11.4,
                      fontWeight: FontWeight.w600,
                      color: palette.muted,
                    ),
                  ),
                if (highlightedCat == null &&
                    activeMotto.isNotEmpty &&
                    closest != null) ...[
                  const SizedBox(height: 3),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () =>
                        setState(() => _selectedCategoryId = closest.cat.id),
                    child: Text(
                      tr(
                        '🔥 أقرب للختم: ${closest.goal.title} (${closest.pct.round()}%)',
                        '🔥 Almost done: ${closest.goal.title} (${closest.pct.round()}%)',
                      ),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 10.8,
                        fontWeight: FontWeight.w800,
                        color: palette.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPieHomeOverview(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
  ) {
    final palette = StitchPalette.of(context);
    final annualPct = plan.annualPercentage(capAt100: db.capAt100);

    if (_reorderCategoriesMode) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: palette.primarySoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.primary.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    tr(
                      'اسحب المجالات لترتيبها كما تفضل',
                      'Drag categories to reorder them as you prefer',
                    ),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      setState(() => _reorderCategoriesMode = false),
                  child: Text(
                    tr('تم', 'Done'),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: palette.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              itemCount: plan.categories.length,
              onReorderItem: (oldIndex, newIndex) {
                setState(() {
                  final moved = plan.categories.removeAt(oldIndex);
                  plan.categories.insert(newIndex, moved);
                });
                _persistAndSync();
              },
              itemBuilder: (ctx, idx) {
                final cat = plan.categories[idx];
                return Card(
                  key: ValueKey(cat.id),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(cat.iconData, color: cat.color),
                    title: Text(
                      cat.displayName,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    trailing: const Icon(Icons.drag_handle_rounded),
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final count = plan.categories.length;

        Widget buildSectionHeader() {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      tr('مجالات الحياة ($count)', 'Life Categories ($count)'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: palette.muted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (count > 1) ...[
                          InkWell(
                            key: const ValueKey('home_reorder_categories_btn'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _reorderCategoriesMode =
                                  !_reorderCategoriesMode);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.swap_vert_rounded,
                                    size: 14.5,
                                    color: palette.muted,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    tr('ترتيب', 'Reorder'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: palette.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _openCategoryEditorDialog(context, plan),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            child: Text(
                              tr('+ مجال جديد', '+ New Category'),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: palette.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        // Fit Hero Donut Card + 2-Column Bento Grid on ONE single screen without scrolling!
        if (count > 0 && count <= 10 && constraints.maxHeight >= 330) {
          final rowCount = (count + 1) ~/ 2;
          final double ratio =
              rowCount >= 5 ? 0.175 : (rowCount == 4 ? 0.19 : 0.205);
          final donutSize =
              (constraints.maxHeight * ratio).clamp(96.0, 114.0);

          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeroDonutSummaryCard(
                  context: context,
                  palette: palette,
                  db: db,
                  plan: plan,
                  annualPct: annualPct,
                  donutSize: donutSize,
                ),
                buildSectionHeader(),
                Expanded(
                  child: Column(
                    children: [
                      for (int r = 0; r < rowCount; r++) ...[
                        if (r > 0) const SizedBox(height: 7),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: _buildBentoCategoryCard(
                                  context,
                                  db,
                                  plan,
                                  palette,
                                  plan.categories[r * 2],
                                  plan.categories[r * 2]
                                      .categoryPercentage(capAt100: db.capAt100),
                                ),
                              ),
                              if (r * 2 + 1 < count) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildBentoCategoryCard(
                                    context,
                                    db,
                                    plan,
                                    palette,
                                    plan.categories[r * 2 + 1],
                                    plan.categories[r * 2 + 1]
                                        .categoryPercentage(
                                            capAt100: db.capAt100),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        // Fallback scrollable layout for empty state, >10 categories, or short landscape viewports
        final rowCount = (count + 1) ~/ 2;
        return ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            if (count > 0)
              _buildHeroDonutSummaryCard(
                context: context,
                palette: palette,
                db: db,
                plan: plan,
                annualPct: annualPct,
                donutSize: 112,
              )
            else
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: palette.border),
                  boxShadow: palette.subtleShadow,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: palette.primarySoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.pie_chart_rounded,
                        color: palette.primary,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      tr(
                        'ابدأ سنتك ${plan.year} بتنظيم هادئ',
                        'Start your ${plan.year} plan with clarity',
                      ),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: palette.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr(
                        'أضف مجالات حياتك لتظهر حلقة الإنجاز السنوية وبطاقات المتابعة في شاشة واحدة.',
                        'Add your life categories to view your annual progress ring and cards on one screen.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.muted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => _openCategoryEditorDialog(context, plan),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(
                        tr('إضافة مجال جديد', 'Add New Category'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            if (count > 0) ...[
              buildSectionHeader(),
              for (int r = 0; r < rowCount; r++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(
                    height: 66,
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildBentoCategoryCard(
                            context,
                            db,
                            plan,
                            palette,
                            plan.categories[r * 2],
                            plan.categories[r * 2]
                                .categoryPercentage(capAt100: db.capAt100),
                          ),
                        ),
                        if (r * 2 + 1 < count) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildBentoCategoryCard(
                              context,
                              db,
                              plan,
                              palette,
                              plan.categories[r * 2 + 1],
                              plan.categories[r * 2 + 1]
                                  .categoryPercentage(capAt100: db.capAt100),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  void _openCategoryEditorDialog(
    BuildContext context,
    YearPlan plan, {
    GoalCategory? existing,
  }) {
    final nameCtrl = TextEditingController(text: existing?.displayName ?? '');
    String selectedIconKey = existing?.iconKey ??
        CategoryIconCatalog
            .presets[plan.categories.length % CategoryIconCatalog.presets.length]
            .iconKey;
    int selectedColor = existing?.colorValue ??
        CategoryIconCatalog
            .presets[plan.categories.length % CategoryIconCatalog.presets.length]
            .colorValue;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                existing == null
                    ? tr('إضافة مجال جديد', 'Add New Category')
                    : tr('تعديل أو مسح المجال', 'Edit or Delete Category'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: tr('اسم المجال', 'Category Name'),
                  hintText: tr('مثال: الصحي أو المالي', 'e.g., Health or Finance'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                tr('اختر الأيقونة واللون:', 'Choose Icon & Color:'),
                style:
                    const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: CategoryIconCatalog.presets.map((p) {
                  final active = selectedIconKey == p.iconKey;
                  return InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: () => setSheetState(() {
                      selectedIconKey = p.iconKey;
                      selectedColor = p.colorValue;
                    }),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: p.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: active ? p.color : Colors.transparent,
                          width: 2.2,
                        ),
                      ),
                      child: Icon(p.icon, color: p.color, size: 22),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0D9488),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () {
                        final name = nameCtrl.text.trim();
                        if (name.isEmpty) return;
                        setState(() {
                          if (existing != null) {
                            existing.name = name;
                            existing.iconKey = selectedIconKey;
                            existing.colorValue = selectedColor;
                          } else {
                            plan.categories.add(
                              GoalCategory(
                                id: 'cat_${DateTime.now().microsecondsSinceEpoch}',
                                name: name,
                                iconKey: selectedIconKey,
                                colorValue: selectedColor,
                              ),
                            );
                          }
                        });
                        _persistAndSync();
                        Navigator.pop(ctx);
                      },
                      child: Text(
                        tr('حفظ المجال', 'Save Category'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  if (existing != null) ...[
                    const SizedBox(width: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: ctx,
                          builder: (dCtx) => AlertDialog(
                            title: Text(
                              tr('تأكيد مسح المجال', 'Confirm Delete Category'),
                            ),
                            content: Text(
                              tr(
                                'هل أنت متأكد من مسح مجال "${existing.displayName}" بجميع أهدافه؟',
                                'Are you sure you want to delete "${existing.displayName}" and all its goals?',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx, false),
                                child: Text(tr('إلغاء', 'Cancel')),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: Colors.redAccent),
                                onPressed: () => Navigator.pop(dCtx, true),
                                child: Text(tr('مسح', 'Delete')),
                              ),
                            ],
                          ),
                        );
                        if (confirm != true) return;
                        if (ctx.mounted) Navigator.pop(ctx);

                        final oldIdx = plan.categories.indexOf(existing);
                        setState(() {
                          plan.categories.remove(existing);
                          if (_selectedCategoryId == existing.id) {
                            _selectedCategoryId = null;
                          }
                        });
                        _persistAndSync();

                        showAppSnackBarWithMessenger(
                          _messengerKey.currentState,
                          message: tr(
                            'تم مسح مجال "${existing.displayName}"',
                            'Deleted category "${existing.displayName}"',
                          ),
                          action: SnackBarAction(
                            label: tr('تراجع', 'Undo'),
                            onPressed: () {
                              setState(() {
                                plan.categories.insert(
                                  oldIdx.clamp(0, plan.categories.length),
                                  existing,
                                );
                              });
                              _persistAndSync();
                            },
                          ),
                        );
                      },
                      child: Text(tr('مسح المجال', 'Delete')),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppLockScreen extends StatefulWidget {
  final AppDatabasePayload db;
  final StorageBackupService storageService;
  final VoidCallback onUnlockSuccess;
  final VoidCallback onRetryBiometric;

  const AppLockScreen({
    super.key,
    required this.db,
    required this.storageService,
    required this.onUnlockSuccess,
    required this.onRetryBiometric,
  });

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final TextEditingController _pinCtrl = TextEditingController();
  String? _error;
  int _failedAttempts = 0;
  int _lockoutUntilMs = 0;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _loadPersistedLockout();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pinCtrl.dispose();
    super.dispose();
  }

  int get _remainingLockoutSeconds {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_lockoutUntilMs <= nowMs) return 0;
    return ((_lockoutUntilMs - nowMs) / 1000).ceil();
  }

  Future<void> _loadPersistedLockout() async {
    final state = await widget.storageService.loadPinLockoutState();
    if (!mounted) return;
    setState(() {
      _failedAttempts = state.failedAttempts;
      _lockoutUntilMs = state.lockoutUntilMs;
    });
    if (_remainingLockoutSeconds > 0) {
      _startCountdown();
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_remainingLockoutSeconds <= 0) {
        t.cancel();
        setState(() {
          _error = null;
        });
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _verifyPin() async {
    final rem = _remainingLockoutSeconds;
    if (rem > 0) {
      setState(() {
        _error = tr(
          'تم قفل المحاولات مؤقتاً — انتظر $rem ثانية',
          'Too many attempts — wait $rem seconds',
        );
      });
      return;
    }

    final candidate = _pinCtrl.text.trim();
    if (widget.db.verifyPin(candidate)) {
      _countdownTimer?.cancel();
      await widget.storageService.savePinLockoutState(
        failedAttempts: 0,
        lockoutUntilMs: 0,
      );
      if (mounted) {
        widget.onUnlockSuccess();
      }
      return;
    }

    final nextAttempts = _failedAttempts + 1;
    int nextLockoutMs = 0;
    String? secEvent = 'PIN_AUTH_FAILED';

    if (nextAttempts >= PinSecurityHelper.maxFailedAttempts) {
      final tier = (nextAttempts - PinSecurityHelper.maxFailedAttempts)
          .clamp(0, 4);
      final waitSecs = PinSecurityHelper.baseLockoutSeconds * (1 << tier);
      nextLockoutMs =
          DateTime.now().millisecondsSinceEpoch + (waitSecs * 1000);
      secEvent = 'PIN_LOCKOUT_TRIGGERED_${waitSecs}S';
    }

    await widget.storageService.savePinLockoutState(
      failedAttempts: nextAttempts,
      lockoutUntilMs: nextLockoutMs,
      securityEventCode: secEvent,
    );

    if (!mounted) return;
    _pinCtrl.clear();
    setState(() {
      _failedAttempts = nextAttempts;
      _lockoutUntilMs = nextLockoutMs;
      final waitNow = _remainingLockoutSeconds;
      if (waitNow > 0) {
        _error = tr(
          'محاولات خاطئة متكررة — تم قفل الإدخال لمدة $waitNow ثانية',
          'Repeated wrong PIN — locked for $waitNow seconds',
        );
        _startCountdown();
      } else {
        final left = PinSecurityHelper.maxFailedAttempts - nextAttempts;
        _error = tr(
          'الرمز غير صحيح (متبقي $left محاولات قبل القفل المؤقت)',
          'Incorrect PIN ($left attempts left before temporary lockout)',
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final lockedOutSecs = _remainingLockoutSeconds;
    final isCoolingDown = lockedOutSecs > 0;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.fingerprint_rounded,
                    size: 64,
                    color: Color(0xFF14B8A6),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    tr(
                      'التطبيق محمي بقفل الخصوصية',
                      'App Protected by Privacy Lock',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: widget.onRetryBiometric,
                    icon: const Icon(Icons.lock_open_rounded),
                    label: Text(
                      tr(
                        'فتح بالبصمة / FaceID',
                        'Unlock with Biometrics / FaceID',
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  if (widget.db.hasPinConfigured) ...[
                    const SizedBox(height: 20),
                    TextField(
                      controller: _pinCtrl,
                      enabled: !isCoolingDown,
                      obscureText: true,
                      maxLength: 6,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textAlign: TextAlign.center,
                      onSubmitted: (_) => _verifyPin(),
                      decoration: InputDecoration(
                        labelText: isCoolingDown
                            ? tr(
                                'الإدخال مقفل مؤقتاً ($lockedOutSecs ث)',
                                'Temporarily locked ($lockedOutSecs s)',
                              )
                            : tr(
                                'أو أدخل رمز PIN الاحتياطي',
                                'Or enter backup PIN',
                              ),
                        errorText: _error,
                        errorMaxLines: 2,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: isCoolingDown ? null : _verifyPin,
                      child: Text(
                        isCoolingDown
                            ? tr(
                                'انتظر $lockedOutSecs ثانية',
                                'Wait $lockedOutSecs seconds',
                              )
                            : tr('دخول بالرمز', 'Unlock with PIN'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
