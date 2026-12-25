import 'package:material_ui/material_ui.dart';
import '../models/goal_models.dart';
import '../utils/app_strings.dart';

class OnboardingWizardScreen extends StatefulWidget {
  final String initialYear;
  final String languageCode;
  final ValueChanged<String> onLanguageChanged;
  final Future<void> Function({
    required String year,
    required List<GoalCategory> categories,
    ReminderSchedule? initialReminder,
  }) onCompleteOnboarding;
  final Future<void> Function() onRestoreFromFile;
  final Future<void> Function(String pastedJson) onRestoreFromText;

  const OnboardingWizardScreen({
    super.key,
    required this.initialYear,
    this.languageCode = 'ar',
    required this.onLanguageChanged,
    required this.onCompleteOnboarding,
    required this.onRestoreFromFile,
    required this.onRestoreFromText,
  });

  @override
  State<OnboardingWizardScreen> createState() => _OnboardingWizardScreenState();
}

class _OnboardingWizardScreenState extends State<OnboardingWizardScreen> {
  int _step = 0; // 0..3
  late String _selectedYear;

  // Step 2: Suggested category options stay visible, starting unchecked by default
  final Set<String> _selectedPresetKeys = <String>{};
  final List<GoalCategory> _customCategories = [];

  // Step 3: Guided first goal creation
  int _selectedCatIndexForFirstGoal = 0;
  final TextEditingController _goalTitleCtrl = TextEditingController();
  final TextEditingController _goalTargetCtrl =
      TextEditingController(text: '12');
  final TextEditingController _goalCurrentCtrl =
      TextEditingController(text: '0');
  final TextEditingController _goalStartWeightCtrl =
      TextEditingController(text: '95.0');
  bool _firstGoalIsWeight = false;
  bool _firstGoalIsDecimal = false;

  // Step 4: First weekly reminder (optional, unchecked by default)
  bool _enableWeeklyReminder = false;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 20, minute: 30);
  int _reminderWeekday = DateTime.friday;

  @override
  void initState() {
    super.initState();
    _selectedYear = widget.initialYear;
  }

  @override
  void dispose() {
    _goalTitleCtrl.dispose();
    _goalTargetCtrl.dispose();
    _goalCurrentCtrl.dispose();
    _goalStartWeightCtrl.dispose();
    super.dispose();
  }

  List<GoalCategory> _buildChosenCategories() {
    final result = <GoalCategory>[];
    for (final preset in CategoryIconCatalog.presets.take(7)) {
      if (_selectedPresetKeys.contains(preset.iconKey)) {
        result.add(
          GoalCategory(
            id: 'cat_${preset.iconKey}',
            name: preset.localizedLabel,
            iconKey: preset.iconKey,
            colorValue: preset.colorValue,
            goals: [],
          ),
        );
      }
    }
    for (final custom in _customCategories) {
      result.add(custom.copy());
    }
    return result;
  }

  void _showAddCustomCategoryDialog() {
    final nameCtrl = TextEditingController();
    var chosenPreset = CategoryIconCatalog.presets[7];
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(tr('إضافة مجال خاص', 'Add Custom Category')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: tr('اسم المجال', 'Category Name'),
                  hintText: tr(
                    'مثال: التجارة أو الهوايات',
                    'e.g., Business or Hobbies',
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                tr('اختر الأيقونة واللون:', 'Choose Icon & Color:'),
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: CategoryIconCatalog.presets.map((p) {
                  final active = chosenPreset.iconKey == p.iconKey;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setModalState(() => chosenPreset = p),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: p.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: active ? p.color : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Icon(p.icon, color: p.color, size: 20),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                final txt = nameCtrl.text.trim();
                if (txt.isEmpty) return;
                setState(() {
                  _customCategories.add(
                    GoalCategory(
                      id: 'cat_${DateTime.now().microsecondsSinceEpoch}',
                      name: txt,
                      iconKey: chosenPreset.iconKey,
                      colorValue: chosenPreset.colorValue,
                    ),
                  );
                });
                Navigator.pop(ctx);
              },
              child: Text(tr('إضافة', 'Add')),
            ),
          ],
        ),
      ),
    );
  }

  void _showPasteBackupDialog() {
    final pasteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          tr(
            'استعادة من نص النسخة الاحتياطية',
            'Restore from Backup JSON Code',
          ),
        ),
        content: TextField(
          controller: pasteCtrl,
          maxLines: 6,
          decoration: InputDecoration(
            hintText: tr(
              'الصق كود النسخة الاحتياطية (JSON) هنا...',
              'Paste your backup JSON code here...',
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
            onPressed: () async {
              final raw = pasteCtrl.text.trim();
              if (raw.isEmpty) return;
              Navigator.pop(ctx);
              await widget.onRestoreFromText(raw);
            },
            child: Text(tr('استعادة الآن', 'Restore Now')),
          ),
        ],
      ),
    );
  }

  Future<void> _finishWizard() async {
    final cats = _buildChosenCategories();

    final title = _goalTitleCtrl.text.trim();
    if (title.isNotEmpty && cats.isNotEmpty) {
      final safeIdx = _selectedCatIndexForFirstGoal.clamp(0, cats.length - 1);
      final target = double.tryParse(_goalTargetCtrl.text.trim()) ?? 10.0;
      final current = double.tryParse(_goalCurrentCtrl.text.trim()) ?? 0.0;
      final startW =
          double.tryParse(_goalStartWeightCtrl.text.trim()) ?? (target + 15.0);

      cats[safeIdx].goals.add(
        GoalItem(
          id: 'g_${DateTime.now().microsecondsSinceEpoch}',
          title: title,
          current: current,
          target: target <= 0 ? 1.0 : target,
          mode: _firstGoalIsWeight ? GoalCalcMode.reverse : GoalCalcMode.normal,
          isDecimal: _firstGoalIsDecimal || _firstGoalIsWeight,
          unit: _firstGoalIsWeight ? tr('كجم', 'kg') : '',
          startValue: startW,
        ),
      );
    }

    ReminderSchedule? initialRem;
    if (_enableWeeklyReminder) {
      initialRem = ReminderSchedule(
        id: 'rem_weekly_default',
        title: tr('مراجعة أهدافي الأسبوعية', 'Weekly Goals Review'),
        hour: _reminderTime.hour,
        minute: _reminderTime.minute,
        repeatType: ReminderRepeatType.weeklyDays,
        weekdays: [_reminderWeekday],
        enabled: true,
      );
    }

    await widget.onCompleteOnboarding(
      year: _selectedYear,
      categories: cats,
      initialReminder: initialRem,
    );
  }

  Widget _buildLanguagePillButton(String code, String label) {
    final active = AppLang.code == code;
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: () {
        if (AppLang.code == code) return;
        widget.onLanguageChanged(code);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF0D9488) : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w900,
            color: active ? Colors.white : const Color(0xFF0D9488),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chosenCats = _buildChosenCategories();

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top bar: Step indicator + Arabic/English user selector
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        tr(
                          'خطوة ${_step + 1} من 4',
                          'Step ${_step + 1} of 4',
                        ),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: const Color(0xFF14B8A6),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF0D9488).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildLanguagePillButton('ar', 'العربية'),
                            _buildLanguagePillButton('en', 'English'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Step Progress Bar
              Row(
                children: List.generate(4, (idx) {
                  final active = idx <= _step;
                  return Expanded(
                    child: Container(
                      height: 5,
                      margin: EdgeInsetsDirectional.only(
                        end: idx < 3 ? 6 : 0,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFF0D9488)
                            : theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 12),

              // Step Content
              Expanded(
                child: SingleChildScrollView(
                  child: _buildCurrentStepBody(theme, chosenCats),
                ),
              ),

              const SizedBox(height: 12),
              // Navigation Buttons
              Row(
                children: [
                  if (_step > 0) ...[
                    OutlinedButton(
                      onPressed: () => setState(() => _step--),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(tr('السابق', 'Back')),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        if (_step < 3) {
                          setState(() => _step++);
                        } else {
                          _finishWizard();
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0D9488),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        _step < 3
                            ? tr('التالي', 'Next')
                            : tr(
                                'ابدأ رحلتي السنوية 🎯',
                                'Start My Annual Plan 🎯',
                              ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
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

  Widget _buildCurrentStepBody(
      ThemeData theme, List<GoalCategory> chosenCats) {
    final nowYear = DateTime.now().year;
    final yearOptions = [
      (nowYear - 1).toString(),
      nowYear.toString(),
      (nowYear + 1).toString(),
    ];
    if (!yearOptions.contains(_selectedYear)) {
      yearOptions.insert(0, _selectedYear);
    }

    switch (_step) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: const Color(0xFF0D9488).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.donut_large_rounded,
                color: Color(0xFF14B8A6),
                size: 34,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr(
                'أهلاً بك في أهدافي السنوية',
                'Welcome to Annual Goals',
              ),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'بديلك البسيط والأنيق عن جداول الإكسل لمتابعة أهدافك طوال السنة بدائرة بيانية واضحة وإشعارات تذكير ذكية.',
                'Your clean, modern alternative to Excel spreadsheets for tracking annual goals on one clear screen with smart reminders.',
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  const Icon(Icons.shield_outlined,
                      color: Color(0xFF10B981), size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr(
                        'خصوصية تامة 100%: جميع أهدافك وأرقامك تُحفظ محلياً على جهازك فقط، ولا يراها أي شخص آخر.',
                        '100% Private & Offline: All your goals and numbers stay strictly on your device with no account or server.',
                      ),
                      style: const TextStyle(fontSize: 12.5, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              tr(
                'اختر السنة التي تريد البدء بمتابعتها:',
                'Select the year you want to track:',
              ),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 10),
            Row(
              children: yearOptions.map((yr) {
                final selected = _selectedYear == yr;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: SizedBox(
                        width: double.infinity,
                        child: Text(
                          yr,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      selected: selected,
                      onSelected: (_) => setState(() => _selectedYear = yr),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 26),
            const Divider(),
            const SizedBox(height: 12),
            Text(
              tr(
                'هل لديك نسخة احتياطية سابقة (أو نقلت لجهاز جديد)؟',
                'Already have a backup from another device?',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: widget.onRestoreFromFile,
              icon: const Icon(Icons.restore_rounded, size: 19),
              label: Text(
                tr(
                  'استعادة بياناتي من ملف نسخة احتياطية',
                  'Restore Data from Backup File',
                ),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: TextButton(
                onPressed: _showPasteBackupDialog,
                child: Text(
                  tr(
                    'أو لصق كود النسخة الاحتياطية كنص',
                    'Or paste backup JSON code',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                tr(
                  'تواصل مع المطور: alkandri13@gmail.com',
                  'Developer Contact: alkandri13@gmail.com',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        );

      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'اختر مجالات حياتك لسنة $_selectedYear',
                'Choose Your Life Categories for $_selectedYear',
              ),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                'حدد المجالات التي تهمك (تقدر تضيف أو تعدل أو تمسح أي مجال لاحقاً بأي وقت):',
                'Select the categories you care about (you can add, edit, or delete categories anytime):',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      tr(
                        'المجالات المختارة: ${chosenCats.length}',
                        'Selected: ${chosenCats.length}',
                      ),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF14B8A6),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() {
                          final all7 = CategoryIconCatalog.presets
                              .take(7)
                              .map((p) => p.iconKey)
                              .toList();
                          if (_selectedPresetKeys.length == all7.length) {
                            _selectedPresetKeys.clear();
                          } else {
                            _selectedPresetKeys.addAll(all7);
                          }
                        });
                      },
                      icon: Icon(
                        _selectedPresetKeys.length == 7
                            ? Icons.deselect_rounded
                            : Icons.done_all_rounded,
                        size: 17,
                      ),
                      label: Text(
                        _selectedPresetKeys.length == 7
                            ? tr('إلغاء التحديد', 'Deselect All')
                            : tr('تحديد الكل', 'Select All'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...CategoryIconCatalog.presets.take(7).map((preset) {
              final isSelected = _selectedPresetKeys.contains(preset.iconKey);
              return Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    setState(() {
                      if (isSelected) {
                        _selectedPresetKeys.remove(preset.iconKey);
                      } else {
                        _selectedPresetKeys.add(preset.iconKey);
                      }
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? preset.color.withValues(alpha: 0.12)
                          : theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isSelected
                            ? preset.color
                            : theme.dividerColor.withValues(alpha: 0.2),
                        width: 1.4,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: preset.color.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child:
                              Icon(preset.icon, color: preset.color, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            preset.localizedLabel,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          color: isSelected
                              ? preset.color
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            ..._customCategories.map(
              (custom) => Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: custom.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: custom.color, width: 1.4),
                  ),
                  child: Row(
                    children: [
                      Icon(custom.iconData, color: custom.color, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          custom.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () => setState(
                          () => _customCategories.remove(custom),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: _showAddCustomCategoryDialog,
              icon: const Icon(Icons.add_rounded),
              label: Text(
                tr('إضافة مجال خاص باسمك', 'Add Your Own Custom Category'),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        );

      case 2:
        if (chosenCats.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('البداية بصفحة فارغة تماماً', 'Starting with a Clean Slate'),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.32),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  tr(
                    'لم تختر أي مجال في الخطوة السابقة — سيفتح التطبيق فارغاً تماماً (0 مجالات و0 أهداف) لتضيف مجالاتك وأهدافك بنفسك وقت ما تحب، أو اضغط (السابق) للتأشير على المجالات التي تناسبك.',
                    'You selected 0 categories — the app will open completely empty so you can build your own categories and goals whenever you like, or tap Back to pick starter categories.',
                  ),
                  style: const TextStyle(fontSize: 13.5, height: 1.6),
                ),
              ),
            ],
          );
        }
        final safeCatIdx =
            _selectedCatIndexForFirstGoal.clamp(0, chosenCats.length - 1);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('لنجرب إضافة أول هدف لك', 'Add Your First Goal (Optional)'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                'مثال بسيط خطوة بخطوة: اختر المجال، اكتب الهدف، وحدد الرقم المطلوب (أو اتركه فارغاً لتضيف أهدافك لاحقاً):',
                'Pick a category, enter a goal title & target number, or leave it blank to add goals later:',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr('1. اختر المجال:', '1. Choose Category:'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(chosenCats.length, (i) {
                final c = chosenCats[i];
                final active = i == safeCatIdx;
                return ChoiceChip(
                  avatar: Icon(c.iconData, size: 16, color: c.color),
                  label: Text(c.displayName),
                  selected: active,
                  onSelected: (_) =>
                      setState(() => _selectedCatIndexForFirstGoal = i),
                );
              }),
            ),
            const SizedBox(height: 16),
            Text(
              tr(
                '2. اكتب اسم الهدف (أو اضغط مثالاً جاهزاً):',
                '2. Goal Title (or tap a quick example):',
              ),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _goalTitleCtrl,
              decoration: InputDecoration(
                hintText: tr(
                  'مثال: قراءة 10 كتب أو المشي أسبوعياً',
                  'e.g., Read 12 books or Weekly workout',
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: Text(
                    tr('قراءة 12 كتاب', 'Read 12 books'),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  onPressed: () => setState(() {
                    _goalTitleCtrl.text = tr('قراءة كتب', 'Read books');
                    _goalTargetCtrl.text = '12';
                    _goalCurrentCtrl.text = '0';
                    _firstGoalIsWeight = false;
                    _firstGoalIsDecimal = false;
                  }),
                ),
                ActionChip(
                  label: Text(
                    tr('الوصول إلى وزن 80.0 كجم', 'Reach 80.0 kg weight'),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  onPressed: () => setState(() {
                    _goalTitleCtrl.text = tr(
                      'الوصول إلى الوزن المثالي',
                      'Reach target weight',
                    );
                    _goalStartWeightCtrl.text = '92.5';
                    _goalCurrentCtrl.text = '92.5';
                    _goalTargetCtrl.text = '80.0';
                    _firstGoalIsWeight = true;
                    _firstGoalIsDecimal = true;
                  }),
                ),
                ActionChip(
                  label: Text(
                    tr('ادخار شهري (12 شهر)', 'Monthly savings (12 mo)'),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  onPressed: () => setState(() {
                    _goalTitleCtrl.text = tr(
                      'ادخار واستثمار شهري',
                      'Monthly savings & investing',
                    );
                    _goalTargetCtrl.text = '12';
                    _goalCurrentCtrl.text = '0';
                    _firstGoalIsWeight = false;
                    _firstGoalIsDecimal = false;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                tr(
                  'هدف إنقاص وزن (يدعم الكيلو والغرام 0.1)',
                  'Weight-loss goal (supports decimals like 0.1 kg)',
                ),
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              value: _firstGoalIsWeight,
              onChanged: (v) => setState(() {
                _firstGoalIsWeight = v;
                if (v) _firstGoalIsDecimal = true;
              }),
            ),
            if (_firstGoalIsWeight) ...[
              TextField(
                controller: _goalStartWeightCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: tr(
                    'الوزن عند البداية (كجم)',
                    'Starting Weight (kg)',
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _goalTargetCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: _firstGoalIsWeight
                          ? tr('الوزن المطلوب', 'Target Weight')
                          : tr('الرقم المطلوب', 'Target Value'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _goalCurrentCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: _firstGoalIsWeight
                          ? tr('الوزن الحالي', 'Current Weight')
                          : tr('اللي واصل له', 'Current Value'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );

      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('إشعار المتابعة الذاتية 🔔', 'Self Check-In Reminder 🔔'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                'سر تحقيق أهداف السنة هو المراجعة المستمرة. حدد متى نذكرك لمتابعة تقدمك (وتقدر تضيف إشعارات مخصصة أكثر لاحقاً):',
                'Consistency is the secret to achieving annual goals. Choose when to receive your check-in reminder:',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      tr(
                        'تفعيل تذكير المراجعة الأسبوعية',
                        'Enable Weekly Review Reminder',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    value: _enableWeeklyReminder,
                    onChanged: (v) =>
                        setState(() => _enableWeeklyReminder = v),
                  ),
                  if (_enableWeeklyReminder) ...[
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        tr('وقت الإشعار', 'Reminder Time'),
                        style: const TextStyle(fontSize: 13.5),
                      ),
                      trailing: OutlinedButton(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: _reminderTime,
                          );
                          if (picked != null) {
                            setState(() => _reminderTime = picked);
                          }
                        },
                        child: Text(
                          '${_reminderTime.hour.toString().padLeft(2, '0')}:${_reminderTime.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr('يوم المراجعة الأسبوعية:', 'Day of the Week:'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: ReminderSchedule.arabicWeekdayNames.keys
                          .map((dayCode) {
                        final selected = _reminderWeekday == dayCode;
                        return ChoiceChip(
                          label: Text(
                            trWeekdayFull(dayCode),
                            style: const TextStyle(fontSize: 12),
                          ),
                          selected: selected,
                          onSelected: (_) =>
                              setState(() => _reminderWeekday = dayCode),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF0D9488).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: const Color(0xFF0D9488).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.backup_outlined, color: Color(0xFF14B8A6)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr(
                        'نصيحة: من تبويب (الإعدادات) يمكنك حفظ نسخة احتياطية على iCloud أو Google Drive أو الواتساب بأي وقت لحماية أهدافك لو تغير جهازك.',
                        'Tip: From Settings you can export a local JSON backup to Google Drive or iCloud anytime so your goals stay safe.',
                      ),
                      style: const TextStyle(fontSize: 12, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
    }
  }
}
