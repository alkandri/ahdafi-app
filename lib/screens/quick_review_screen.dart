import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/goal_models.dart';
import '../utils/app_strings.dart';
import '../widgets/number_ticker_text.dart';

class QuickReviewScreen extends StatefulWidget {
  final YearPlan yearPlan;
  final bool capAt100;
  final bool hideNumbers;
  final VoidCallback onDataChanged;
  final void Function(
    GoalCategory category,
    GoalItem goal,
    double prevGoalPct,
    double prevCatTruePct,
  ) onGoalProgressUpdated;

  const QuickReviewScreen({
    super.key,
    required this.yearPlan,
    required this.capAt100,
    this.hideNumbers = false,
    required this.onDataChanged,
    required this.onGoalProgressUpdated,
  });

  @override
  State<QuickReviewScreen> createState() => _QuickReviewScreenState();
}

class _QuickReviewScreenState extends State<QuickReviewScreen> {
  bool _onlyIncomplete = true;
  int _currentIndex = 0;
  final Set<String> _updatedGoalIdsInSession = {};

  List<({GoalCategory cat, GoalItem goal})> _buildDeck() {
    final all = <({GoalCategory cat, GoalItem goal})>[];
    for (final c in widget.yearPlan.categories) {
      for (final g in c.goals) {
        if (g.isPaused) continue;
        if (!_onlyIncomplete || g.rawPercentage < 100.0) {
          all.add((cat: c, goal: g));
        }
      }
    }
    if (all.isEmpty && _onlyIncomplete) {
      for (final c in widget.yearPlan.categories) {
        for (final g in c.goals) {
          if (!g.isPaused) {
            all.add((cat: c, goal: g));
          }
        }
      }
    }
    return all;
  }

  void _stepCurrentGoal(
    GoalCategory cat,
    GoalItem goal,
    double delta,
  ) {
    HapticFeedback.lightImpact();
    final prevGoalPct = goal.rawPercentage;
    final prevCatPct = cat.categoryPercentage(capAt100: true);
    final oldVal = goal.current;
    setState(() {
      final next = ((goal.current + delta) * 100).round() / 100.0;
      goal.current = next < 0 ? 0 : next;
      goal.recordProgressUpdate(oldVal, goal.current);
      _updatedGoalIdsInSession.add(goal.id);
    });
    widget.onDataChanged();
    widget.onGoalProgressUpdated(cat, goal, prevGoalPct, prevCatPct);
  }

  void _showDirectInputDialog(GoalCategory cat, GoalItem goal) {
    final ctrl = TextEditingController(text: goal.formatValue(goal.current));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(goal.title, style: const TextStyle(fontSize: 15)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: tr(
              'أدخل الرقم الجديد (المطلوب: ${goal.formatValue(goal.target)})',
              'Enter new value (Target: ${goal.formatValue(goal.target)})',
            ),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              final val = double.tryParse(ctrl.text.trim());
              if (val == null) return;
              final prevGoalPct = goal.rawPercentage;
              final prevCatPct = cat.categoryPercentage(capAt100: true);
              final oldVal = goal.current;
              setState(() {
                goal.current = val < 0 ? 0 : val;
                goal.recordProgressUpdate(oldVal, goal.current);
                _updatedGoalIdsInSession.add(goal.id);
              });
              widget.onDataChanged();
              widget.onGoalProgressUpdated(cat, goal, prevGoalPct, prevCatPct);
              Navigator.pop(ctx);
            },
            child: Text(tr('حفظ', 'Save')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final deck = _buildDeck();

    if (deck.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('الجرد السريع للأهداف', 'Quick Review'))),
        body: Center(
          child: Text(
            tr(
              'لا توجد أهداف مضافة بعد لإجراء الجرد السريع',
              'No active goals available for quick review yet',
            ),
          ),
        ),
      );
    }

    final safeIdx = _currentIndex.clamp(0, deck.length - 1);
    final item = deck[safeIdx];
    final cat = item.cat;
    final goal = item.goal;
    final pct = goal.effectivePercentage(capAt100: widget.capAt100);
    final barRatio = (pct / 100.0).clamp(0.0, 1.0);
    final paceHint = goal.smartRequiredPaceDisplay(
      widget.yearPlan.year,
      hideNumbers: widget.hideNumbers,
    );
    final isLast = safeIdx >= deck.length - 1;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('⚡ الجرد السريع بدقيقة', '⚡ 1-Minute Quick Review'),
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilterChip(
              label: Text(
                _onlyIncomplete
                    ? tr('غير المكتملة', 'In Progress')
                    : tr('كل الأهداف', 'All Goals'),
                style: const TextStyle(fontSize: 11.5),
              ),
              selected: _onlyIncomplete,
              onSelected: (v) => setState(() {
                _onlyIncomplete = v;
                _currentIndex = 0;
              }),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr(
                      'هدف ${safeIdx + 1} من ${deck.length}',
                      'Goal ${safeIdx + 1} of ${deck.length}',
                    ),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    tr(
                      'تم تحديث ${_updatedGoalIdsInSession.length} في هذه الجلسة',
                      'Updated ${_updatedGoalIdsInSession.length} in this session',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF14B8A6),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (safeIdx + 1) / deck.length,
                  minHeight: 6,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(Color(0xFF0D9488)),
                ),
              ),
              const SizedBox(height: 20),

              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.36),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: cat.color.withValues(alpha: 0.4),
                      width: 1.4,
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: cat.color.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(cat.iconData,
                                      color: cat.color, size: 16),
                                  const SizedBox(width: 6),
                                  Text(
                                    cat.displayName,
                                    style: TextStyle(
                                      color: cat.color,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: NumberTickerText(
                                value: pct,
                                decimals: goal.isDecimal ? 1 : 0,
                                suffix: '%',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 22,
                                  color: cat.color,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          goal.title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 10),
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _showDirectInputDialog(cat, goal),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 14, horizontal: 16),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  tr(
                                    'الإنجاز الحالي / المطلوب:',
                                    'Current / Target:',
                                  ),
                                  style: const TextStyle(fontSize: 13),
                                ),
                                Row(
                                  children: [
                                    Text(
                                      goal.progressFractionDisplayText(
                                        hideNumbers: widget.hideNumbers,
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 17,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(Icons.edit_outlined, size: 16),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        AnimatedProgressBar(
                          value: barRatio,
                          minHeight: 9,
                          backgroundColor: theme.colorScheme.surface,
                          color: cat.color,
                        ),

                        if (paceHint != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            paceHint,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),
                        Text(
                          tr(
                            'تحديث سريع بلمسة واحدة:',
                            'One-Tap Quick Update:',
                          ),
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 10),
                        if (goal.isDecimal)
                          Row(
                            children: [
                              for (final d in [-0.5, -0.1, 0.1, 0.5])
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 3),
                                    child: FilledButton.tonal(
                                      style: FilledButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 13),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _stepCurrentGoal(cat, goal, d),
                                      child: Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          d > 0
                                              ? '+${d.toStringAsFixed(1)}'
                                              : d.toStringAsFixed(1),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          )
                        else
                          Row(
                            children: [
                              for (final d in [-1.0, 1.0, 5.0])
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4),
                                    child: FilledButton.tonal(
                                      style: FilledButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 14),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _stepCurrentGoal(cat, goal, d),
                                      child: Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          d > 0
                                              ? '+${d.round()}'
                                              : '${d.round()}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),

                        if (goal.checklist.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Text(
                            tr('☑️ الخطوات الفرعية:', '☑️ Sub-tasks:'),
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          ...goal.checklist.map(
                            (sub) => CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                sub.title,
                                style: TextStyle(
                                  fontSize: 13,
                                  decoration: sub.done
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              value: sub.done,
                              onChanged: (_) {
                                final prevG = goal.rawPercentage;
                                final prevC =
                                    cat.categoryPercentage(capAt100: true);
                                setState(() {
                                  goal.toggleSubTask(sub);
                                  _updatedGoalIdsInSession.add(goal.id);
                                });
                                widget.onDataChanged();
                                widget.onGoalProgressUpdated(
                                    cat, goal, prevG, prevC);
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),
              Row(
                children: [
                  if (safeIdx > 0) ...[
                    OutlinedButton(
                      onPressed: () =>
                          setState(() => _currentIndex = safeIdx - 1),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(tr('السابق', 'Previous')),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0D9488),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () {
                        if (!isLast) {
                          setState(() => _currentIndex = safeIdx + 1);
                        } else {
                          Navigator.pop(context, _updatedGoalIdsInSession.length);
                        }
                      },
                      child: Text(
                        isLast
                            ? tr(
                                'إنهاء الجرد وحفظ التقدم ✅',
                                'Finish Review & Save ✅',
                              )
                            : tr('التالي ←', 'Next →'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
