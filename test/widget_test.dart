import 'package:ahdafi_app/main.dart';
import 'package:ahdafi_app/models/goal_models.dart';
import 'package:ahdafi_app/services/storage_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Decimal weight formatting and reverse percentage calculation', () {
    final weightGoal = GoalItem(
      id: 'w1',
      title: 'الوصول إلى 90 كجم',
      startValue: 120.0,
      current: 105.0,
      target: 90.0,
      isDecimal: true,
      unit: 'كجم',
      mode: GoalCalcMode.reverse,
    );

    expect(weightGoal.rawPercentage, closeTo(50.0, 0.01));
    expect(weightGoal.formatValue(113.6), '113.6');
    expect(weightGoal.formatValue(113.45), '113.45');
    expect(weightGoal.progressFractionText, '105.0 / 90.0 كجم');
  });

  test('Backup JSON export and restore round-trip preserves all data', () {
    final service = StorageBackupService();
    final db = AppDatabasePayload(
      activeYear: '2026',
      onboardingCompleted: true,
      years: [
        YearPlan(
          year: '2026',
          categories: [
            GoalCategory(
              id: 'c1',
              name: 'المالي والإستثماري',
              iconKey: 'wallet',
              colorValue: 0xFF10B981,
              goals: [
                GoalItem(
                  id: 'g1',
                  title: 'شراء 10 جرام ذهب',
                  current: 12.5,
                  target: 10.0,
                  isDecimal: true,
                  unit: 'جم',
                ),
              ],
            ),
          ],
        ),
      ],
    );

    final jsonStr = db.toPrettyJsonString();
    final restored = service.parseAndValidateBackupJson(jsonStr);

    expect(restored.activeYear, '2026');
    expect(restored.onboardingCompleted, isTrue);
    expect(restored.currentYearPlan.categories.first.goals.first.current, 12.5);
    expect(
      restored.currentYearPlan.annualPercentage(capAt100: false),
      closeTo(125.0, 0.01),
    );
    expect(
      restored.currentYearPlan.annualPercentage(capAt100: true),
      closeTo(100.0, 0.01),
    );
  });

  testWidgets('Fresh user sees step-by-step onboarding with zero personal data',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const AhdafiAnnualGoalsApp());
    await tester.pumpAndSettle();

    expect(find.text('خطوة 1 من 4'), findsOneWidget);
    expect(find.text('أهلاً بك في أهدافي السنوية'), findsOneWidget);
    expect(
      find.text('استعادة بياناتي من ملف نسخة احتياطية'),
      findsOneWidget,
    );
  });
}
