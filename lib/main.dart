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
import 'utils/pin_security.dart';
import 'widgets/confetti_overlay.dart';
import 'widgets/pie_chart_widget.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kReleaseMode) {
    ErrorWidget.builder = (_) => const Center(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'حدث خطأ غير متوقع في العرض — يرجى إعادة فتح الشاشة',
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
  bool _reorderCategoriesMode = false;
  CelebrationEvent? _celebrationEvent;
  DateTime? _backgroundedAt;

  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootApp();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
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
        _attemptBiometricUnlock();
      }
    }
  }

  Future<void> _bootApp() async {
    await NotificationBiometricService.instance.init(
      onGoalIncrement: _handleQuickIncrementFromNotification,
    );
    final loaded = await _storageService.loadDatabase();
    setState(() {
      _db = loaded;
      _isLocked = loaded.biometricLockEnabled;
    });

    await HomeWidgetService.setSecureScreen(loaded.biometricLockEnabled);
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
    }
  }

  Future<void> _persistAndSync({bool syncNotifications = false}) async {
    final db = _db;
    if (db == null) return;
    await _storageService.saveDatabase(db);
    await HomeWidgetService.setSecureScreen(db.biometricLockEnabled);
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
        message: 'كفو! أنجزت الجرد السريع وحدّثت $updatedCount أهداف ⚡',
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
      setState(() {
        _celebrationEvent = CelebrationEvent(
          title: 'ما شاء الله! ختمت مجال ${cat.name} بالكامل 100%',
          subtitle: 'أكملت جميع أهداف هذا المجال بنجاح باهر',
          isCategoryMilestone: true,
        );
      });
    } else if (prevGoalPct < 100.0 && nowGoalPct >= 100.0) {
      setState(() {
        _celebrationEvent = CelebrationEvent(
          title: 'كفو! حققت الهدف بنجاح 100%',
          subtitle: 'أتممت: ${goal.title}',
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
        message: 'تمت استعادة جميع أهدافك وسنواتك بنجاح ✅',
      );
    } on FormatException catch (fe) {
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: fe.message,
      );
    } catch (_) {
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: 'تعذرت استعادة الملف، تأكد من اختيار نسخة احتياطية صالحة',
      );
    }
  }

  Future<void> _restoreFromText(String jsonText) async {
    try {
      final restored = _storageService.parseAndValidateBackupJson(jsonText);
      _preserveDeviceLockOnRestore(restored);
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
        message: 'تمت استعادة أهدافك من الكود بنجاح ✅',
      );
    } on FormatException catch (fe) {
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: fe.message,
      );
    } catch (_) {
      showAppSnackBarWithMessenger(
        _messengerKey.currentState,
        message: 'كود النسخة الاحتياطية غير صالح',
      );
    }
  }

  ThemeData _buildTheme({required bool isDark}) {
    const seed = Color(0xFF0D9488);
    const snackTheme = SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(0xFF1E293B),
      contentTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
      actionTextColor: Color(0xFF2DD4BF),
      closeIconColor: Colors.white70,
    );
    if (isDark) {
      return ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0D1117),
        snackBarTheme: snackTheme,
      );
    }
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      snackBarTheme: snackTheme,
    );
  }

  @override
  Widget build(BuildContext context) {
    final db = _db;
    final isDark = db?.darkMode ?? true;

    return MaterialApp(
      title: 'أهدافي السنوية',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messengerKey,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: _buildTheme(isDark: false),
      darkTheme: _buildTheme(isDark: true),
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
              onUnlockSuccess: () => setState(() => _isLocked = false),
              onRetryBiometric: _attemptBiometricUnlock,
            );
          }

          if (!db.onboardingCompleted || _forceShowOnboarding) {
            return OnboardingWizardScreen(
              initialYear: db.activeYear,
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
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_activeTabIndex != 1) ...[
                  _buildTopBar(context, db, plan, selectedCat),
                  const SizedBox(height: 10),
                ],
                Expanded(
                  child:
                      _buildCurrentTabContent(context, db, plan, selectedCat),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _activeTabIndex,
          onDestinationSelected: (idx) {
            _messengerKey.currentState?.clearSnackBars();
            setState(() {
              _activeTabIndex = idx;
              if (idx == 0) _selectedCategoryId = null;
            });
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.pie_chart_outline_rounded),
              selectedIcon: Icon(Icons.pie_chart_rounded),
              label: 'الرئيسية',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_rounded),
              selectedIcon: Icon(Icons.insert_chart_rounded),
              label: 'الإحصائيات',
            ),
            NavigationDestination(
              icon: Icon(Icons.notifications_none_rounded),
              selectedIcon: Icon(Icons.notifications_rounded),
              label: 'الإشعارات',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: 'الإعدادات',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
    GoalCategory? selectedCat,
  ) {
    if (_activeTabIndex == 0 && selectedCat != null) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          OutlinedButton.icon(
            onPressed: () {
              _messengerKey.currentState?.clearSnackBars();
              setState(() => _selectedCategoryId = null);
            },
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('رجوع للدائرة'),
            style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () =>
                _openCategoryEditorDialog(context, plan, existing: selectedCat),
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: const Text('تعديل / مسح المجال'),
          ),
        ],
      );
    }

    if (_activeTabIndex == 0) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'أهدافي السنوية',
            style: TextStyle(fontSize: 18.5, fontWeight: FontWeight.w900),
          ),
          Row(
            children: [
              if (plan.activeGoalsCount > 0)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'الجرد السريع بدقيقة',
                  onPressed: () => _openQuickReview(context, db, plan),
                  icon: const Icon(
                    Icons.bolt_rounded,
                    color: Color(0xFFF97316),
                  ),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'إضافة مجال جديد',
                onPressed: () => _openCategoryEditorDialog(context, plan),
                icon: const Icon(
                  Icons.add_circle_outline_rounded,
                  color: Color(0xFF14B8A6),
                ),
              ),
              if (plan.categories.length > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'ترتيب المجالات بالسحب',
                  onPressed: () => setState(
                      () => _reorderCategoriesMode = !_reorderCategoriesMode),
                  icon: Icon(
                    Icons.swap_vert_rounded,
                    color: _reorderCategoriesMode
                        ? const Color(0xFF14B8A6)
                        : null,
                  ),
                ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: db.activeYear,
                    isDense: true,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 13,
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
                      });
                      _persistAndSync();
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        _activeTabIndex == 2 ? 'إشعارات المتابعة' : 'الإعدادات والنسخ الاحتياطي',
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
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
          setState(() {});
          _persistAndSync();
        },
        onRestoreFromFile: _restoreFromFile,
        onRestoreFromText: _restoreFromText,
        onOpenQuickReview: plan.activeGoalsCount > 0
            ? () => _openQuickReview(context, db, plan)
            : null,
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
            message: 'تم الانتقال إلى سنة $newYear 📅',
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

  Widget _buildSlimCategoryTile(
    ThemeData theme,
    GoalCategory cat,
    double pct,
  ) {
    final barRatio = (pct / 100.0).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (ctx, tileConstraints) {
        final boxSize =
            (tileConstraints.maxHeight - 8).clamp(24.0, 34.0);
        return InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () => setState(() => _selectedCategoryId = cat.id),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.32),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.16),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: boxSize,
                  height: boxSize,
                  decoration: BoxDecoration(
                    color: cat.color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: cat.color.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(
                    cat.iconData,
                    color: cat.color,
                    size: (boxSize * 0.54).clamp(14.0, 18.0),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    cat.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 42,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: barRatio,
                      minHeight: 4.5,
                      backgroundColor: theme.colorScheme.surface,
                      valueColor: AlwaysStoppedAnimation<Color>(cat.color),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: SizedBox(
                    width: 44,
                    child: Text(
                      _formatSmartCategoryPct(pct),
                      textAlign: TextAlign.left,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPieHomeOverview(
    BuildContext context,
    AppDatabasePayload db,
    YearPlan plan,
  ) {
    final theme = Theme.of(context);
    final annualPct = plan.annualPercentage(capAt100: db.capAt100);
    final closest = _findClosestGoal(plan);

    if (_reorderCategoriesMode) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF0D9488).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'اسحب المجالات لترتيبها كما تفضل',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                TextButton(
                  onPressed: () =>
                      setState(() => _reorderCategoriesMode = false),
                  child: const Text('تم'),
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
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  child: ListTile(
                    leading: Icon(cat.iconData, color: cat.color),
                    title: Text(cat.name,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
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
        // Fit Pie Chart + all categories on ONE single screen without scrolling (even on zoomed displays!)
        if (count > 0 && count <= 9 && constraints.maxHeight >= 340) {
          final chartSize = (constraints.maxHeight * 0.305).clamp(136.0, 192.0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InteractiveGoalsPieChart(
                  categories: plan.categories,
                  year: plan.year,
                  annualPercentage: annualPct,
                  capAt100: db.capAt100,
                  size: chartSize,
                  onCategoryTap: (cat) =>
                      setState(() => _selectedCategoryId = cat.id),
                ),
                const SizedBox(height: 6),
                if (closest != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () =>
                          setState(() => _selectedCategoryId = closest.cat.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF0D9488).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color:
                                const Color(0xFF0D9488).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '🔥 قربت تختم: ${closest.goal.title} (${closest.pct.round()}%)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const Text(
                              'أكمله ‹',
                              style: TextStyle(
                                color: Color(0xFF14B8A6),
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      'اضغط على أي مجال في الدائرة أو القائمة لعرض أهدافه',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      for (int i = 0; i < count; i++) ...[
                        if (i > 0) const SizedBox(height: 5.5),
                        Expanded(
                          child: _buildSlimCategoryTile(
                            theme,
                            plan.categories[i],
                            plan.categories[i]
                                .categoryPercentage(capAt100: db.capAt100),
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

        // Fallback scrollable layout only if user adds 9+ categories or empty state
        return ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            InteractiveGoalsPieChart(
              categories: plan.categories,
              year: plan.year,
              annualPercentage: annualPct,
              capAt100: db.capAt100,
              size: 196,
              onCategoryTap: (cat) =>
                  setState(() => _selectedCategoryId = cat.id),
            ),
            const SizedBox(height: 10),
            for (final cat in plan.categories)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: SizedBox(
                  height: 48,
                  child: _buildSlimCategoryTile(
                    theme,
                    cat,
                    cat.categoryPercentage(capAt100: db.capAt100),
                  ),
                ),
              ),
            if (plan.categories.isEmpty)
              OutlinedButton.icon(
                onPressed: () => _openCategoryEditorDialog(context, plan),
                icon: const Icon(Icons.add_rounded),
                label: const Text('إضافة مجال جديد'),
              ),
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
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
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
                existing == null ? 'إضافة مجال جديد' : 'تعديل أو مسح المجال',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: 'اسم المجال',
                  hintText: 'مثال: الصحي أو المالي',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'اختر الأيقونة واللون:',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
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
                      child: const Text(
                        'حفظ المجال',
                        style: TextStyle(fontWeight: FontWeight.w800),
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
                            title: const Text('تأكيد مسح المجال'),
                            content: Text(
                              'هل أنت متأكد من مسح مجال "${existing.name}" بجميع أهدافه؟',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx, false),
                                child: const Text('إلغاء'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: Colors.redAccent),
                                onPressed: () => Navigator.pop(dCtx, true),
                                child: const Text('مسح'),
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
                          message: 'تم مسح مجال "${existing.name}"',
                          action: SnackBarAction(
                            label: 'تراجع',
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
                      child: const Text('مسح المجال'),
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
        _error = 'تم قفل المحاولات مؤقتاً — انتظر $rem ثانية';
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
        _error =
            'محاولات خاطئة متكررة — تم قفل الإدخال لمدة $waitNow ثانية';
        _startCountdown();
      } else {
        final left = PinSecurityHelper.maxFailedAttempts - nextAttempts;
        _error = 'الرمز غير صحيح (متبقي $left محاولات قبل القفل المؤقت)';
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
                  const Text(
                    'التطبيق محمي بقفل الخصوصية',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: widget.onRetryBiometric,
                    icon: const Icon(Icons.lock_open_rounded),
                    label: const Text('فتح بالبصمة / FaceID'),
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
                            ? 'الإدخال مقفل مؤقتاً ($lockedOutSecs ث)'
                            : 'أو أدخل رمز PIN الاحتياطي',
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
                            ? 'انتظر $lockedOutSecs ثانية'
                            : 'دخول بالرمز',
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
