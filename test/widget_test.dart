import 'package:ahdafi_app/main.dart';
import 'package:ahdafi_app/models/goal_models.dart';
import 'package:ahdafi_app/services/pdf_report_service.dart';
import 'package:ahdafi_app/services/storage_backup_service.dart';
import 'package:ahdafi_app/services/year_wrapped_service.dart';
import 'package:ahdafi_app/utils/app_snackbar.dart';
import 'package:ahdafi_app/utils/app_strings.dart';
import 'package:ahdafi_app/utils/goal_templates.dart';
import 'package:ahdafi_app/utils/smart_motto_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    AppLang.setCode('ar');
  });

  test('Decimal weight formatting, history log, and smart pace calculator', () {
    final weightGoal = GoalItem(
      id: 'w1',
      title: 'الوصول إلى 90 كجم',
      startValue: 120.0,
      current: 114.0,
      target: 90.0,
      isDecimal: true,
      unit: 'كجم',
      mode: GoalCalcMode.reverse,
    );

    weightGoal.recordProgressUpdate(114.0, 113.5);
    weightGoal.recordProgressUpdate(113.5, 113.0);
    // Coalesced rapid updates keep baseline + latest entry
    expect(weightGoal.history.length, 2);
    expect(weightGoal.history.first.value, 114.0);
    expect(weightGoal.history.last.value, 113.0);

    final pace2027 = weightGoal.smartRequiredPaceArabic('2027');
    expect(pace2027, isNotNull);
    expect(pace2027, contains('90.0'));
  });

  test('Checklist sub-tasks auto-increment normal goal and persist in JSON', () {
    final service = StorageBackupService();
    final coursesGoal = GoalItem(
      id: 'g_courses',
      title: 'الحصول على دورتين',
      current: 0,
      target: 2,
      checklist: [
        GoalSubTask(id: 's1', title: 'دورة القيادة'),
        GoalSubTask(id: 's2', title: 'دورة الإدارة'),
      ],
    );

    coursesGoal.toggleSubTask(coursesGoal.checklist.first);
    expect(coursesGoal.current, 1.0);
    expect(coursesGoal.checkedSubTasksCount, 1);

    final db = AppDatabasePayload(
      activeYear: '2027',
      onboardingCompleted: true,
      years: [
        YearPlan(
          year: '2027',
          categories: [
            GoalCategory(
              id: 'c1',
              name: 'الوظيفي',
              iconKey: 'briefcase',
              colorValue: 0xFF3B82F6,
              goals: [coursesGoal],
            ),
          ],
        ),
      ],
    );

    final jsonStr = db.toPrettyJsonString();
    final restored = service.parseAndValidateBackupJson(jsonStr);
    final restoredGoal =
        restored.currentYearPlan.categories.first.goals.first;

    expect(restoredGoal.checklist.length, 2);
    expect(restoredGoal.checklist.first.done, isTrue);
    expect(restoredGoal.history.isNotEmpty, isTrue);
  });

  testWidgets(
      'Fresh user sees step-by-step onboarding with zero pre-selected categories while keeping options visible',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const AhdafiAnnualGoalsApp());
    await tester.pumpAndSettle();

    expect(find.text('خطوة 1 من 4'), findsOneWidget);
    expect(find.text('أهلاً بك في أهدافي السنوية'), findsOneWidget);

    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();

    expect(find.text('خطوة 2 من 4'), findsOneWidget);
    expect(find.text('المجالات المختارة: 0'), findsOneWidget);
    expect(find.text('الصحي'), findsOneWidget);
    expect(find.text('الجانب الشرعي', skipOffstage: false), findsOneWidget);

    await tester.tap(find.text('الصحي'));
    await tester.pumpAndSettle();
    expect(find.text('المجالات المختارة: 1'), findsOneWidget);
  });

  testWidgets(
      'Undo SnackBar auto-dismisses even when Android accessibleNavigation is true',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(accessibleNavigation: true),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showAppSnackBar(
                      ctx,
                      message: 'تم مسح الإشعار "مراجعة أهدافي الأسبوعية"',
                      action: SnackBarAction(
                        label: 'تراجع',
                        onPressed: () {},
                      ),
                    );
                  },
                  child: const Text('Trigger'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.text('تم مسح الإشعار "مراجعة أهدافي الأسبوعية"'),
      findsOneWidget,
    );

    // Wait past the 4-second auto-dismiss timer
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(
      find.text('تم مسح الإشعار "مراجعة أهدافي الأسبوعية"'),
      findsNothing,
    );
  });

  testWidgets(
      'Paused goals are excluded from percentages and PDF report generates valid %PDF-1.4 bytes',
      (WidgetTester tester) async {
    final activeGoal = GoalItem(
      id: 'g1',
      title: 'ادخار شهري',
      current: 8,
      target: 10,
    );
    final pausedGoal = GoalItem(
      id: 'g2',
      title: 'سفرة مؤجلة',
      current: 0,
      target: 1,
      isPaused: true,
    );
    final plan = YearPlan(
      year: '2027',
      categories: [
        GoalCategory(
          id: 'cat_fin',
          name: 'المالي والإستثماري',
          iconKey: 'wallet',
          colorValue: 0xFF10B981,
          goals: [activeGoal, pausedGoal],
        ),
      ],
    );

    // Paused 0% goal must NOT pull 80% down to 40%
    expect(plan.annualPercentage(capAt100: true), closeTo(80.0, 0.01));
    expect(plan.pausedGoalsCount, 1);
    expect(plan.activeGoalsCount, 1);

    final pdfBytes = await tester.runAsync(
      () => PdfReportService.buildAnnualPdfBytes(plan, capAt100: true),
    );
    expect(pdfBytes, isNotNull);
    expect(pdfBytes!.length, greaterThan(500));
    final header = String.fromCharCodes(pdfBytes.sublist(0, 8));
    expect(header, '%PDF-1.4');
    final tail =
        String.fromCharCodes(pdfBytes.sublist(pdfBytes.length - 12));
    expect(tail, contains('%%EOF'));
  });

  test(
      'AppSec: Salted PBKDF2-HMAC-SHA256 hashes PIN, strips secrets from external backups, and neutralizes Excel formula injection',
      () {
    final db = AppDatabasePayload.freshForNewUser();
    db.setPin('4829');
    db.biometricLockEnabled = true;

    expect(db.hasPinConfigured, isTrue);
    expect(db.pinHash, isNot('4829'));
    expect(db.pinHash.length, 64); // 256-bit hex
    expect(db.verifyPin('4829'), isTrue);
    expect(db.verifyPin('1111'), isFalse);
    expect(db.verifyPin(''), isFalse);

    // External backup export MUST NOT contain pinCode, pinHash, or pinSalt
    final exportedBackup = db.toPrettyJsonString();
    expect(exportedBackup.contains('4829'), isFalse);
    expect(exportedBackup.contains('pinCode'), isFalse);
    expect(exportedBackup.contains('pinHash'), isFalse);
    expect(exportedBackup.contains('pinSalt'), isFalse);

    // Legacy plaintext pinCode automatically migrates to PBKDF2 hash
    final migrated = AppDatabasePayload.fromJson({
      'activeYear': '2027',
      'biometricLockEnabled': true,
      'pinCode': '7391',
      'years': [],
    });
    expect(migrated.hasPinConfigured, isTrue);
    expect(migrated.verifyPin('7391'), isTrue);

    // Excel formula injection neutralization
    expect(
      StorageBackupService.sanitizeSpreadsheetCell("=CMD|' /C calc'!A0"),
      startsWith(' '),
    );
    expect(
      StorageBackupService.sanitizeSpreadsheetCell('+SUM(A1:A2)'),
      startsWith(' '),
    );
    expect(
      StorageBackupService.sanitizeSpreadsheetCell('قراءة 12 كتاب'),
      'قراءة 12 كتاب',
    );
  });

  testWidgets(
      'AppSec: AppLockScreen triggers temporary brute-force lockout after 5 failed PIN attempts',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageBackupService();
    final db = AppDatabasePayload.freshForNewUser()
      ..setPin('5924')
      ..biometricLockEnabled = true;

    bool unlocked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AppLockScreen(
          db: db,
          storageService: storage,
          onUnlockSuccess: () => unlocked = true,
          onRetryBiometric: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Enter 5 wrong PINs
    for (int i = 0; i < 5; i++) {
      await tester.enterText(find.byType(TextField), '0000');
      await tester.tap(find.text('دخول بالرمز'));
      await tester.pump();
    }

    expect(unlocked, isFalse);
    expect(find.textContaining('انتظر'), findsOneWidget);

    final lockState = await storage.loadPinLockoutState();
    expect(lockState.failedAttempts, 5);
    expect(
      lockState.lockoutUntilMs,
      greaterThan(DateTime.now().millisecondsSinceEpoch),
    );
  });

  testWidgets(
      'Stitch UI v1.6.0: Zero-scroll 2-column Bento grid, 3-stage weight strip, and Stitch theme presets render cleanly',
      (WidgetTester tester) async {
    final cats = CategoryIconCatalog.presets.take(7).map((p) {
      return GoalCategory(
        id: 'cat_${p.iconKey}',
        name: p.label,
        iconKey: p.iconKey,
        colorValue: p.colorValue,
        goals: p.iconKey == 'heart'
            ? [
                GoalItem(
                  id: 'g_w',
                  title: 'الوصول للوزن المثالي',
                  startValue: 86.0,
                  current: 81.4,
                  target: 75.0,
                  isDecimal: true,
                  unit: 'كجم',
                  mode: GoalCalcMode.reverse,
                ),
              ]
            : [],
      );
    }).toList();

    final db = AppDatabasePayload(
      activeYear: '2026',
      onboardingCompleted: true,
      themePreset: 'royal',
      darkMode: false,
      years: [YearPlan(year: '2026', categories: cats)],
    );

    SharedPreferences.setMockInitialValues({});
    await StorageBackupService().saveDatabase(db);
    expect(db.preventScreenshots, isFalse);

    // Simulate a compact 360x640 logical-pixel mobile screen
    tester.view.physicalSize = const Size(360, 680);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const AhdafiAnnualGoalsApp());
    await tester.pumpAndSettle();

    // All 7 categories (including long 'المالي والإستثماري') visible completely on one screen
    expect(find.text('مجالات الحياة (7)'), findsOneWidget);
    expect(find.text('الصحي'), findsOneWidget);
    expect(find.text('المالي والإستثماري'), findsOneWidget);
    expect(find.text('التطويري الشخصي'), findsOneWidget);
    expect(find.text('الجانب الشرعي'), findsOneWidget);
    expect(find.text('الإحصائيات'), findsOneWidget);

    // Tap Health category Bento card to inspect 3-stage decimal weight strip
    await tester.tap(find.text('الصحي'));
    await tester.pumpAndSettle();

    expect(find.text('هدف وزن عشري (0.1 كجم)'), findsOneWidget);
    expect(find.text('البداية'), findsOneWidget);
    expect(find.text('الحالي'), findsOneWidget);
    expect(find.text('المطلوب'), findsOneWidget);
    expect(find.text('81.4 كجم'), findsOneWidget);

    await tester.tap(find.text('-0.1 كجم'));
    await tester.pumpAndSettle();
    expect(find.text('81.3 كجم'), findsOneWidget);
  });

  testWidgets(
      'Bilingual v1.6.2: User can switch live between Arabic (RTL) and English (LTR) in Onboarding, Home Top Bar, and Settings with full persistence',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1. Verify Onboarding language switcher (Arabic <-> English)
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const AhdafiAnnualGoalsApp());
    await tester.pumpAndSettle();

    expect(find.text('أهلاً بك في أهدافي السنوية'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(AppLang.isEn, isTrue);
    expect(find.text('Step 1 of 4'), findsOneWidget);
    expect(find.text('Welcome to Annual Goals'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Welcome to Annual Goals'))),
      TextDirection.ltr,
    );

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Health & Fitness'), findsOneWidget);
    expect(find.text('Finance & Investing'), findsOneWidget);

    // 2. Verify Main Home 1-tap toggle (EN <-> عربي), category detail, persistence, & English PDF
    final cats = CategoryIconCatalog.presets.take(4).map((p) {
      return GoalCategory(
        id: 'cat_${p.iconKey}',
        name: p.label,
        iconKey: p.iconKey,
        colorValue: p.colorValue,
        goals: p.iconKey == 'heart'
            ? [
                GoalItem(
                  id: 'g_w_en',
                  title: 'Target Weight',
                  startValue: 86.0,
                  current: 81.4,
                  target: 75.0,
                  isDecimal: true,
                  unit: 'كجم',
                  mode: GoalCalcMode.reverse,
                ),
              ]
            : [],
      );
    }).toList();

    AppLang.setCode('ar');
    final db = AppDatabasePayload(
      activeYear: '2026',
      languageCode: 'ar',
      onboardingCompleted: true,
      years: [YearPlan(year: '2026', categories: cats)],
    );
    await StorageBackupService().saveDatabase(db);

    await tester.pumpWidget(
      const AhdafiAnnualGoalsApp(key: ValueKey('main_bilingual_test')),
    );
    await tester.pumpAndSettle();

    expect(find.text('مجالات الحياة (4)'), findsOneWidget);
    expect(find.text('0/1 مكتمل'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);

    // Tap EN button in top bar
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();

    expect(find.text('Life Categories (4)'), findsOneWidget);
    expect(find.text('0/1 done'), findsOneWidget);
    expect(find.text('Health & Fitness'), findsOneWidget);
    expect(find.text('Finance & Investing'), findsOneWidget);
    expect(find.text('Analytics'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Life Categories (4)'))),
      TextDirection.ltr,
    );

    // Verify persisted languageCode in SharedPreferences
    final reloaded = await StorageBackupService().loadDatabase();
    expect(reloaded.languageCode, 'en');

    // Verify English PDF renders valid PDF-1.4 bytes
    final enPdf = await tester.runAsync(
      () => PdfReportService.buildAnnualPdfBytes(
        reloaded.currentYearPlan,
        capAt100: true,
      ),
    );
    expect(enPdf, isNotNull);
    expect(String.fromCharCodes(enPdf!.sublist(0, 8)), '%PDF-1.4');

    // Open Health & Fitness category and verify localized weight goal labels & kg unit
    await tester.tap(find.text('Health & Fitness'));
    await tester.pumpAndSettle();
    expect(find.text('Decimal Weight Goal (0.1 kg)'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Current'), findsOneWidget);
    expect(find.text('Target'), findsOneWidget);
    expect(find.text('81.4 kg'), findsOneWidget);

    // Switch back to Arabic via top bar 'عربي' pill
    await tester.tap(find.text('عربي'));
    await tester.pumpAndSettle();
    expect(find.text('هدف وزن عشري (0.1 كجم)'), findsOneWidget);
    expect(find.text('81.4 كجم'), findsOneWidget);
  });

  testWidgets(
      'v1.7.0 Features: Time-Balance indicator, Weekly Streak, 30-day Smart Backup Reminder, 1-Tap Templates, and Private Year Wrapped PNG',
      (WidgetTester tester) async {
    final refNow = DateTime(2026, 7, 2); // ~50% of 2026 elapsed
    final bookGoal = GoalItem(
      id: 'g_books',
      title: 'قراءة 10 كتب',
      current: 7,
      target: 10,
      unit: 'كتاب',
      updatedAtIso: DateTime(2026, 7, 1).toIso8601String(),
      history: [
        GoalHistoryEntry(
          id: 'h1',
          value: 5,
          delta: 1,
          timestampIso: DateTime(2026, 6, 17).toIso8601String(), // 2 weeks ago
        ),
        GoalHistoryEntry(
          id: 'h2',
          value: 6,
          delta: 1,
          timestampIso: DateTime(2026, 6, 24).toIso8601String(), // 1 week ago
        ),
        GoalHistoryEntry(
          id: 'h3',
          value: 7,
          delta: 1,
          timestampIso: DateTime(2026, 7, 1).toIso8601String(), // current week
        ),
      ],
    );

    final plan = YearPlan(
      year: '2026',
      categories: [
        GoalCategory(
          id: 'cat_book',
          name: 'التطويري الشخصي',
          iconKey: 'book',
          colorValue: 0xFF8B5CF6,
          goals: [bookGoal],
        ),
      ],
    );

    // 1. Time-Balance: 70% achieved vs ~50% year elapsed -> ahead!
    final tb = plan.computeTimeBalance(capAt100: true, referenceDate: refNow);
    expect(tb.status, TimeBalanceStatus.ahead);
    expect(tb.deltaPct, greaterThan(15.0));

    // 2. Weekly Check-in Streak & 30-day Smart Backup Reminder
    final db = AppDatabasePayload(
      activeYear: '2026',
      onboardingCompleted: true,
      lastBackupAtIso: DateTime(2026, 5, 20).toIso8601String(), // 43 days ago
      years: [plan],
    );
    expect(db.computeWeeklyStreak(now: refNow), 3);
    expect(db.shouldShowMonthlyBackupReminder(now: refNow), isTrue);

    db.snoozeBackupReminder7Days(now: refNow);
    expect(db.shouldShowMonthlyBackupReminder(now: refNow), isFalse);
    expect(
      db.shouldShowMonthlyBackupReminder(
        now: refNow.add(const Duration(days: 8)),
      ),
      isTrue,
    );

    db.markBackupSaved(now: refNow.add(const Duration(days: 8)));
    expect(
      db.shouldShowMonthlyBackupReminder(
        now: refNow.add(const Duration(days: 8)),
      ),
      isFalse,
    );

    // 3. Ready-made Goal Templates catalog
    final bookTemplates =
        GoalTemplatesCatalog.templatesForCategory(plan.categories.first);
    expect(bookTemplates, isNotEmpty);
    expect(bookTemplates.first.target, 12);

    // 4. Private & Detailed Year Wrapped PNG generation (Arabic & English)
    final pngAr = await tester.runAsync(
      () => YearWrappedService.buildWrappedPngBytes(
        db: db,
        hidePrivateGoalDetails: true,
        referenceDate: refNow,
      ),
    );
    expect(pngAr, isNotNull);
    expect(pngAr!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]); // PNG magic bytes

    AppLang.setCode('en');
    final pngEn = await tester.runAsync(
      () => YearWrappedService.buildWrappedPngBytes(
        db: db,
        hidePrivateGoalDetails: false,
        style: WrappedCardStyle.royalMidnight,
        referenceDate: refNow,
      ),
    );
    expect(pngEn, isNotNull);
    expect(pngEn!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
  });

  test(
      'v1.8.0 SmartMottoGenerator: Suggests tailored motto from goals, supports custom override & disable, and persists in JSON',
      () {
    AppLang.setCode('ar');
    final emptyPlan = YearPlan(year: '2026', categories: []);
    expect(SmartMottoGenerator.resolveActiveMotto(emptyPlan), isEmpty);

    final plan = YearPlan(
      year: '2026',
      categories: [
        GoalCategory(
          id: 'c_health',
          name: 'الصحي',
          iconKey: 'heart',
          colorValue: 0xFF10B981,
          goals: [
            GoalItem(
              id: 'gw',
              title: 'الوصول للوزن المثالي',
              startValue: 86.0,
              current: 82.0,
              target: 75.0,
              isDecimal: true,
              unit: 'كجم',
              mode: GoalCalcMode.reverse,
            ),
          ],
        ),
        GoalCategory(
          id: 'c_fin',
          name: 'المالي والإستثماري',
          iconKey: 'wallet',
          colorValue: 0xFFF59E0B,
          goals: [
            GoalItem(
              id: 'gf1',
              title: 'تنمية محفظة الاستثمار',
              current: 3000,
              target: 5000,
              unit: 'د.ك',
            ),
          ],
        ),
      ],
    );

    final autoAr = SmartMottoGenerator.resolveActiveMotto(plan);
    expect(autoAr, contains('الصحية'));
    expect(autoAr, contains('المالي'));
    expect(SmartMottoGenerator.isUsingAutoMotto(plan), isTrue);
    expect(SmartMottoGenerator.generateSuggestions(plan).length, 4);

    AppLang.setCode('en');
    final autoEn = SmartMottoGenerator.resolveActiveMotto(plan);
    expect(autoEn, contains('Financial'));

    // Custom motto override
    AppLang.setCode('ar');
    plan.customMotto = 'عام الإنجاز الهادئ';
    expect(SmartMottoGenerator.resolveActiveMotto(plan), 'عام الإنجاز الهادئ');
    expect(SmartMottoGenerator.isUsingAutoMotto(plan), isFalse);

    // Disable / hide motto completely
    plan.mottoDisabled = true;
    expect(SmartMottoGenerator.resolveActiveMotto(plan), isEmpty);

    // Persistence round-trip
    final restored = YearPlan.fromJson(plan.toJson());
    expect(restored.mottoDisabled, isTrue);
  });

  testWidgets(
      'v1.8.0 UI/UX Suite: Long-press Quick Peek, Vector Privacy Toggle, Smart Goal-Based Motto (edit & hide), Smart Filter, and Swipe Actions',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final finCat = GoalCategory(
      id: 'cat_finance',
      name: 'المالي والإستثماري',
      iconKey: 'wallet',
      colorValue: 0xFF10B981,
      goals: [
        GoalItem(
          id: 'g_sav',
          title: 'ادخار الطوارئ',
          current: 12,
          target: 12,
          unit: 'شهر',
        ),
        GoalItem(
          id: 'g_inv',
          title: 'تنمية المحفظة',
          current: 3400,
          target: 5000,
          unit: 'د.ك',
          note: 'تحويل شهري 400 د.ك',
        ),
        GoalItem(
          id: 'g_books_fin',
          title: 'قراءة كتب استثمارية',
          current: 2,
          target: 4,
          unit: 'كتاب',
        ),
      ],
    );

    final db = AppDatabasePayload(
      activeYear: '2026',
      onboardingCompleted: true,
      years: [
        YearPlan(year: '2026', categories: [finCat]),
      ],
    );

    SharedPreferences.setMockInitialValues({});
    await StorageBackupService().saveDatabase(db);

    await tester.pumpWidget(const AhdafiAnnualGoalsApp());
    await tester.pumpAndSettle();

    // 1. Smart Goal-Based Annual Motto is auto-suggested and displayed on Home
    final mottoFinder = find.byKey(const ValueKey('home_annual_motto_banner'));
    expect(mottoFinder, findsOneWidget);
    expect(find.textContaining('المالي'), findsWidgets);

    // Tap motto banner -> customize motto -> save
    await tester.tap(mottoFinder);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('motto_input_field')),
      'شعاري الخاص 2026',
    );
    await tester.tap(find.byKey(const ValueKey('motto_save_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('شعاري الخاص 2026'), findsOneWidget);

    // Tap motto banner -> cancel/hide motto -> disappears cleanly from Home
    await tester.tap(mottoFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('motto_hide_btn')));
    await tester.pumpAndSettle();
    expect(mottoFinder, findsNothing);

    // 2. Long-press Bento Category Card -> Quick Peek sheet opens over Home
    await tester.longPress(find.text('المالي والإستثماري'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('quick_peek_sheet_cat_finance')),
      findsOneWidget,
    );
    expect(find.text('تحديث سريع: المالي والإستثماري'), findsOneWidget);
    expect(find.text('2 / 4 كتاب'), findsOneWidget);

    // Tap +1 on the last goal inside Quick Peek
    await tester.tap(find.text('+1').last);
    await tester.pumpAndSettle();
    expect(find.text('3 / 4 كتاب'), findsOneWidget);

    // Close Quick Peek sheet
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // 3. Tap Category Card -> verify Smart 3-Pill Filter Bar & Vector Privacy Toggle
    await tester.tap(find.text('المالي والإستثماري'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('category_goal_filter_bar')),
      findsOneWidget,
    );
    expect(find.text('الكل (3)'), findsOneWidget);
    expect(find.text('المتبقي (2)'), findsOneWidget);
    expect(find.text('المكتمل ✅ (1)'), findsOneWidget);
    expect(find.text('3400 / 5000 د.ك'), findsOneWidget);

    // Toggle refined vector Privacy Icon in Top Bar -> numbers & private note get masked
    await tester.tap(find.byKey(const ValueKey('topbar_privacy_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('3400 / 5000 د.ك'), findsNothing);
    expect(find.text('•••• / •••• د.ك'), findsOneWidget);
    expect(find.textContaining('••••••••'), findsOneWidget);

    // Filter by Completed ✅ (1) -> only 'ادخار الطوارئ' remains visible
    await tester.tap(find.text('المكتمل ✅ (1)'));
    await tester.pumpAndSettle();
    expect(find.text('ادخار الطوارئ'), findsOneWidget);
    expect(find.text('تنمية المحفظة'), findsNothing);

    // Switch back to All (3) and test Swipe-to-Delete + Undo
    await tester.tap(find.text('الكل (3)'));
    await tester.pumpAndSettle();
    expect(find.text('تنمية المحفظة'), findsOneWidget);

    // Swipe end-to-start (Left-to-Right in RTL) to delete 'تنمية المحفظة'
    await tester.drag(
      find.byKey(const ValueKey('goal_swipe_g_inv')),
      const Offset(420, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('تنمية المحفظة'), findsNothing);

    // Tap 'تراجع' (Undo) in SnackBar -> restores 'تنمية المحفظة'
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(find.text('تنمية المحفظة'), findsOneWidget);
  });
}

