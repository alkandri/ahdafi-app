import 'package:material_ui/material_ui.dart';
import '../models/goal_models.dart';
import '../utils/app_snackbar.dart';
import '../utils/stitch_theme.dart';
import '../widgets/goal_sparkline_widget.dart';

class CategoryDetailScreen extends StatefulWidget {
  final GoalCategory category;
  final String planYear;
  final bool capAt100;
  final VoidCallback onDataChanged;
  final void Function(GoalItem goal, double previousRawPct, double prevCatPct)
      onGoalProgressUpdated;
  final VoidCallback onEditOrDeleteCategory;

  const CategoryDetailScreen({
    super.key,
    required this.category,
    required this.planYear,
    required this.capAt100,
    required this.onDataChanged,
    required this.onGoalProgressUpdated,
    required this.onEditOrDeleteCategory,
  });

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  bool _reorderMode = false;

  void _quickStep(GoalItem goal, double delta) {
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

  void _toggleInlineSubTask(GoalItem goal, GoalSubTask sub) {
    final prevGoalPct = goal.rawPercentage;
    final prevCatPct = widget.category.categoryPercentage(capAt100: true);
    setState(() {
      goal.toggleSubTask(sub);
    });
    widget.onDataChanged();
    widget.onGoalProgressUpdated(goal, prevGoalPct, prevCatPct);
  }

  void _toggleGoalPaused(GoalItem goal) {
    setState(() {
      goal.isPaused = !goal.isPaused;
    });
    widget.onDataChanged();
    showAppSnackBar(
      context,
      message: goal.isPaused
          ? 'تم تجميد الهدف "${goal.title}" مؤقتاً (خارج الحسبة) ⏸️'
          : 'تم إعادة تفعيل الهدف "${goal.title}" ▶️',
    );
  }

  void _deleteGoalWithUndo(int index, GoalItem removed) {
    setState(() {
      widget.category.goals.removeAt(index);
    });
    widget.onDataChanged();

    showAppSnackBar(
      context,
      message: 'تم مسح الهدف "${removed.title}"',
      action: SnackBarAction(
        label: 'تراجع',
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

          final previewItem = GoalItem(
            id: 'preview',
            title: titleCtrl.text,
            current: parseNum(currentCtrl, 0),
            target: parseNum(targetCtrl, 1),
            startValue: parseNum(startValCtrl, 95),
            isDecimal: isDecimal,
            unit: isReverse ? 'كجم' : (existingGoal?.unit ?? ''),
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
                              ? 'تعديل الهدف'
                              : 'هدف جديد في ${widget.category.name}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (isEditing)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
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
                                ? '⏸️ مؤجل'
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

                  // 2. Goal Title Input
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: 'اسم الهدف',
                      hintText: 'مثال: قراءة كتب أو الوصول إلى 85 كجم',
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
                        label: 'هدف عادي',
                        selected: !isReverse,
                        activeColor: const Color(0xFF0D9488),
                        onTap: () => setSheetState(() {
                          isReverse = false;
                          keepExcelReverse = false;
                        }),
                      ),
                      _ModePillChip(
                        label: 'وزن (تنازلي)',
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
                        label: 'كسور 0.1',
                        selected: isDecimal,
                        activeColor: const Color(0xFF0D9488),
                        onTap: () => setSheetState(() {
                          isDecimal = !isDecimal;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 4. Compact Quick Increment Bar (ONLY shown when editing an existing goal!)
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
                                    padding: const EdgeInsets.only(left: 6),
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
                                    child: const Text(
                                      'تراجع',
                                      style: TextStyle(fontSize: 11.5),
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
                                    child: const Text(
                                      'تصفير',
                                      style: TextStyle(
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
                                ? 'الوزن الحالي (كجم)'
                                : 'اللي واصل له (الحالي)',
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
                            labelText:
                                isReverse ? 'الوزن المطلوب' : 'المطلوب (المستهدف)',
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
                        labelText: 'الوزن عند البداية (كجم)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],

                  // 6. Optional Feature Toggle Pills (Collapsed by default so there's ZERO clutter!)
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _OptionalTogglePill(
                        label: workingChecklist.isEmpty
                            ? '+ خطوات فرعية'
                            : '☑️ الخطوات (${workingChecklist.length})',
                        active: showChecklistSection,
                        onTap: () => setSheetState(
                          () => showChecklistSection = !showChecklistSection,
                        ),
                      ),
                      _OptionalTogglePill(
                        label: noteCtrl.text.trim().isEmpty
                            ? '+ ملاحظة'
                            : '📝 ملاحظة',
                        active: showNoteSection,
                        onTap: () => setSheetState(
                          () => showNoteSection = !showNoteSection,
                        ),
                      ),
                      if (isEditing)
                        _OptionalTogglePill(
                          label: isPaused ? '⏸️ مؤجل مؤقتاً' : '⏸️ تجميد مؤقت',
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
                                    hintText: 'أضف خطوة فرعية أو عنوان كتاب...',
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
                                child: const Text('إضافة',
                                    style: TextStyle(fontSize: 12)),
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
                        labelText: 'ملاحظة على الهدف',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],

                  // Optional Section C: Collapsible Trend Curve & History Log (Edit Mode Only)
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
                            Text(
                              '📈 منحنى التقدم وسجل التواريخ (${existingGoal.history.length})',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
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
                            ...existingGoal.history.reversed.take(5).map((h) {
                              final sign = h.delta > 0 ? '+' : '';
                              final deltaTxt = h.delta.abs() < 0.005
                                  ? 'البداية'
                                  : '$sign${existingGoal.formatValue(h.delta)}';
                              final u = existingGoal.unit.isEmpty
                                  ? ''
                                  : ' ${existingGoal.unit}';
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      h.shortDateText,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Text(
                                        '${existingGoal.formatValue(h.value)}$u ($deltaTxt)',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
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
                                ? 'هدف جديد'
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
                                  g.unit = 'كجم';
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
                                unit: isReverse ? 'كجم' : '',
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
                            isEditing ? 'حفظ التعديلات' : 'حفظ الهدف',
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
                          child: const Text('مسح'),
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
                      cat.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: palette.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pausedCount > 0
                          ? '${cat.activeGoals.length} نشط • $pausedCount مؤجل'
                          : 'إنجاز المجال (${cat.goals.length} أهداف)',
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
                  tooltip: 'ترتيب الأهداف بالسحب',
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
                  child: Text(
                    '${catPct.toStringAsFixed(cat.iconKey == 'heart' && catPct != catPct.roundToDouble() ? 1 : 0)}%',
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
        const SizedBox(height: 12),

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
                      'لا توجد أهداف بعد في ${cat.name}\nاضغط الزر بالأسفل لإضافة هدفك الأول 🎯',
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
                            trailing: Text(g.progressFractionText),
                          ),
                        );
                      },
                    )
                  : ListView.separated(
                      itemCount: cat.goals.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (ctx, idx) {
                        final g = cat.goals[idx];
                        final pct =
                            g.effectivePercentage(capAt100: widget.capAt100);
                        final barRatio = (pct / 100.0).clamp(0.0, 1.0);
                        final stepAmt = g.isDecimal ? 0.1 : 1.0;
                        final isWeightGoal = g.mode == GoalCalcMode.reverse ||
                            g.mode == GoalCalcMode.excelReverse;
                        final forgotten = !g.isPaused &&
                            g.daysSinceUpdate >= 18 &&
                            g.rawPercentage < 100;
                        final smartPace =
                            g.smartRequiredPaceArabic(widget.planYear);

                        return Opacity(
                          opacity: g.isPaused ? 0.76 : 1.0,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => _openGoalBottomSheet(
                              existingGoal: g,
                              existingIndex: idx,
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
                                      ? Colors.amber.withValues(alpha: 0.4)
                                      : palette.border,
                                ),
                                boxShadow:
                                    g.isPaused ? const [] : palette.subtleShadow,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                            if (!g.isPaused && isWeightGoal)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    bottom: 4),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 8,
                                                      vertical: 2.5),
                                                  decoration: BoxDecoration(
                                                    color: cat.color
                                                        .withValues(alpha: 0.13),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  child: Text(
                                                    'هدف وزن عشري (0.1 كجم)',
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
                                                    g.rawPercentage >= 100) ...[
                                                  const SizedBox(width: 6),
                                                  const Text(
                                                    '🏅',
                                                    style:
                                                        TextStyle(fontSize: 13),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            if (g.isPaused)
                                              const Padding(
                                                padding:
                                                    EdgeInsets.only(top: 3),
                                                child: Text(
                                                  '⏸️ مجمّد مؤقتاً (مستبعد من حسبة النسبة)',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFFD97706),
                                                  ),
                                                ),
                                              )
                                            else if (smartPace != null)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    top: 3),
                                                child: Text(
                                                  smartPace,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: palette.muted,
                                                  ),
                                                ),
                                              ),
                                            if (g.note.isNotEmpty)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    top: 3),
                                                child: Text(
                                                  '📝 ${g.note}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: palette.muted,
                                                  ),
                                                ),
                                              ),
                                            if (forgotten)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    top: 3),
                                                child: Text(
                                                  '⏳ لم يُحدّث منذ ${g.daysSinceUpdate} يوم',
                                                  style: const TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFFD97706),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (g.isPaused)
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 4),
                                            minimumSize: const Size(0, 28),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () =>
                                              _toggleGoalPaused(g),
                                          child: Text(
                                            'تفعيل ▶️',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w900,
                                              color: palette.primary,
                                            ),
                                          ),
                                        )
                                      else
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: cat.color
                                                .withValues(alpha: 0.13),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Text(
                                              '${pct.toStringAsFixed(g.isDecimal ? 1 : 0)}%',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w900,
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
                                                  'البداية',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: palette.muted,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${g.formatValue(g.startValue)} ${g.unit.isEmpty ? 'كجم' : g.unit}',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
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
                                            child: Column(
                                              children: [
                                                Text(
                                                  'الحالي',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
                                                    color: cat.color,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${g.formatValue(g.current)} ${g.unit.isEmpty ? 'كجم' : g.unit}',
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w900,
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
                                            child: Column(
                                              children: [
                                                Text(
                                                  'المطلوب',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: palette.muted,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${g.formatValue(g.target)} ${g.unit.isEmpty ? 'كجم' : g.unit}',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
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
                                              _toggleInlineSubTask(g, sub),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8.5, vertical: 4.5),
                                            decoration: BoxDecoration(
                                              color: sub.done
                                                  ? cat.color
                                                      .withValues(alpha: 0.14)
                                                  : palette.surfaceAlt,
                                              borderRadius:
                                                  BorderRadius.circular(10),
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
                                                    fontWeight: FontWeight.w700,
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
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(99),
                                            child: LinearProgressIndicator(
                                              value: barRatio,
                                              minHeight: 7,
                                              backgroundColor:
                                                  palette.surfaceAlt,
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                pct < 0
                                                    ? Colors.redAccent
                                                    : cat.color,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        if (isWeightGoal) ...[
                                          _MiniStepBtn(
                                            label: '-0.1 كجم',
                                            backgroundColor: cat.color,
                                            textColor: Colors.white,
                                            onTap: () =>
                                                _quickStep(g, -stepAmt),
                                          ),
                                          const SizedBox(width: 6),
                                          _MiniStepBtn(
                                            label: '+0.1',
                                            backgroundColor: palette.surfaceAlt,
                                            textColor: palette.text,
                                            onTap: () => _quickStep(g, stepAmt),
                                          ),
                                        ] else ...[
                                          _MiniStepBtn(
                                            label: g.isDecimal ? '-0.1' : '-',
                                            backgroundColor: palette.surfaceAlt,
                                            textColor: palette.text,
                                            onTap: () =>
                                                _quickStep(g, -stepAmt),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8),
                                            child: Text(
                                              g.progressFractionText,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 12.5,
                                                color: palette.text,
                                              ),
                                            ),
                                          ),
                                          _MiniStepBtn(
                                            label: g.isDecimal ? '+0.1' : '+1',
                                            backgroundColor: cat.color,
                                            textColor: Colors.white,
                                            onTap: () => _quickStep(g, stepAmt),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),

        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _openGoalBottomSheet(),
          icon: const Icon(Icons.add_rounded),
          label: Text('إضافة هدف جديد في ${cat.name}'),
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
