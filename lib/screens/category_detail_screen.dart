import 'package:material_ui/material_ui.dart';
import '../models/goal_models.dart';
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
    final oldCur = goal.current;
    setState(() {
      final next = ((goal.current + delta) * 100).round() / 100.0;
      goal.current = next < 0 ? 0 : next;
      goal.recordProgressUpdate(oldCur, goal.current);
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

  void _deleteGoalWithUndo(int index, GoalItem removed) {
    setState(() {
      widget.category.goals.removeAt(index);
    });
    widget.onDataChanged();

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: Text('تم مسح الهدف "${removed.title}"'),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () {
            setState(() {
              final insertIdx =
                  index.clamp(0, widget.category.goals.length);
              widget.category.goals.insert(insertIdx, removed);
            });
            widget.onDataChanged();
          },
        ),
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
          : '115.0',
    );
    final noteCtrl = TextEditingController(text: existingGoal?.note ?? '');
    final customDeltaCtrl = TextEditingController();
    final subTaskCtrl = TextEditingController();

    final workingChecklist = existingGoal != null
        ? existingGoal.checklist.map((s) => s.copy()).toList()
        : <GoalSubTask>[];

    double previousValBeforeZero = existingGoal?.current ?? 0.0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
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
            startValue: parseNum(startValCtrl, 115),
            isDecimal: isDecimal,
            unit: isReverse ? 'كجم' : (existingGoal?.unit ?? ''),
            mode: keepExcelReverse
                ? GoalCalcMode.excelReverse
                : (isReverse ? GoalCalcMode.reverse : GoalCalcMode.normal),
          );
          final previewPct =
              previewItem.effectivePercentage(capAt100: widget.capAt100);
          final previewPace =
              previewItem.smartRequiredPaceArabic(widget.planYear);

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 14,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).dividerColor,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isEditing
                            ? 'تعديل الهدف أو الرقم'
                            : 'هدف جديد في ${widget.category.name}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: 'اسم الهدف',
                      hintText: 'مثال: الوصول إلى 90 كجم أو قراءة كتب',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Switches for Weight/Reverse and Decimal support
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          dense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 4),
                          title: const Text(
                            'هدف تنازلي (وزن)',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          value: isReverse,
                          onChanged: (v) => setSheetState(() {
                            isReverse = v ?? false;
                            keepExcelReverse = false;
                            if (isReverse) isDecimal = true;
                          }),
                        ),
                      ),
                      Expanded(
                        child: CheckboxListTile(
                          dense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 4),
                          title: const Text(
                            'كسور عشرية (0.1)',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          value: isDecimal,
                          onChanged: (v) => setSheetState(() {
                            isDecimal = v ?? false;
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Quick Step / Gram & Kilo Bar + Zero Reset
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isDecimal
                                  ? 'تعديل بالغرام والكيلو (0.1 = 100 غرام)'
                                  : 'إضافة سريعة على الرقم',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(50, 26),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                previousValBeforeZero =
                                    parseNum(currentCtrl, 0);
                                setSheetState(() {
                                  keepExcelReverse = false;
                                  currentCtrl.text = isDecimal ? '0.0' : '0';
                                });
                              },
                              child: const Text(
                                'تصفير الرقم (0)',
                                style: TextStyle(
                                    color: Colors.redAccent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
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
                                            vertical: 8),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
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
                              for (final step in [1.0, 5.0, 10.0])
                                Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(46, 36),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10),
                                    ),
                                    onPressed: () =>
                                        adjustField(currentCtrl, step),
                                    child: Text(
                                      '+${step.round()}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                              Expanded(
                                child: TextField(
                                  controller: customDeltaCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true, signed: true),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    hintText: 'رقم...',
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 9),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF0D9488),
                                  minimumSize: const Size(54, 36),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                ),
                                onPressed: () {
                                  final d = double.tryParse(
                                      customDeltaCtrl.text.trim());
                                  if (d == null || d == 0) return;
                                  adjustField(currentCtrl, d);
                                  customDeltaCtrl.clear();
                                },
                                child: const Text('إضافة',
                                    style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        if (previousValBeforeZero > 0 &&
                            parseNum(currentCtrl, 0) == 0)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () => setSheetState(() {
                                currentCtrl.text =
                                    fmtSheetNum(previousValBeforeZero);
                              }),
                              child: const Text(
                                'تراجع عن التصفير',
                                style: TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Direct Current & Target Number Inputs
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: currentCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            labelText: isReverse
                                ? 'الوزن الحالي (كجم)'
                                : 'اللي واصل له (الحالي)',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: targetCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            labelText: isReverse
                                ? 'الوزن المطلوب'
                                : 'المطلوب (المستهدف)',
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
                        labelText:
                            'الوزن عند بداية السنة (لحساب نسبة التقدم 100%)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],

                  if (previewPace != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: widget.category.color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        previewPace,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],

                  // FEATURE 4: Sub-steps Checklist inside Goal
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.32),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          '☑️ خطوات فرعية للهدف (تزيد العداد تلقائياً عند التحديد)',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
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
                                  hintText:
                                      'مثال: اسم كتاب، دورة، أو خطوة...',
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 9),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            FilledButton.tonal(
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
                              child: const Text('+ إضافة'),
                            ),
                          ],
                        ),
                        if (workingChecklist.isNotEmpty) ...[
                          const SizedBox(height: 6),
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

                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: InputDecoration(
                      labelText: 'ملاحظات إضافية (اختياري)',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),

                  // FEATURE 1: Trend Curve & Timestamped History Log
                  if (isEditing && existingGoal.history.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    GoalTrendSparkline(
                      history: existingGoal.history,
                      targetValue: parseNum(targetCtrl, existingGoal.target),
                      accentColor: widget.category.color,
                      isDecimal: isDecimal,
                      unit: existingGoal.unit,
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(ctx)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '🕒 آخر التحديثات المسجلة:',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          ...existingGoal.history.reversed.take(5).map((h) {
                            final sign = h.delta > 0 ? '+' : '';
                            final deltaTxt = h.delta.abs() < 0.005
                                ? 'البداية'
                                : '$sign${existingGoal.formatValue(h.delta)}';
                            final u = existingGoal.unit.isEmpty
                                ? ''
                                : ' ${existingGoal.unit}';
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    h.shortDateText,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Theme.of(ctx)
                                          .colorScheme
                                          .onSurfaceVariant,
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

                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'نسبة الإنجاز المحسوبة:',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      Text(
                        '${previewPct.toStringAsFixed(isDecimal ? 1 : 0)}%',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          color: widget.category.color,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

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
                            final title = titleCtrl.text.trim().isEmpty
                                ? 'هدف جديد'
                                : titleCtrl.text.trim();
                            final cur = parseNum(currentCtrl, 0);
                            final tgt = parseNum(targetCtrl, 1);
                            final stVal = parseNum(startValCtrl, 115);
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
                              widget.onGoalProgressUpdated(
                                  g, prevPct, prevCatPct);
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
                          child: const Text(
                            'حفظ',
                            style: TextStyle(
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
                                horizontal: 16, vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _deleteGoalWithUndo(existingIndex, existingGoal);
                          },
                          child: const Text('مسح الهدف'),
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
    final theme = Theme.of(context);
    final cat = widget.category;
    final catPct = cat.categoryPercentage(capAt100: widget.capAt100);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Clean Category Summary Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: cat.color.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: cat.color,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(cat.iconData, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16.5,
                      ),
                    ),
                    Text(
                      '${cat.goals.length} أهداف في هذا المجال',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (cat.goals.length > 1)
                IconButton(
                  tooltip: 'ترتيب الأهداف بالسحب',
                  onPressed: () =>
                      setState(() => _reorderMode = !_reorderMode),
                  icon: Icon(
                    Icons.swap_vert_rounded,
                    color: _reorderMode
                        ? cat.color
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              Text(
                '${catPct.toStringAsFixed(cat.iconKey == 'heart' && catPct != catPct.roundToDouble() ? 1 : 0)}%',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: cat.color,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Goals List
        Expanded(
          child: cat.goals.isEmpty
              ? Center(
                  child: Text(
                    'لا توجد أهداف بعد في ${cat.name}\nاضغط الزر بالأسفل لإضافة هدفك الأول',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.6,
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
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: ListTile(
                            leading: const Icon(Icons.drag_handle_rounded),
                            title: Text(
                              g.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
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
                        final forgotten =
                            g.daysSinceUpdate >= 18 && g.rawPercentage < 100;
                        final smartPace =
                            g.smartRequiredPaceArabic(widget.planYear);

                        return InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _openGoalBottomSheet(
                            existingGoal: g,
                            existingIndex: idx,
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.32),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color:
                                    theme.dividerColor.withValues(alpha: 0.18),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  g.title,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14.5,
                                                  ),
                                                ),
                                              ),
                                              if (g.rawPercentage >= 100) ...[
                                                const SizedBox(width: 6),
                                                const Text('🏅',
                                                    style: TextStyle(
                                                        fontSize: 13)),
                                              ],
                                            ],
                                          ),
                                          if (smartPace != null)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 3),
                                              child: Text(
                                                smartPace,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                          if (g.note.isNotEmpty)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 3),
                                              child: Text(
                                                '📝 ${g.note}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                          if (forgotten)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 3),
                                              child: Text(
                                                '⏳ لم يُحدّث منذ ${g.daysSinceUpdate} يوم',
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color: Colors.amber,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.surface,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${pct.toStringAsFixed(g.isDecimal ? 1 : 0)}%',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                // Inline Interactive Checklist Chips when present!
                                if (g.checklist.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: g.checklist.map((sub) {
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () =>
                                            _toggleInlineSubTask(g, sub),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: sub.done
                                                ? cat.color
                                                    .withValues(alpha: 0.16)
                                                : theme.colorScheme.surface,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: sub.done
                                                  ? cat.color
                                                  : theme.dividerColor
                                                      .withValues(alpha: 0.25),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                sub.done
                                                    ? Icons.check_box_rounded
                                                    : Icons
                                                        .check_box_outline_blank_rounded,
                                                size: 15,
                                                color: sub.done
                                                    ? cat.color
                                                    : theme.colorScheme
                                                        .onSurfaceVariant,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                sub.title,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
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

                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(99),
                                        child: LinearProgressIndicator(
                                          value: barRatio,
                                          minHeight: 8,
                                          backgroundColor:
                                              theme.colorScheme.surface,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                            pct < 0
                                                ? Colors.redAccent
                                                : cat.color,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    _MiniStepBtn(
                                      label: g.isDecimal ? '-0.1' : '-',
                                      backgroundColor:
                                          theme.colorScheme.surface,
                                      textColor: theme.colorScheme.onSurface,
                                      onTap: () => _quickStep(g, -stepAmt),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8),
                                      child: Text(
                                        g.progressFractionText,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                    _MiniStepBtn(
                                      label: g.isDecimal ? '+0.1' : '+',
                                      backgroundColor: cat.color,
                                      textColor: Colors.white,
                                      onTap: () => _quickStep(g, stepAmt),
                                    ),
                                  ],
                                ),
                              ],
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
            backgroundColor: const Color(0xFF0D9488),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
      ],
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
