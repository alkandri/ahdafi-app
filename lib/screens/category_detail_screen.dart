import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/goal_models.dart';
import '../utils/app_snackbar.dart';
import '../utils/app_strings.dart';
import '../utils/goal_templates.dart';
import '../utils/stitch_theme.dart';
import '../widgets/goal_sparkline_widget.dart';
import '../widgets/number_ticker_text.dart';
import '../widgets/quick_value_dialog.dart';

enum _GoalFilterMode {
  all,
  remaining,
  completed,
}

class CategoryDetailScreen extends StatefulWidget {
  final GoalCategory category;
  final String planYear;
  final bool capAt100;
  final bool hideNumbers;
  final VoidCallback onDataChanged;
  final void Function(GoalItem goal, double previousRawPct, double prevCatPct)
      onGoalProgressUpdated;
  final VoidCallback onEditOrDeleteCategory;

  const CategoryDetailScreen({
    super.key,
    required this.category,
    required this.planYear,
    required this.capAt100,
    this.hideNumbers = false,
    required this.onDataChanged,
    required this.onGoalProgressUpdated,
    required this.onEditOrDeleteCategory,
  });

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  bool _reorderMode = false;
  _GoalFilterMode _filterMode = _GoalFilterMode.all;

  void _quickStep(GoalItem goal, double delta) {
    HapticFeedback.lightImpact();
    final prevGoalPct = goal.rawPercentage;
    final prevCatPct = widget.category.categoryPercentage(capAt100: true);
    final oldVal = goal.current;
    setState(() {
      final next = ((goal.current + delta) * 100).round() / 100.0;
      goal.current = next < 0 ? 0 : next;
      goal.recordProgressUpdate(oldVal, goal.current);
    });
    widget.onDataChanged();
    widget.onGoalProgressUpdated(goal, prevGoalPct, prevCatPct);
  }

  void _openQuickValueDialog(GoalItem goal) {
    showQuickGoalValueDialog(
      context: context,
      category: widget.category,
      goal: goal,
      onApply: (newVal, journalNote) {
        final prevGoalPct = goal.rawPercentage;
        final prevCatPct = widget.category.categoryPercentage(capAt100: true);
        final oldVal = goal.current;
        setState(() {
          goal.current = newVal;
          goal.recordProgressUpdate(oldVal, goal.current, note: journalNote);
        });
        widget.onDataChanged();
        widget.onGoalProgressUpdated(goal, prevGoalPct, prevCatPct);
      },
    );
  }

  void _toggleInlineSubTask(GoalItem goal, GoalSubTask sub) {
    HapticFeedback.lightImpact();
    final prevGoalPct = goal.rawPercentage;
    final prevCatPct = widget.category.categoryPercentage(capAt100: true);
    setState(() {
      goal.toggleSubTask(sub);
    });
    widget.onDataChanged();
    widget.onGoalProgressUpdated(goal, prevGoalPct, prevCatPct);
  }

  void _toggleGoalPaused(GoalItem goal) {
    HapticFeedback.mediumImpact();
    setState(() {
      goal.isPaused = !goal.isPaused;
    });
    widget.onDataChanged();
    showAppSnackBar(
      context,
      message: goal.isPaused
          ? tr(
              'تم تجميد الهدف "${goal.title}" مؤقتاً (خارج الحسبة) ⏸️',
              'Paused goal "${goal.title}" (excluded from %) ⏸️',
            )
          : tr(
              'تم إعادة تفعيل الهدف "${goal.title}" ▶️',
              'Resumed goal "${goal.title}" ▶️',
            ),
    );
  }

  void _deleteGoalWithUndo(int index, GoalItem removed) {
    HapticFeedback.mediumImpact();
    setState(() {
      widget.category.goals.removeAt(index);
    });
    widget.onDataChanged();

    showAppSnackBar(
      context,
      message: tr(
        'تم مسح الهدف "${removed.title}"',
        'Deleted goal "${removed.title}"',
      ),
      action: SnackBarAction(
        label: tr('تراجع', 'Undo'),
        onPressed: () {
          setState(() {
            final insertIdx = index.clamp(0, widget.category.goals.length);
            widget.category.goals.insert(insertIdx, removed);
          });
          widget.onDataChanged();
        },
      ),
    );
  }

  void _openGoalBottomSheet({GoalItem? existingGoal, int? existingIndex}) {
    final isEditing = existingGoal != null;
    final titleCtrl = TextEditingController(text: existingGoal?.title ?? '');
    bool isReverse = existingGoal != null &&
        (existingGoal.mode == GoalCalcMode.reverse ||
            existingGoal.mode == GoalCalcMode.excelReverse);
    bool keepExcelReverse = existingGoal?.mode == GoalCalcMode.excelReverse;
    bool isDecimal = existingGoal?.isDecimal ?? false;
    bool isPaused = existingGoal?.isPaused ?? false;

    final currentCtrl = TextEditingController(
      text: existingGoal != null
          ? existingGoal.formatValue(existingGoal.current)
          : '0',
    );
    final targetCtrl = TextEditingController(
      text: existingGoal != null
          ? existingGoal.formatValue(existingGoal.target)
          : '10',
    );
    final startValCtrl = TextEditingController(
      text: existingGoal != null
          ? existingGoal.formatValue(existingGoal.startValue)
          : '95.0',
    );
    final noteCtrl = TextEditingController(text: existingGoal?.note ?? '');
    final subTaskCtrl = TextEditingController();

    final workingChecklist = existingGoal != null
        ? existingGoal.checklist.map((s) => s.copy()).toList()
        : <GoalSubTask>[];

    bool showChecklistSection = workingChecklist.isNotEmpty;
    bool showNoteSection = (existingGoal?.note ?? '').trim().isNotEmpty;
    bool showHistorySection = false;
    double previousValBeforeZero = existingGoal?.current ?? 0.0;
    String selectedUnit = existingGoal?.unit ?? '';
    final presets =
        GoalTemplatesCatalog.templatesForCategory(widget.category);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final theme = Theme.of(ctx);

          double parseNum(TextEditingController c, double fallback) =>
              double.tryParse(c.text.trim()) ?? fallback;

          String fmtSheetNum(double val) {
            if (!isDecimal) {
              return val == val.roundToDouble()
                  ? val.round().toString()
                  : val.toStringAsFixed(1);
            }
            final r2 = (val * 100).round() / 100.0;
            if ((r2 * 10).round() != r2 * 10) return r2.toStringAsFixed(2);
            return r2.toStringAsFixed(1);
          }

          void adjustField(TextEditingController ctrl, double delta) {
            final cur = parseNum(ctrl, 0);
            final next = ((cur + delta) * 100).round() / 100.0;
            setSheetState(() {
              keepExcelReverse = false;
              ctrl.text = fmtSheetNum(next < 0 ? 0 : next);
            });
          }

          void applyPresetTemplate(GoalPresetTemplate tpl) {
            setSheetState(() {
              titleCtrl.text = tpl.localizedTitle;
              isReverse = tpl.isReverse;
              keepExcelReverse = false;
              isDecimal = tpl.isDecimal;
              selectedUnit = tpl.localizedUnit;
              targetCtrl.text = tpl.isDecimal
                  ? tpl.target.toStringAsFixed(1)
                  : tpl.target.round().toString();
              if (tpl.isReverse) {
                final stStr = tpl.isDecimal
                    ? tpl.startValue.toStringAsFixed(1)
                    : tpl.startValue.round().toString();
                startValCtrl.text = stStr;
                currentCtrl.text = stStr;
              } else {
                currentCtrl.text = '0';
              }
              workingChecklist.clear();
              final subs = tpl.localizedSubTasks;
              for (int i = 0; i < subs.length; i++) {
                workingChecklist.add(
                  GoalSubTask(
                    id: 'sub_tpl_${DateTime.now().microsecondsSinceEpoch}_$i',
                    title: subs[i],
                  ),
                );
              }
              showChecklistSection = workingChecklist.isNotEmpty;
            });
          }

          final previewItem = GoalItem(
            id: 'preview',
            title: titleCtrl.text,
            current: parseNum(currentCtrl, 0),
            target: parseNum(targetCtrl, 1),
            startValue: parseNum(startValCtrl, 95),
            isDecimal: isDecimal,
            unit: isReverse
                ? (selectedUnit.isEmpty ? tr('كجم', 'kg') : selectedUnit)
                : selectedUnit,
            mode: keepExcelReverse
                ? GoalCalcMode.excelReverse
                : (isReverse ? GoalCalcMode.reverse : GoalCalcMode.normal),
          );
          final previewPct =
              previewItem.effectivePercentage(capAt100: widget.capAt100);

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 12,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 18,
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
                        color: theme.dividerColor,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 1. Clean Header
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isEditing
                              ? tr('تعديل الهدف', 'Edit Goal')
                              : tr(
                                  'هدف جديد في ${widget.category.displayName}',
                                  'New Goal in ${widget.category.displayName}',
                                ),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (isEditing)
                        Container(
                          margin: const EdgeInsetsDirectional.only(end: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isPaused
                                ? Colors.amber.withValues(alpha: 0.16)
                                : widget.category.color.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            isPaused
                                ? tr('⏸️ مؤجل', '⏸️ Paused')
                                : '${previewPct.toStringAsFixed(isDecimal ? 1 : 0)}%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: isPaused
                                  ? Colors.amber
                                  : widget.category.color,
                            ),
                          ),
                        ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, size: 21),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // 1.5 Ready-Made 1-Tap Goal Templates Bar (New Goals)
                  if (!isEditing && presets.isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 14,
                          color: widget.category.color,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          tr(
                            'قوالب أهداف جاهزة بضغطة زر:',
                            '1-Tap Ready Goal Templates:',
                          ),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: presets.map((tpl) {
                          return Padding(
                            padding: const EdgeInsetsDirectional.only(end: 7),
                            child: ActionChip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: widget.category.color
                                  .withValues(alpha: 0.10),
                              side: BorderSide(
                                color: widget.category.color
                                    .withValues(alpha: 0.28),
                              ),
                              label: Text(
                                tpl.chipLabel,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              onPressed: () => applyPresetTemplate(tpl),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  // 2. Goal Title Input
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: tr('اسم الهدف', 'Goal Title'),
                      hintText: tr(
                        'مثال: قراءة كتب أو الوصول إلى 85 كجم',
                        'e.g., Read books or Reach 85 kg',
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 3. Compact Single-Row Mode Chips
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _ModePillChip(
                        label: tr('هدف عادي', 'Normal Goal'),
                        selected: !isReverse,
                        activeColor: const Color(0xFF0D9488),
                        onTap: () => setSheetState(() {
                          isReverse = false;
                          keepExcelReverse = false;
                        }),
                      ),
                      _ModePillChip(
                        label: tr('وزن (تنازلي)', 'Weight (Reverse)'),
                        selected: isReverse,
                        activeColor: const Color(0xFF0D9488),
                        onTap: () => setSheetState(() {
                          if (!isReverse) {
                            isReverse = true;
                            keepExcelReverse = false;
                            isDecimal = true;
                            if (!isEditing &&
                                parseNum(currentCtrl, 0) == 0 &&
                                parseNum(targetCtrl, 10) == 10) {
                              startValCtrl.text = '95.0';
                              currentCtrl.text = '95.0';
                              targetCtrl.text = '85.0';
                            }
                          }
                        }),
                      ),
                      _ModePillChip(
                        label: tr('كسور 0.1', 'Decimals 0.1'),
                        selected: isDecimal,
                        activeColor: const Color(0xFF0D9488),
                        onTap: () => setSheetState(() {
                          isDecimal = !isDecimal;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 4. Compact Quick Increment Bar
                  if (isEditing) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isDecimal)
                            Row(
                              children: [
                                for (final step in [
                                  -1.0,
                                  -0.5,
                                  -0.1,
                                  0.1,
                                  0.5,
                                  1.0
                                ])
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 2),
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 6),
                                          minimumSize: const Size(0, 32),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(9),
                                          ),
                                        ),
                                        onPressed: () =>
                                            adjustField(currentCtrl, step),
                                        child: Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Text(
                                            step > 0
                                                ? '+${step.toStringAsFixed(1)}'
                                                : step.toStringAsFixed(1),
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                            ),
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
                                for (final step in [1.0, 5.0, 10.0, -1.0])
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                        end: 6),
                                    child: FilledButton.tonal(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(42, 32),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10),
                                      ),
                                      onPressed: () =>
                                          adjustField(currentCtrl, step),
                                      child: Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          step > 0
                                              ? '+${step.round()}'
                                              : '${step.round()}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                const Spacer(),
                                if (previousValBeforeZero > 0 &&
                                    parseNum(currentCtrl, 0) == 0)
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      minimumSize: const Size(0, 30),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () => setSheetState(() {
                                      currentCtrl.text =
                                          fmtSheetNum(previousValBeforeZero);
                                    }),
                                    child: Text(
                                      tr('تراجع', 'Undo'),
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  )
                                else
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      minimumSize: const Size(0, 30),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () {
                                      previousValBeforeZero =
                                          parseNum(currentCtrl, 0);
                                      setSheetState(() {
                                        keepExcelReverse = false;
                                        currentCtrl.text =
                                            isDecimal ? '0.0' : '0';
                                      });
                                    },
                                    child: Text(
                                      tr('تصفير', 'Reset'),
                                      style: const TextStyle(
                                        color: Colors.redAccent,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  // 5. Side-by-side Current & Target Number Inputs
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: currentCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: isReverse
                                ? tr(
                                    'الوزن الحالي (كجم)',
                                    'Current Weight (kg)',
                                  )
                                : tr(
                                    'اللي واصل له (الحالي)',
                                    'Current Progress',
                                  ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: targetCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: isReverse
                                ? tr('الوزن المطلوب', 'Target Weight')
                                : tr('المطلوب (المستهدف)', 'Target Value'),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (isReverse) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: startValCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setSheetState(() {
                        keepExcelReverse = false;
                      }),
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: tr(
                          'الوزن عند البداية (كجم)',
                          'Starting Weight (kg)',
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],

                  // 6. Optional Feature Toggle Pills
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _OptionalTogglePill(
                        label: workingChecklist.isEmpty
                            ? tr('+ خطوات فرعية', '+ Sub-tasks')
                            : tr(
                                '☑️ الخطوات (${workingChecklist.length})',
                                '☑️ Sub-tasks (${workingChecklist.length})',
                              ),
                        active: showChecklistSection,
                        onTap: () => setSheetState(
                          () => showChecklistSection = !showChecklistSection,
                        ),
                      ),
                      _OptionalTogglePill(
                        label: noteCtrl.text.trim().isEmpty
                            ? tr('+ ملاحظة', '+ Note')
                            : tr('📝 ملاحظة', '📝 Note'),
                        active: showNoteSection,
                        onTap: () => setSheetState(
                          () => showNoteSection = !showNoteSection,
                        ),
                      ),
                      if (isEditing)
                        _OptionalTogglePill(
                          label: isPaused
                              ? tr('⏸️ مؤجل مؤقتاً', '⏸️ Paused')
                              : tr('⏸️ تجميد مؤقت', '⏸️ Pause Goal'),
                          active: isPaused,
                          activeColor: Colors.amber,
                          onTap: () =>
                              setSheetState(() => isPaused = !isPaused),
                        ),
                    ],
                  ),

                  // Optional Section A: Checklist
                  if (showChecklistSection) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: subTaskCtrl,
                                  onSubmitted: (txt) {
                                    final clean = txt.trim();
                                    if (clean.isEmpty) return;
                                    setSheetState(() {
                                      workingChecklist.add(
                                        GoalSubTask(
                                          id: 'st_${DateTime.now().microsecondsSinceEpoch}',
                                          title: clean,
                                        ),
                                      );
                                      subTaskCtrl.clear();
                                    });
                                  },
                                  decoration: InputDecoration(
                                    isDense: true,
                                    hintText: tr(
                                      'أضف خطوة فرعية أو عنوان كتاب...',
                                      'Add a sub-task or book title...',
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 9),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                ),
                                onPressed: () {
                                  final clean = subTaskCtrl.text.trim();
                                  if (clean.isEmpty) return;
                                  setSheetState(() {
                                    workingChecklist.add(
                                      GoalSubTask(
                                        id: 'st_${DateTime.now().microsecondsSinceEpoch}',
                                        title: clean,
                                      ),
                                    );
                                    subTaskCtrl.clear();
                                  });
                                },
                                child: Text(
                                  tr('إضافة', 'Add'),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                          if (workingChecklist.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            ...workingChecklist.map((sub) {
                              return Row(
                                children: [
                                  Checkbox(
                                    visualDensity: VisualDensity.compact,
                                    value: sub.done,
                                    onChanged: (val) {
                                      final nextDone = val ?? false;
                                      setSheetState(() {
                                        sub.done = nextDone;
                                        if (!isReverse) {
                                          final cur = parseNum(currentCtrl, 0);
                                          final stepped =
                                              nextDone ? cur + 1 : cur - 1;
                                          currentCtrl.text = fmtSheetNum(
                                              stepped < 0 ? 0 : stepped);
                                        }
                                      });
                                    },
                                  ),
                                  Expanded(
                                    child: Text(
                                      sub.title,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        decoration: sub.done
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.close_rounded,
                                        size: 16),
                                    onPressed: () => setSheetState(
                                      () => workingChecklist.remove(sub),
                                    ),
                                  ),
                                ],
                              );
                            }),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // Optional Section B: Note
                  if (showNoteSection) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: tr('ملاحظة على الهدف', 'Goal Note'),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],

                  // Optional Section C: Collapsible Trend Curve & History Log
                  if (isEditing && existingGoal.history.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setSheetState(
                        () => showHistorySection = !showHistorySection,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.26),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: theme.dividerColor.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                tr(
                                  '📈 منحنى التقدم وسجل التواريخ (${existingGoal.history.length})',
                                  '📈 Progress Trend & History (${existingGoal.history.length})',
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Icon(
                              showHistorySection
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (showHistorySection) ...[
                      const SizedBox(height: 8),
                      GoalTrendSparkline(
                        history: existingGoal.history,
                        targetValue: parseNum(targetCtrl, existingGoal.target),
                        accentColor: widget.category.color,
                        isDecimal: isDecimal,
                        unit: existingGoal.unit,
                        hideNumbers: widget.hideNumbers,
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ...existingGoal.history.reversed.take(8).map((h) {
                              final sign = h.delta > 0 ? '+' : '';
                              final deltaTxt = h.delta.abs() < 0.005
                                  ? tr('البداية', 'Start')
                                  : '$sign${existingGoal.formatMaskedValue(h.delta, hideNumbers: widget.hideNumbers)}';
                              final uLoc = trUnit(existingGoal.unit);
                              final u = uLoc.isEmpty ? '' : ' $uLoc';
                              final valStr = existingGoal.formatMaskedValue(
                                h.value,
                                hideNumbers: widget.hideNumbers,
                              );
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          h.shortDateText,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                        Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Text(
                                            '$valStr$u ($deltaTxt)',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (h.note.trim().isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 1.5),
                                        child: Text(
                                          widget.hideNumbers
                                              ? '📌 ••••••••'
                                              : '📌 ${h.note}',
                                          style: TextStyle(
                                            fontSize: 11.2,
                                            fontWeight: FontWeight.w700,
                                            color: widget.category.color,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ],
                  ],

                  const SizedBox(height: 16),

                  // 7. Save & Delete Action Row
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF0D9488),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13.5),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () {
                            final title = titleCtrl.text.trim().isEmpty
                                ? tr('هدف جديد', 'New Goal')
                                : titleCtrl.text.trim();
                            final cur = parseNum(currentCtrl, 0);
                            final tgt = parseNum(targetCtrl, 1);
                            final stVal = parseNum(startValCtrl, 95);
                            final prevCatPct = widget.category
                                .categoryPercentage(capAt100: true);

                            if (isEditing) {
                              final g = existingGoal;
                              final prevPct = g.rawPercentage;
                              final oldCur = g.current;
                              setState(() {
                                g.title = title;
                                g.current = cur;
                                g.target = tgt <= 0 ? 1 : tgt;
                                g.startValue = stVal;
                                g.isDecimal = isDecimal;
                                g.isPaused = isPaused;
                                g.mode = keepExcelReverse
                                    ? GoalCalcMode.excelReverse
                                    : (isReverse
                                        ? GoalCalcMode.reverse
                                        : GoalCalcMode.normal);
                                if (isReverse && g.unit.isEmpty) {
                                  g.unit = tr('كجم', 'kg');
                                }
                                g.note = noteCtrl.text.trim();
                                g.checklist = workingChecklist;
                                if ((cur - oldCur).abs() >= 0.005) {
                                  g.recordProgressUpdate(oldCur, cur);
                                } else {
                                  g.updatedAtIso =
                                      DateTime.now().toIso8601String();
                                }
                              });
                              Navigator.pop(ctx);
                              widget.onDataChanged();
                              if (!g.isPaused) {
                                widget.onGoalProgressUpdated(
                                    g, prevPct, prevCatPct);
                              }
                            } else {
                              final created = GoalItem(
                                id: 'g_${DateTime.now().microsecondsSinceEpoch}',
                                title: title,
                                current: cur,
                                target: tgt <= 0 ? 1 : tgt,
                                startValue: stVal,
                                isDecimal: isDecimal,
                                unit: isReverse
                                    ? (selectedUnit.isEmpty
                                        ? tr('كجم', 'kg')
                                        : selectedUnit)
                                    : selectedUnit,
                                mode: isReverse
                                    ? GoalCalcMode.reverse
                                    : GoalCalcMode.normal,
                                note: noteCtrl.text.trim(),
                                checklist: workingChecklist,
                              );
                              if (cur > 0) {
                                created.history.add(
                                  GoalHistoryEntry(
                                    id: 'h_init_${DateTime.now().microsecondsSinceEpoch}',
                                    value: cur,
                                    delta: 0,
                                  ),
                                );
                              }
                              setState(() {
                                widget.category.goals.add(created);
                              });
                              Navigator.pop(ctx);
                              widget.onDataChanged();
                              widget.onGoalProgressUpdated(
                                  created, 0.0, prevCatPct);
                            }
                          },
                          child: Text(
                            isEditing
                                ? tr('حفظ التعديلات', 'Save Changes')
                                : tr('حفظ الهدف', 'Save Goal'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ),
                      ),
                      if (isEditing && existingIndex != null) ...[
                        const SizedBox(width: 10),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 13.5),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _deleteGoalWithUndo(existingIndex, existingGoal);
                          },
                          child: Text(tr('مسح', 'Delete')),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = StitchPalette.of(context);
    final cat = widget.category;
    final catName = cat.displayName;
    final catPct = cat.categoryPercentage(capAt100: widget.capAt100);
    final pausedCount = cat.goals.where((g) => g.isPaused).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stitch Category Summary Bento Card
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: palette.border),
            boxShadow: palette.subtleShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: cat.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(cat.iconData, color: cat.color, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      catName,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: palette.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pausedCount > 0
                          ? tr(
                              '${cat.activeGoals.length} نشط • $pausedCount مؤجل',
                              '${cat.activeGoals.length} active • $pausedCount paused',
                            )
                          : tr(
                              'إنجاز المجال (${cat.goals.length} أهداف)',
                              'Category progress (${cat.goals.length} goals)',
                            ),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (cat.goals.length > 1)
                IconButton(
                  tooltip: tr('ترتيب الأهداف بالسحب', 'Reorder goals'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _reorderMode = !_reorderMode),
                  icon: Icon(
                    Icons.swap_vert_rounded,
                    color: _reorderMode ? cat.color : palette.muted,
                  ),
                ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(
                  color: cat.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: NumberTickerText(
                    value: catPct,
                    decimals:
                        (cat.iconKey == 'heart' && catPct != catPct.roundToDouble())
                            ? 1
                            : 0,
                    suffix: '%',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w900,
                      color: cat.color,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Smart Filter Bar (All | Remaining | Completed ✅) when category has 2+ goals
        if (cat.goals.length >= 2 && !_reorderMode) ...[
          Builder(
            builder: (_) {
              final allCnt = cat.goals.length;
              final doneCnt = cat.goals
                  .where((g) => !g.isPaused && g.rawPercentage >= 100.0)
                  .length;
              final remCnt = cat.goals
                  .where((g) => !g.isPaused && g.rawPercentage < 100.0)
                  .length;
              final filters = <(_GoalFilterMode mode, String label)>[
                (_GoalFilterMode.all, tr('الكل ($allCnt)', 'All ($allCnt)')),
                (
                  _GoalFilterMode.remaining,
                  tr('المتبقي ($remCnt)', 'Remaining ($remCnt)'),
                ),
                (
                  _GoalFilterMode.completed,
                  tr('المكتمل ✅ ($doneCnt)', 'Done ✅ ($doneCnt)'),
                ),
              ];

              return Container(
                key: const ValueKey('category_goal_filter_bar'),
                padding: const EdgeInsets.all(4),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: palette.surfaceAlt,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  children: filters.map((f) {
                    final active = _filterMode == f.$1;
                    return Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _filterMode = f.$1);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6.5,
                          ),
                          decoration: BoxDecoration(
                            color: active ? cat.color : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              f.$2,
                              style: TextStyle(
                                fontSize: 11.8,
                                fontWeight:
                                    active ? FontWeight.w900 : FontWeight.w700,
                                color: active ? Colors.white : palette.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ],

        // Goals List
        Expanded(
          child: cat.goals.isEmpty
              ? Center(
                  child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      tr(
                        'لا توجد أهداف بعد في $catName\nاضغط الزر بالأسفل لإضافة هدفك الأول 🎯',
                        'No goals yet in $catName\nTap the button below to add your first goal 🎯',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.muted,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        height: 1.6,
                      ),
                    ),
                  ),
                )
              : _reorderMode
                  ? ReorderableListView.builder(
                      itemCount: cat.goals.length,
                      onReorderItem: (oldIndex, newIndex) {
                        setState(() {
                          final item = cat.goals.removeAt(oldIndex);
                          cat.goals.insert(newIndex, item);
                        });
                        widget.onDataChanged();
                      },
                      itemBuilder: (ctx, idx) {
                        final g = cat.goals[idx];
                        return Card(
                          key: ValueKey(g.id),
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            leading: const Icon(Icons.drag_handle_rounded),
                            title: Text(
                              g.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            trailing: Text(
                              g.progressFractionDisplayText(
                                hideNumbers: widget.hideNumbers,
                              ),
                            ),
                          ),
                        );
                      },
                    )
                  : Builder(
                      builder: (ctx) {
                        final visibleEntries =
                            <({int realIndex, GoalItem goal})>[];
                        for (int i = 0; i < cat.goals.length; i++) {
                          final g = cat.goals[i];
                          final include = switch (_filterMode) {
                            _GoalFilterMode.all => true,
                            _GoalFilterMode.remaining =>
                              !g.isPaused && g.rawPercentage < 100.0,
                            _GoalFilterMode.completed =>
                              !g.isPaused && g.rawPercentage >= 100.0,
                          };
                          if (include) {
                            visibleEntries.add((realIndex: i, goal: g));
                          }
                        }

                        if (visibleEntries.isEmpty) {
                          return Center(
                            child: Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: palette.surface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: palette.border),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _filterMode == _GoalFilterMode.completed
                                        ? tr(
                                            'لا توجد أهداف مكتملة في هذا الفلتر بعد',
                                            'No completed goals in this filter yet',
                                          )
                                        : tr(
                                            'ما شاء الله! لا توجد أهداف متبقية في هذا الفلتر 🎉',
                                            'Awesome! No remaining goals in this filter 🎉',
                                          ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: palette.muted,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton(
                                    onPressed: () => setState(
                                      () => _filterMode = _GoalFilterMode.all,
                                    ),
                                    child: Text(
                                      tr(
                                        'عرض كل الأهداف (${cat.goals.length})',
                                        'Show All Goals (${cat.goals.length})',
                                      ),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: cat.color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        return ListView.separated(
                          itemCount: visibleEntries.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (ctx, listIdx) {
                            final entry = visibleEntries[listIdx];
                            final g = entry.goal;
                            final realIdx = entry.realIndex;
                            final pct = g.effectivePercentage(
                              capAt100: widget.capAt100,
                            );
                            final barRatio = (pct / 100.0).clamp(0.0, 1.0);
                            final stepAmt = g.isDecimal ? 0.1 : 1.0;
                            final isWeightGoal =
                                g.mode == GoalCalcMode.reverse ||
                                    g.mode == GoalCalcMode.excelReverse;
                            final weightUnit = g.unit.trim().isEmpty
                                ? tr('كجم', 'kg')
                                : trUnit(g.unit);
                            final forgotten = !g.isPaused &&
                                g.daysSinceUpdate >= 18 &&
                                g.rawPercentage < 100;
                            final smartPace = g.smartRequiredPaceDisplay(
                              widget.planYear,
                              hideNumbers: widget.hideNumbers,
                            );

                            return Dismissible(
                              key: ValueKey('goal_swipe_${g.id}'),
                              direction: DismissDirection.horizontal,
                              background: Container(
                                alignment: AlignmentDirectional.centerStart,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 18),
                                decoration: BoxDecoration(
                                  color: g.isPaused
                                      ? const Color(0xFF0D9488)
                                      : const Color(0xFFD97706),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      g.isPaused
                                          ? Icons.play_arrow_rounded
                                          : Icons.pause_circle_filled_rounded,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      g.isPaused
                                          ? tr('تفعيل الهدف', 'Resume Goal')
                                          : tr('تجميد مؤقت', 'Pause Goal'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              secondaryBackground: Container(
                                alignment: AlignmentDirectional.centerEnd,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 18),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF4444),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      tr('مسح الهدف', 'Delete Goal'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Icons.delete_outline_rounded,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                  ],
                                ),
                              ),
                              confirmDismiss: (direction) async {
                                if (direction == DismissDirection.startToEnd) {
                                  _toggleGoalPaused(g);
                                  return false;
                                }
                                return true;
                              },
                              onDismissed: (_) {
                                final idxNow = cat.goals
                                    .indexWhere((item) => item.id == g.id);
                                if (idxNow >= 0) {
                                  _deleteGoalWithUndo(idxNow, g);
                                }
                              },
                              child: Opacity(
                                opacity: g.isPaused ? 0.76 : 1.0,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => _openGoalBottomSheet(
                                    existingGoal: g,
                                    existingIndex: realIdx,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: g.isPaused
                                          ? palette.surfaceAlt
                                          : palette.surface,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: g.isPaused
                                            ? Colors.amber
                                                .withValues(alpha: 0.4)
                                            : palette.border,
                                      ),
                                      boxShadow: g.isPaused
                                          ? const []
                                          : palette.subtleShadow,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  if (!g.isPaused &&
                                                      isWeightGoal)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              bottom: 4),
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal: 8,
                                                                vertical: 2.5),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: cat.color
                                                              .withValues(
                                                                  alpha: 0.13),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(8),
                                                        ),
                                                        child: Text(
                                                          tr(
                                                            'هدف وزن عشري (0.1 $weightUnit)',
                                                            'Decimal Weight Goal (0.1 $weightUnit)',
                                                          ),
                                                          style: TextStyle(
                                                            fontSize: 10.5,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: cat.color,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  Row(
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          g.title,
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            fontSize: 14.5,
                                                            color: palette.text,
                                                          ),
                                                        ),
                                                      ),
                                                      if (!g.isPaused &&
                                                          g.rawPercentage >=
                                                              100) ...[
                                                        const SizedBox(
                                                            width: 6),
                                                        const Text(
                                                          '🏅',
                                                          style: TextStyle(
                                                              fontSize: 13),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                  if (g.isPaused)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 3),
                                                      child: Text(
                                                        tr(
                                                          '⏸️ مجمّد مؤقتاً (مستبعد من حسبة النسبة)',
                                                          '⏸️ Paused temporarily (excluded from %)',
                                                        ),
                                                        style: const TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color:
                                                              Color(0xFFD97706),
                                                        ),
                                                      ),
                                                    )
                                                  else if (smartPace != null)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 3),
                                                      child: Text(
                                                        smartPace,
                                                        style: TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: palette.muted,
                                                        ),
                                                      ),
                                                    ),
                                                  if (g.note.isNotEmpty)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 3),
                                                      child: Text(
                                                        widget.hideNumbers
                                                            ? tr(
                                                                '📝 •••••••• (ملاحظة مخفية)',
                                                                '📝 •••••••• (Private note)',
                                                              )
                                                            : '📝 ${g.note}',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color: palette.muted,
                                                        ),
                                                      ),
                                                    ),
                                                  if (g.history.isNotEmpty &&
                                                      g.history.last.note
                                                          .trim()
                                                          .isNotEmpty)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 3),
                                                      child: Text(
                                                        widget.hideNumbers
                                                            ? tr(
                                                                '📌 •••••••• (سجل مخفي)',
                                                                '📌 •••••••• (Private log)',
                                                              )
                                                            : '📌 ${g.history.last.note.trim()}',
                                                        style: TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: cat.color,
                                                        ),
                                                      ),
                                                    ),
                                                  if (forgotten)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 3),
                                                      child: Text(
                                                        tr(
                                                          '⏳ لم يُحدّث منذ ${g.daysSinceUpdate} يوم',
                                                          '⏳ Not updated for ${g.daysSinceUpdate} days',
                                                        ),
                                                        style: const TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color:
                                                              Color(0xFFD97706),
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            if (g.isPaused)
                                              TextButton(
                                                style: TextButton.styleFrom(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 10,
                                                      vertical: 4),
                                                  minimumSize:
                                                      const Size(0, 28),
                                                  tapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                ),
                                                onPressed: () =>
                                                    _toggleGoalPaused(g),
                                                child: Text(
                                                  tr('تفعيل ▶️', 'Resume ▶️'),
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w900,
                                                    color: palette.primary,
                                                  ),
                                                ),
                                              )
                                            else
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: cat.color.withValues(
                                                      alpha: 0.13),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Directionality(
                                                  textDirection:
                                                      TextDirection.ltr,
                                                  child: NumberTickerText(
                                                    value: pct,
                                                    decimals:
                                                        g.isDecimal ? 1 : 0,
                                                    suffix: '%',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      fontSize: 12.5,
                                                      color: cat.color,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),

                                        // 3-Stage Visual Weight Strip for Reverse/Weight Goals (Stitch Design)
                                        if (!g.isPaused && isWeightGoal) ...[
                                          const SizedBox(height: 10),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: palette.surfaceAlt,
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Column(
                                                    children: [
                                                      Text(
                                                        tr('البداية', 'Start'),
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: palette.muted,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        '${g.formatMaskedValue(g.startValue, hideNumbers: widget.hideNumbers)} $weightUnit',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: palette.text,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Container(
                                                  width: 1,
                                                  height: 26,
                                                  color: palette.border,
                                                ),
                                                Expanded(
                                                  child: InkWell(
                                                    key: ValueKey(
                                                        'goal_tap_val_${g.id}'),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                    onTap: () =>
                                                        _openQuickValueDialog(
                                                            g),
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          vertical: 2),
                                                      child: Column(
                                                        children: [
                                                          Text(
                                                            tr('الحالي ✎',
                                                                'Current ✎'),
                                                            style: TextStyle(
                                                              fontSize: 11,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: cat.color,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              height: 2),
                                                          Text(
                                                            '${g.formatMaskedValue(g.current, hideNumbers: widget.hideNumbers)} $weightUnit',
                                                            style: TextStyle(
                                                              fontSize: 13.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w900,
                                                              color:
                                                                  palette.text,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                Container(
                                                  width: 1,
                                                  height: 26,
                                                  color: palette.border,
                                                ),
                                                Expanded(
                                                  child: Column(
                                                    children: [
                                                      Text(
                                                        tr('المطلوب', 'Target'),
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: palette.muted,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        '${g.formatMaskedValue(g.target, hideNumbers: widget.hideNumbers)} $weightUnit',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: palette.text,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],

                                        // Inline Interactive Checklist Chips when present!
                                        if (!g.isPaused &&
                                            g.checklist.isNotEmpty) ...[
                                          const SizedBox(height: 9),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: g.checklist.map((sub) {
                                              return InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                onTap: () =>
                                                    _toggleInlineSubTask(
                                                        g, sub),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 8.5,
                                                      vertical: 4.5),
                                                  decoration: BoxDecoration(
                                                    color: sub.done
                                                        ? cat.color.withValues(
                                                            alpha: 0.14)
                                                        : palette.surfaceAlt,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                    border: Border.all(
                                                      color: sub.done
                                                          ? cat.color
                                                          : palette.border,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        sub.done
                                                            ? Icons
                                                                .check_circle_rounded
                                                            : Icons
                                                                .radio_button_unchecked_rounded,
                                                        size: 14.5,
                                                        color: sub.done
                                                            ? cat.color
                                                            : palette.muted,
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        sub.title,
                                                        style: TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: sub.done
                                                              ? cat.color
                                                              : palette.text,
                                                          decoration: sub.done
                                                              ? TextDecoration
                                                                  .lineThrough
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

                                        if (!g.isPaused) ...[
                                          const SizedBox(height: 10),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: AnimatedProgressBar(
                                                  value: barRatio,
                                                  minHeight: 7,
                                                  backgroundColor:
                                                      palette.surfaceAlt,
                                                  color: pct < 0
                                                      ? Colors.redAccent
                                                      : cat.color,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              if (isWeightGoal) ...[
                                                _MiniStepBtn(
                                                  label: '-0.1 $weightUnit',
                                                  backgroundColor: cat.color,
                                                  textColor: Colors.white,
                                                  onTap: () =>
                                                      _quickStep(g, -stepAmt),
                                                ),
                                                const SizedBox(width: 6),
                                                _MiniStepBtn(
                                                  label: '+0.1',
                                                  backgroundColor:
                                                      palette.surfaceAlt,
                                                  textColor: palette.text,
                                                  onTap: () =>
                                                      _quickStep(g, stepAmt),
                                                ),
                                              ] else ...[
                                                _MiniStepBtn(
                                                  label: g.isDecimal
                                                      ? '-0.1'
                                                      : '-',
                                                  backgroundColor:
                                                      palette.surfaceAlt,
                                                  textColor: palette.text,
                                                  onTap: () =>
                                                      _quickStep(g, -stepAmt),
                                                ),
                                                Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(horizontal: 5),
                                                  child: InkWell(
                                                    key: ValueKey(
                                                        'goal_tap_val_${g.id}'),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            9),
                                                    onTap: () =>
                                                        _openQuickValueDialog(
                                                            g),
                                                    child: Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 8,
                                                        vertical: 4,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            palette.surfaceAlt,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(9),
                                                        border: Border.all(
                                                          color: palette.border,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        g.progressFractionDisplayText(
                                                          hideNumbers: widget
                                                              .hideNumbers,
                                                        ),
                                                        style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          fontSize: 12.2,
                                                          color: palette.text,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                _MiniStepBtn(
                                                  label: g.isDecimal
                                                      ? '+0.1'
                                                      : '+1',
                                                  backgroundColor: cat.color,
                                                  textColor: Colors.white,
                                                  onTap: () =>
                                                      _quickStep(g, stepAmt),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
        ),

        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _openGoalBottomSheet(),
          icon: const Icon(Icons.add_rounded),
          label: Text(
            tr(
              'إضافة هدف جديد في $catName',
              'Add New Goal in $catName',
            ),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: palette.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 13.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
      ],
    );
  }
}

class _ModePillChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _ModePillChip({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? activeColor : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected
                ? activeColor
                : theme.dividerColor.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: selected
                ? Colors.white
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _OptionalTogglePill extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _OptionalTogglePill({
    required this.label,
    required this.active,
    this.activeColor = const Color(0xFF0D9488),
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? activeColor.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active
                ? activeColor
                : theme.dividerColor.withValues(alpha: 0.38),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? activeColor : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _MiniStepBtn extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;
  final VoidCallback onTap;

  const _MiniStepBtn({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 32, minHeight: 30),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          alignment: Alignment.center,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              label,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
