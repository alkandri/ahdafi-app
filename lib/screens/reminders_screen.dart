import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../models/goal_models.dart';
import '../services/notification_biometric_service.dart';
import '../utils/app_snackbar.dart';
import '../utils/app_strings.dart';

class RemindersScreen extends StatefulWidget {
  final List<ReminderSchedule> reminders;
  final YearPlan currentYearPlan;
  final String annualPctText;
  final Future<void> Function() onRemindersChanged;

  const RemindersScreen({
    super.key,
    required this.reminders,
    required this.currentYearPlan,
    required this.annualPctText,
    required this.onRemindersChanged,
  });

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  final TextEditingController _titleCtrl = TextEditingController();
  TimeOfDay _selectedTime = const TimeOfDay(hour: 20, minute: 30);
  ReminderRepeatType _repeatType = ReminderRepeatType.weeklyDays;
  final List<int> _selectedWeekdays = [DateTime.friday];
  int _monthDay = 25;
  int _intervalDays = 3;
  String? _linkedGoalId;

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  List<({GoalCategory cat, GoalItem goal})> _allGoals() {
    final items = <({GoalCategory cat, GoalItem goal})>[];
    for (final c in widget.currentYearPlan.categories) {
      for (final g in c.goals) {
        items.add((cat: c, goal: g));
      }
    }
    return items;
  }

  String? _findGoalTitle(String? goalId) {
    if (goalId == null) return null;
    for (final item in _allGoals()) {
      if (item.goal.id == goalId) {
        return '${item.cat.displayName} • ${item.goal.title}';
      }
    }
    return null;
  }

  Future<void> _addReminder() async {
    String title = _titleCtrl.text.trim();
    final linkedLabel = _findGoalTitle(_linkedGoalId);
    if (title.isEmpty) {
      title = linkedLabel ??
          tr('مراجعة أهدافي السنوية', 'Annual Goals Check-In');
    }

    final created = ReminderSchedule(
      id: 'rem_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      linkedGoalId: _linkedGoalId,
      hour: _selectedTime.hour,
      minute: _selectedTime.minute,
      repeatType: _repeatType,
      weekdays: List<int>.from(_selectedWeekdays),
      monthDay: _monthDay,
      intervalDays: _intervalDays,
      enabled: true,
    );

    setState(() {
      widget.reminders.insert(0, created);
      _titleCtrl.clear();
      _linkedGoalId = null;
    });
    await widget.onRemindersChanged();

    if (mounted) {
      showAppSnackBar(
        context,
        message: tr(
          'تم حفظ وجدولة الإشعار بنجاح 🔔',
          'Reminder saved and scheduled 🔔',
        ),
      );
    }
  }

  void _deleteWithUndo(int index, ReminderSchedule rem) {
    setState(() {
      widget.reminders.removeAt(index);
    });
    widget.onRemindersChanged();

    showAppSnackBar(
      context,
      message: tr(
        'تم مسح الإشعار "${rem.displayTitle}"',
        'Deleted reminder "${rem.displayTitle}"',
      ),
      action: SnackBarAction(
        label: tr('تراجع', 'Undo'),
        onPressed: () {
          setState(() {
            widget.reminders
                .insert(index.clamp(0, widget.reminders.length), rem);
          });
          widget.onRemindersChanged();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final goalsList = _allGoals();

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // Creator Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('إضافة تذكير جديد', 'Add New Reminder'),
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: tr('عنوان التذكير', 'Reminder Title'),
                  hintText: tr(
                    'مثال: مراجعة أهداف الأسبوع أو المشي',
                    'e.g., Weekly goals review or Walk',
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Optional Linked Goal (Enables Lock-Screen +1 Quick Action!)
              DropdownButtonFormField<String?>(
                initialValue: _linkedGoalId,
                isExpanded: true,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: tr(
                    'ربط بهدف محدد (يفعّل زر "تم اليوم +1" بالإشعار)',
                    'Link to a goal (enables "+1 Done" notification button)',
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      tr(
                        'مراجعة عامة لكل الأهداف',
                        'General check-in for all goals',
                      ),
                    ),
                  ),
                  ...goalsList.map(
                    (entry) => DropdownMenuItem<String?>(
                      value: entry.goal.id,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          '${entry.cat.displayName}: ${entry.goal.title}',
                        ),
                      ),
                    ),
                  ),
                ],
                onChanged: (val) => setState(() => _linkedGoalId = val),
              ),
              const SizedBox(height: 10),

              // Time Picker Row
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _selectedTime,
                  );
                  if (picked != null) {
                    setState(() => _selectedTime = picked);
                  }
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: theme.dividerColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr('متى يوصلك؟ (وقت الإشعار)', 'Reminder Time'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      Text(
                        '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF14B8A6),
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Repeat Mode Chips
              Text(
                tr('متى يتكرر؟', 'Repeat Cadence'),
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(tr('يومياً', 'Daily')),
                    selected: _repeatType == ReminderRepeatType.daily,
                    onSelected: (_) =>
                        setState(() => _repeatType = ReminderRepeatType.daily),
                  ),
                  ChoiceChip(
                    label: Text(tr('أيام محددة', 'Specific Days')),
                    selected: _repeatType == ReminderRepeatType.weeklyDays,
                    onSelected: (_) => setState(
                        () => _repeatType = ReminderRepeatType.weeklyDays),
                  ),
                  ChoiceChip(
                    label: Text(tr('شهرياً', 'Monthly')),
                    selected: _repeatType == ReminderRepeatType.monthly,
                    onSelected: (_) => setState(
                        () => _repeatType = ReminderRepeatType.monthly),
                  ),
                  ChoiceChip(
                    label: Text(tr('كل عدة أيام', 'Every N Days')),
                    selected: _repeatType == ReminderRepeatType.intervalDays,
                    onSelected: (_) => setState(
                        () => _repeatType = ReminderRepeatType.intervalDays),
                  ),
                ],
              ),

              if (_repeatType == ReminderRepeatType.weeklyDays) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ReminderSchedule.arabicWeekdayNames.keys
                      .map((dayCode) {
                    final active = _selectedWeekdays.contains(dayCode);
                    return FilterChip(
                      label: Text(
                        trWeekdayFull(dayCode),
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: active,
                      onSelected: (v) {
                        setState(() {
                          if (!v && _selectedWeekdays.length > 1) {
                            _selectedWeekdays.remove(dayCode);
                          } else if (v &&
                              !_selectedWeekdays.contains(dayCode)) {
                            _selectedWeekdays.add(dayCode);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ],

              if (_repeatType == ReminderRepeatType.monthly) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        tr(
                          'يوم الشهر (مثلاً 25 مع الراتب):',
                          'Day of the month (e.g., 25):',
                        ),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    DropdownButton<int>(
                      value: _monthDay,
                      items: List.generate(
                        28,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text(tr('يوم ${i + 1}', 'Day ${i + 1}')),
                        ),
                      ),
                      onChanged: (v) {
                        if (v != null) setState(() => _monthDay = v);
                      },
                    ),
                  ],
                ),
              ],

              if (_repeatType == ReminderRepeatType.intervalDays) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr('يتكرر بانتظام كل:', 'Repeat every:'),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    DropdownButton<int>(
                      value: _intervalDays,
                      items: [2, 3, 5, 7, 10, 14, 21, 30]
                          .map((d) => DropdownMenuItem(
                                value: d,
                                child: Text(tr('$d أيام', '$d days')),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _intervalDays = v);
                      },
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _addReminder,
                icon: const Icon(Icons.notifications_active_rounded, size: 18),
                label: Text(tr('حفظ وجدولة الإشعار', 'Save & Schedule Reminder')),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
              ),
            ],
          ),
        ),

        if (!kIsWeb) ...[
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: () async {
              final firstGoal = goalsList.isNotEmpty ? goalsList.first : null;
              await NotificationBiometricService.instance.sendTestNotification(
                annualPctText: widget.annualPctText,
                sampleGoalId: firstGoal?.goal.id,
                sampleGoalTitle: firstGoal?.goal.title,
              );
              if (context.mounted) {
                showAppSnackBar(
                  context,
                  message: tr(
                    'تم إرسال إشعار تجريبي لجهازك الآن 📱',
                    'Test notification sent to your device 📱',
                  ),
                );
              }
            },
            icon: const Icon(Icons.send_to_mobile_rounded, size: 18),
            label: Text(
              tr(
                'إرسال إشعار تجريبي على جوالي الآن',
                'Send Test Notification Now',
              ),
            ),
          ),
        ],

        const SizedBox(height: 14),
        Text(
          tr(
            'الإشعارات المجدولة (${widget.reminders.length})',
            'Scheduled Reminders (${widget.reminders.length})',
          ),
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),

        if (widget.reminders.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              tr('لا توجد إشعارات مجدولة بعد', 'No reminders scheduled yet'),
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          )
        else
          ...List.generate(widget.reminders.length, (index) {
            final r = widget.reminders[index];
            final linkedName = _findGoalTitle(r.linkedGoalId);
            return Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.displayTitle,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '⏰ ${r.formattedTime} • ${r.repeatSummaryArabic}',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (linkedName != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              tr(
                                '⚡ زر التحديث السريع (+1): $linkedName',
                                '⚡ Quick (+1) action: $linkedName',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF14B8A6),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Switch(
                    value: r.enabled,
                    onChanged: (v) async {
                      setState(() => r.enabled = v);
                      await widget.onRemindersChanged();
                    },
                  ),
                  IconButton(
                    tooltip: tr('مسح الإشعار', 'Delete Reminder'),
                    onPressed: () => _deleteWithUndo(index, r),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.redAccent,
                      size: 20,
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}
