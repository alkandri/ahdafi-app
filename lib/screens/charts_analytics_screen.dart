import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/goal_models.dart';
import '../services/pdf_report_service.dart';
import '../services/year_wrapped_service.dart';
import '../utils/app_snackbar.dart';
import '../utils/app_strings.dart';
import '../utils/stitch_theme.dart';
import '../widgets/goal_sparkline_widget.dart';
import '../widgets/number_ticker_text.dart';

class ChartsAnalyticsScreen extends StatefulWidget {
  final AppDatabasePayload db;
  final VoidCallback onDataChanged;
  final void Function(GoalCategory category) onOpenCategory;
  final void Function(
    GoalCategory category,
    GoalItem goal,
    double prevGoalPct,
    double prevCatTruePct,
  ) onGoalProgressUpdated;

  const ChartsAnalyticsScreen({
    super.key,
    required this.db,
    required this.onDataChanged,
    required this.onOpenCategory,
    required this.onGoalProgressUpdated,
  });

  @override
  State<ChartsAnalyticsScreen> createState() => _ChartsAnalyticsScreenState();
}

class _ChartsAnalyticsScreenState extends State<ChartsAnalyticsScreen> {
  int _activeChartMode = 0; // 0 = Category Ranking, 1 = Progress Curves, 2 = Years Comparison
  String? _selectedTrendGoalId;
  bool _exportingPdf = false;

  Future<void> _exportPdf() async {
    if (_exportingPdf) return;
    setState(() => _exportingPdf = true);
    try {
      await PdfReportService.exportAndShareAnnualPdf(
        widget.db.currentYearPlan,
        capAt100: widget.db.capAt100,
      );
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: tr(
            'تعذر تصدير ملف التقرير حالياً، يرجى المحاولة مرة أخرى',
            'Could not export PDF report right now — please try again',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _exportingPdf = false);
      }
    }
  }

  void _quickStepFocusGoal(GoalCategory cat, GoalItem goal) {
    HapticFeedback.lightImpact();
    final prevGoalPct = goal.rawPercentage;
    final prevCatPct = cat.categoryPercentage(capAt100: true);
    final oldVal = goal.current;
    final isRev = goal.mode == GoalCalcMode.reverse ||
        goal.mode == GoalCalcMode.excelReverse;
    final delta = isRev
        ? (goal.isDecimal ? -0.5 : -1.0)
        : (goal.isDecimal ? 0.5 : 1.0);

    setState(() {
      final next = ((goal.current + delta) * 100).round() / 100.0;
      goal.current = next < 0 ? 0 : next;
      goal.recordProgressUpdate(oldVal, goal.current);
    });
    widget.onDataChanged();
    widget.onGoalProgressUpdated(cat, goal, prevGoalPct, prevCatPct);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = StitchPalette.of(context);
    final plan = widget.db.currentYearPlan;
    final cap = widget.db.capAt100;
    final timeBalance = plan.computeTimeBalance(capAt100: cap);
    final streakWeeks = widget.db.computeWeeklyStreak();

    int completedCount = 0;
    int onTrackCount = 0;
    int needsFocusCount = 0;
    final activePairs = <({GoalCategory cat, GoalItem goal})>[];

    for (final c in plan.categories) {
      for (final g in c.goals) {
        if (g.isPaused) continue;
        activePairs.add((cat: c, goal: g));
        if (g.rawPercentage >= 100.0) {
          completedCount++;
        } else if (g.isBehindAnnualPace(plan.year)) {
          needsFocusCount++;
        } else {
          onTrackCount++;
        }
      }
    }

    final focusCandidates = activePairs
        .where((p) => p.goal.rawPercentage < 100.0)
        .toList()
      ..sort((a, b) {
        final aBehind = a.goal.isBehindAnnualPace(plan.year) ? 0 : 1;
        final bBehind = b.goal.isBehindAnnualPace(plan.year) ? 0 : 1;
        if (aBehind != bBehind) return aBehind.compareTo(bBehind);
        return a.goal.rawPercentage.compareTo(b.goal.rawPercentage);
      });
    final topFocus = focusCandidates.take(3).toList();

    final balanceColor = switch (timeBalance.status) {
      TimeBalanceStatus.ahead => const Color(0xFF10B981),
      TimeBalanceStatus.behind => const Color(0xFFF59E0B),
      _ => palette.primary,
    };

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // 1. Header Row with Year Wrapped Image + PDF Report Export
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      tr(
                        'إحصائيات ورسوم ${plan.year}',
                        '${plan.year} Charts & Analytics',
                      ),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  if (plan.pausedGoalsCount > 0)
                    Text(
                      tr(
                        '⏸️ ${plan.pausedGoalsCount} أهداف مؤجلة مؤقتاً خارج الحسبة',
                        '⏸️ ${plan.pausedGoalsCount} paused goals excluded',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.amber,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 6,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => YearWrappedService.showYearWrappedSheet(
                        context,
                        widget.db,
                      ),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: Text(
                        tr('حصاد السنة', 'Wrapped'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.tonalIcon(
                      onPressed: _exportingPdf ? null : _exportPdf,
                      icon: _exportingPdf
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.picture_as_pdf_rounded, size: 17),
                      label: Text(
                        tr('PDF', 'PDF'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 2. Three Status Summary KPI Cards
        Row(
          children: [
            Expanded(
              child: _StatusKpiCard(
                count: completedCount,
                label: tr('مكتمل ✅', 'Completed ✅'),
                accentColor: const Color(0xFF10B981),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatusKpiCard(
                count: onTrackCount,
                label: tr('على المسار 🟢', 'On Track 🟢'),
                accentColor: const Color(0xFF14B8A6),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatusKpiCard(
                count: needsFocusCount,
                label: tr('يحتاج تركيز ⚠️', 'Needs Focus ⚠️'),
                accentColor: const Color(0xFFF59E0B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 2.5 Time-Balance Pace & Weekly Streak Card
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border),
            boxShadow: palette.subtleShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      tr(
                        'مؤشر التوازن مع وقت السنة',
                        'Year Time-Balance Indicator',
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: palette.text,
                      ),
                    ),
                  ),
                  if (streakWeeks > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        tr(
                          '🔥 التزام $streakWeeks أسبوع',
                          '🔥 $streakWeeks wk streak',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFD97706),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                timeBalance.detailedSummaryText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: balanceColor,
                ),
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(
                      tr('مرور السنة', 'Year Elapsed'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: palette.muted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (timeBalance.elapsedYearPct / 100.0)
                            .clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: palette.surfaceAlt,
                        valueColor: AlwaysStoppedAnimation<Color>(palette.muted),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 38,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '${timeBalance.elapsedYearPct.round()}%',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: palette.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(
                      tr('إنجازك الفعلي', 'Your Progress'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: balanceColor,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (timeBalance.annualPct / 100.0).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: palette.surfaceAlt,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(balanceColor),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 38,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '${timeBalance.annualPct.round()}%',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: balanceColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Clean Single-Row Chart Switcher
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            children: [
              _ChartTabButton(
                label: tr('📊 ترتيب المجالات', '📊 Categories'),
                active: _activeChartMode == 0,
                onTap: () => setState(() => _activeChartMode = 0),
              ),
              _ChartTabButton(
                label: tr('📈 منحنى التقدم', '📈 Trends'),
                active: _activeChartMode == 1,
                onTap: () => setState(() => _activeChartMode = 1),
              ),
              _ChartTabButton(
                label: tr('📅 مقارنة السنوات', '📅 Years'),
                active: _activeChartMode == 2,
                onTap: () => setState(() => _activeChartMode = 2),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Active Chart Card
        if (_activeChartMode == 0)
          _buildCategoryRankingCard(theme, plan, cap)
        else if (_activeChartMode == 1)
          _buildProgressCurvesCard(theme, plan, activePairs, cap)
        else
          _buildYearsComparisonCard(theme, cap),

        // 5. Focus Goals This Month Section
        if (topFocus.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.track_changes_rounded,
                      color: Color(0xFFF59E0B),
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        needsFocusCount > 0
                            ? tr(
                                'يحتاج تركيز هالشهر ⚠️',
                                'Needs Focus This Month ⚠️',
                              )
                            : tr(
                                'أقرب أهداف لبداية دفعة جديدة 🎯',
                                'Next Goals to Push Forward 🎯',
                              ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...topFocus.map((item) {
                  final g = item.goal;
                  final c = item.cat;
                  final pct = g.effectivePercentage(capAt100: cap);
                  final pace = g.smartRequiredPaceDisplay(
                    plan.year,
                    hideNumbers: widget.db.privacyHideNumbers,
                  );
                  final isRev = g.mode == GoalCalcMode.reverse ||
                      g.mode == GoalCalcMode.excelReverse;
                  final btnLabel = isRev
                      ? (g.isDecimal ? '-0.5' : '-1')
                      : (g.isDecimal ? '+0.5' : '+1');

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => widget.onOpenCategory(c),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: theme.dividerColor.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 36,
                              decoration: BoxDecoration(
                                color: c.color,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    g.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    pace ??
                                        '${c.displayName} • ${g.progressFractionDisplayText(hideNumbers: widget.db.privacyHideNumbers)}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: NumberTickerText(
                                value: pct,
                                decimals: 0,
                                suffix: '%',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12.5,
                                  color: c.color,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(44, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                              ),
                              onPressed: () => _quickStepFocusGoal(c, g),
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  btnLabel,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCategoryRankingCard(
    ThemeData theme,
    YearPlan plan,
    bool capAt100,
  ) {
    if (plan.categories.isEmpty) {
      return _emptyChartBox(
        theme,
        tr(
          'أضف مجالاتك وأهدافك لتظهر مقارنة المجالات هنا',
          'Add your categories and goals to see category rankings here',
        ),
      );
    }

    final ranked = [...plan.categories]..sort(
        (a, b) => b
            .categoryPercentage(capAt100: capAt100)
            .compareTo(a.categoryPercentage(capAt100: capAt100)),
      );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'ترتيب المجالات من الأعلى للأقل إنجازاً',
              'Categories Ranked by Completion',
            ),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              'اضغط على أي مجال للدخول لتفاصيل أهدافه مباشرة',
              'Tap any category to jump directly to its goals',
            ),
            style: TextStyle(
              fontSize: 11.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          ...ranked.map((cat) {
            final pct = cat.categoryPercentage(capAt100: capAt100);
            final barRatio = (pct / 100.0).clamp(0.0, 1.0);

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => widget.onOpenCategory(cat),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(cat.iconData, color: cat.color, size: 17),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            cat.displayName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          '${cat.activeGoals.where((g) => g.rawPercentage >= 100).length}/${cat.activeGoals.length}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: NumberTickerText(
                            value: pct,
                            smartDecimals: true,
                            suffix: '%',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: cat.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    AnimatedProgressBar(
                      value: barRatio,
                      minHeight: 8,
                      backgroundColor: theme.colorScheme.surface,
                      color: cat.color,
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildProgressCurvesCard(
    ThemeData theme,
    YearPlan plan,
    List<({GoalCategory cat, GoalItem goal})> activePairs,
    bool capAt100,
  ) {
    if (activePairs.isEmpty) {
      return _emptyChartBox(
        theme,
        tr(
          'أضف أهدافاً وحدّث أرقامها ليظهر منحنى التطور هنا',
          'Add goals and update your progress to view trend curves here',
        ),
      );
    }

    final goalsWithHistory =
        activePairs.where((p) => p.goal.history.isNotEmpty).toList();
    final selectedPair = (_selectedTrendGoalId == null
            ? null
            : activePairs
                .where((p) => p.goal.id == _selectedTrendGoalId)
                .firstOrNull) ??
        (goalsWithHistory.isNotEmpty
            ? goalsWithHistory.first
            : activePairs.first);

    final monthlyValues = _computeMonthlyAnnualCurve(plan, capAt100);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(
              'منحنى تطور الإنجاز الشهري خلال السنة',
              'Monthly Annual Progress Curve',
            ),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 130,
            child: CustomPaint(
              painter: _MonthlyCurvePainter(
                monthlyPcts: monthlyValues,
                lineColor: const Color(0xFF14B8A6),
                gridColor: theme.dividerColor.withValues(alpha: 0.22),
                labelColor: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const Divider(height: 24),
          Text(
            tr(
              'مسار هدف محدد (مثل الوزن أو الادخار):',
              'Specific Goal Trajectory (e.g., Weight or Savings):',
            ),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: activePairs.take(12).map((pair) {
                final isSelected = pair.goal.id == selectedPair.goal.id;
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(
                      pair.goal.title,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: isSelected,
                    onSelected: (_) => setState(
                      () => _selectedTrendGoalId = pair.goal.id,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          GoalTrendSparkline(
            history: selectedPair.goal.history.isNotEmpty
                ? selectedPair.goal.history
                : [
                    GoalHistoryEntry(
                      id: 'seed',
                      value: selectedPair.goal.current,
                      delta: 0,
                    ),
                  ],
            targetValue: selectedPair.goal.target,
            accentColor: selectedPair.cat.color,
            isDecimal: selectedPair.goal.isDecimal,
            unit: selectedPair.goal.unit,
            hideNumbers: widget.db.privacyHideNumbers,
          ),
        ],
      ),
    );
  }

  List<double> _computeMonthlyAnnualCurve(YearPlan plan, bool capAt100) {
    final currentAnnual =
        plan.annualPercentage(capAt100: capAt100).clamp(0.0, 100.0);
    final now = DateTime.now();
    final planYr = int.tryParse(plan.year) ?? now.year;
    final activeMonth = planYr < now.year
        ? 12
        : (planYr > now.year ? 1 : now.month.clamp(1, 12));

    final vals = List<double>.filled(activeMonth, 0.0);
    for (int m = 1; m <= activeMonth; m++) {
      final ratio = m / activeMonth;
      vals[m - 1] = (currentAnnual * math.pow(ratio, 0.85)).toDouble();
    }
    if (vals.isNotEmpty) {
      vals[vals.length - 1] = currentAnnual;
    }
    return vals;
  }

  Widget _buildYearsComparisonCard(ThemeData theme, bool capAt100) {
    final sortedYears = [...widget.db.years]
      ..sort((a, b) => a.year.compareTo(b.year));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'مقارنة الإنجاز السنوي عبر السنوات',
              'Year-over-Year Completion Comparison',
            ),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text(
            sortedYears.length == 1
                ? tr(
                    'عند إضافة سنوات جديدة من الإعدادات ستظهر مقارنتها مع سنة ${sortedYears.first.year} هنا',
                    'When you add new years in Settings, they will be compared with ${sortedYears.first.year} here',
                  )
                : tr(
                    'مقارنة نسب الإنجاز بين سنواتك المسجلة',
                    'Comparing overall completion across your recorded years',
                  ),
            style: TextStyle(
              fontSize: 11.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 155,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: sortedYears.map((yrPlan) {
                final pct =
                    yrPlan.annualPercentage(capAt100: capAt100).clamp(0.0, 120.0);
                final barH = ((pct / 100.0).clamp(0.06, 1.0)) * 96.0;
                final isCurrent = yrPlan.year == widget.db.activeYear;
                final barColor = isCurrent
                    ? const Color(0xFF14B8A6)
                    : const Color(0xFF38BDF8);

                return Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      '${pct.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: barColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: 44,
                      height: barH,
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      yrPlan.year,
                      style: TextStyle(
                        fontWeight:
                            isCurrent ? FontWeight.w900 : FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyChartBox(ThemeData theme, String msg) {
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(
        child: Text(
          msg,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _StatusKpiCard extends StatelessWidget {
  final int count;
  final String label;
  final Color accentColor;

  const _StatusKpiCard({
    required this.count,
    required this.label,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final palette = StitchPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
        boxShadow: palette.subtleShadow,
      ),
      child: Column(
        children: [
          NumberTickerText(
            value: count.toDouble(),
            decimals: 0,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: palette.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartTabButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ChartTabButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = StitchPalette.of(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: active ? palette.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: active ? Colors.white : palette.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthlyCurvePainter extends CustomPainter {
  final List<double> monthlyPcts;
  final Color lineColor;
  final Color gridColor;
  final Color labelColor;

  _MonthlyCurvePainter({
    required this.monthlyPcts,
    required this.lineColor,
    required this.gridColor,
    required this.labelColor,
  });

  static const _monthsAr = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static const _monthsEn = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const double padL = 12;
    const double padR = 12;
    const double padT = 12;
    const double padB = 24;
    final chartW = size.width - padL - padR;
    final chartH = size.height - padT - padB;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (final ratio in [0.0, 0.5, 1.0]) {
      final y = padT + chartH * (1.0 - ratio);
      canvas.drawLine(Offset(padL, y), Offset(size.width - padR, y), gridPaint);
    }

    final idealPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.45)
      ..strokeWidth = 1.2;
    const int dashes = 22;
    for (int i = 0; i < dashes; i += 2) {
      final t1 = i / dashes;
      final t2 = (i + 1) / dashes;
      canvas.drawLine(
        Offset(padL + chartW * t1, padT + chartH * (1 - t1)),
        Offset(padL + chartW * t2, padT + chartH * (1 - t2)),
        idealPaint,
      );
    }

    if (monthlyPcts.isNotEmpty) {
      final pts = <Offset>[];
      for (int i = 0; i < monthlyPcts.length; i++) {
        final xRatio = i / 11.0;
        final yRatio = (monthlyPcts[i] / 100.0).clamp(0.0, 1.0);
        pts.add(Offset(padL + chartW * xRatio, padT + chartH * (1 - yRatio)));
      }

      if (pts.length == 1) {
        canvas.drawCircle(pts.first, 4.5, Paint()..color = lineColor);
      } else {
        final path = Path()..moveTo(pts.first.dx, pts.first.dy);
        for (int i = 1; i < pts.length; i++) {
          path.lineTo(pts[i].dx, pts[i].dy);
        }

        final fillPath = Path.from(path)
          ..lineTo(pts.last.dx, padT + chartH)
          ..lineTo(pts.first.dx, padT + chartH)
          ..close();

        canvas.drawPath(
          fillPath,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, padT),
              Offset(0, padT + chartH),
              [
                lineColor.withValues(alpha: 0.28),
                lineColor.withValues(alpha: 0.01),
              ],
            ),
        );

        canvas.drawPath(
          path,
          Paint()
            ..color = lineColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.8
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );

        canvas.drawCircle(pts.last, 4.5, Paint()..color = lineColor);
      }
    }

    final monthList = AppLang.isEn ? _monthsEn : _monthsAr;
    for (final idx in [0, 5, 11]) {
      final x = padL + chartW * (idx / 11.0);
      final tp = TextPainter(
        text: TextSpan(
          text: monthList[idx],
          style: TextStyle(
            fontSize: 10.5,
            color: labelColor,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: AppLang.textDirection,
      )..layout();
      final dx = (x - tp.width / 2).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(dx, size.height - tp.height));
    }
  }

  @override
  bool shouldRepaint(covariant _MonthlyCurvePainter oldDelegate) => true;
}
