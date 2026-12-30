import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/goal_models.dart';
import '../utils/app_strings.dart';
import '../utils/stitch_theme.dart';

/// Opens a fast, compact Tap-to-Type dialog to enter an exact numeric progress value
/// (or tap smart scale-aware increment chips like +50, +100, +250, +500 for large goals),
/// plus an optional 1-line journal note recorded in the goal's history log.
Future<bool> showQuickGoalValueDialog({
  required BuildContext context,
  required GoalCategory category,
  required GoalItem goal,
  required void Function(double newValue, String journalNote) onApply,
}) async {
  final valCtrl = TextEditingController(text: goal.formatValue(goal.current));
  final noteCtrl = TextEditingController();
  final isWeight = goal.mode == GoalCalcMode.reverse ||
      goal.mode == GoalCalcMode.excelReverse;
  final uLoc = goal.unit.trim().isEmpty
      ? (isWeight ? tr('كجم', 'kg') : '')
      : trUnit(goal.unit);
  final uSuffix = uLoc.isEmpty ? '' : ' $uLoc';

  final List<double> quickDeltas;
  if (isWeight) {
    quickDeltas = const [-1.0, -0.5, -0.2, 0.2, 0.5];
  } else if (goal.target >= 2000) {
    quickDeltas = const [50, 100, 250, 500];
  } else if (goal.target >= 200) {
    quickDeltas = const [10, 25, 50, 100];
  } else if (goal.target >= 30) {
    quickDeltas = const [1, 5, 10, -1];
  } else if (goal.isDecimal) {
    quickDeltas = const [-0.5, -0.1, 0.5, 1.0];
  } else {
    quickDeltas = const [1, 2, 5, -1];
  }

  String fmtNum(double v) {
    if (!goal.isDecimal && v == v.roundToDouble()) {
      return v.round().toString();
    }
    final r2 = (v * 100).round() / 100.0;
    if ((r2 * 10).round() != r2 * 10) return r2.toStringAsFixed(2);
    return r2.toStringAsFixed(1);
  }

  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (dialogCtx, setDialogState) {
        final palette = StitchPalette.of(dialogCtx);

        void applyDeltaToInput(double delta) {
          HapticFeedback.selectionClick();
          final base = double.tryParse(valCtrl.text.trim()) ?? goal.current;
          final next = ((base + delta) * 100).round() / 100.0;
          setDialogState(() {
            valCtrl.text = fmtNum(next < 0 ? 0 : next);
          });
        }

        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          titlePadding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
          contentPadding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
          actionsPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          title: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: category.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  category.iconData,
                  color: category.color,
                  size: 16.5,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  goal.title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr(
                    'المطلوب: ${goal.formatValue(goal.target)}$uSuffix',
                    'Target: ${goal.formatValue(goal.target)}$uSuffix',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('quick_val_input'),
                  controller: valCtrl,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: tr('الرقم الحالي الجديد', 'New Current Value'),
                    suffixText: uLoc.isEmpty ? null : uLoc,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: quickDeltas.map((d) {
                    final lbl = d > 0 ? '+${fmtNum(d)}' : fmtNum(d);
                    return ActionChip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: category.color.withValues(alpha: 0.11),
                      side: BorderSide(
                        color: category.color.withValues(alpha: 0.28),
                      ),
                      label: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          lbl,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: category.color,
                          ),
                        ),
                      ),
                      onPressed: () => applyDeltaToInput(d),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('quick_val_note_input'),
                  controller: noteCtrl,
                  maxLength: 100,
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    isDense: true,
                    counterText: '',
                    prefixIcon: const Icon(Icons.edit_note_rounded, size: 18),
                    labelText: tr(
                      'مذكرة قصيرة في السجل (اختياري)',
                      'Short journal note in log (optional)',
                    ),
                    hintText: tr(
                      'مثال: اسم الكتاب أو ملاحظة الإنجاز...',
                      'e.g., Book name or milestone note...',
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(tr('إلغاء', 'Cancel')),
            ),
            FilledButton(
              key: const ValueKey('quick_val_save_btn'),
              style: FilledButton.styleFrom(
                backgroundColor: category.color,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                final parsed = double.tryParse(
                  valCtrl.text.trim().replaceAll(',', ''),
                );
                if (parsed == null) return;
                HapticFeedback.lightImpact();
                onApply(parsed < 0 ? 0 : parsed, noteCtrl.text.trim());
                Navigator.pop(dialogCtx, true);
              },
              child: Text(
                tr('حفظ التحديث', 'Save Update'),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        );
      },
    ),
  );
  return saved == true;
}
