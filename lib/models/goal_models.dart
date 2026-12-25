import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../utils/app_strings.dart';
import '../utils/pin_security.dart';

double _safeFiniteDouble(dynamic raw, double fallback, {double? minVal}) {
  final val = (raw is num)
      ? raw.toDouble()
      : double.tryParse(raw?.toString() ?? '');
  if (val == null || val.isNaN || val.isInfinite) return fallback;
  final clamped = val.clamp(-1e9, 1e9);
  if (minVal != null && clamped < minVal) return minVal;
  return clamped;
}

String _safeBoundedText(dynamic raw, String fallback, int maxLen) {
  final s = (raw?.toString() ?? '').trim();
  if (s.isEmpty) return fallback;
  return s.length <= maxLen ? s : s.substring(0, maxLen);
}

enum GoalCalcMode {
  normal,
  reverse,
  excelReverse;

  String toJson() => name;

  static GoalCalcMode fromJson(String? raw) {
    switch (raw) {
      case 'reverse':
        return GoalCalcMode.reverse;
      case 'excelReverse':
      case 'excel_reverse':
        return GoalCalcMode.excelReverse;
      default:
        return GoalCalcMode.normal;
    }
  }
}

enum ReminderRepeatType {
  daily,
  weeklyDays,
  monthly,
  intervalDays;

  String toJson() => name;

  static ReminderRepeatType fromJson(String? raw) {
    switch (raw) {
      case 'weeklyDays':
      case 'weekly_days':
        return ReminderRepeatType.weeklyDays;
      case 'monthly':
        return ReminderRepeatType.monthly;
      case 'intervalDays':
      case 'interval':
        return ReminderRepeatType.intervalDays;
      default:
        return ReminderRepeatType.daily;
    }
  }
}

class CategoryIconCatalog {
  static const List<CategoryStylePreset> presets = [
    CategoryStylePreset(
      iconKey: 'heart',
      label: 'الصحي',
      icon: Icons.favorite_rounded,
      colorValue: 0xFFF43F5E,
    ),
    CategoryStylePreset(
      iconKey: 'users',
      label: 'الاجتماعي',
      icon: Icons.people_alt_rounded,
      colorValue: 0xFF38BDF8,
    ),
    CategoryStylePreset(
      iconKey: 'wallet',
      label: 'المالي والإستثماري',
      icon: Icons.trending_up_rounded,
      colorValue: 0xFF10B981,
    ),
    CategoryStylePreset(
      iconKey: 'briefcase',
      label: 'الوظيفي',
      icon: Icons.work_rounded,
      colorValue: 0xFF3B82F6,
    ),
    CategoryStylePreset(
      iconKey: 'plane',
      label: 'الترفيهي',
      icon: Icons.flight_takeoff_rounded,
      colorValue: 0xFFF97316,
    ),
    CategoryStylePreset(
      iconKey: 'book',
      label: 'التطويري الشخصي',
      icon: Icons.menu_book_rounded,
      colorValue: 0xFF06B6D4,
    ),
    CategoryStylePreset(
      iconKey: 'crescent',
      label: 'الجانب الشرعي',
      icon: Icons.mosque_rounded,
      colorValue: 0xFFEAB308,
    ),
    CategoryStylePreset(
      iconKey: 'target',
      label: 'أهداف عامة',
      icon: Icons.track_changes_rounded,
      colorValue: 0xFF14B8A6,
    ),
    CategoryStylePreset(
      iconKey: 'home',
      label: 'المنزل والعائلة',
      icon: Icons.home_rounded,
      colorValue: 0xFF84CC16,
    ),
    CategoryStylePreset(
      iconKey: 'star',
      label: 'مشاريع خاصة',
      icon: Icons.star_rounded,
      colorValue: 0xFFEC4899,
    ),
  ];

  static IconData iconFor(String key) {
    for (final p in presets) {
      if (p.iconKey == key) return p.icon;
    }
    return Icons.track_changes_rounded;
  }
}

class CategoryStylePreset {
  final String iconKey;
  final String label;
  final IconData icon;
  final int colorValue;

  const CategoryStylePreset({
    required this.iconKey,
    required this.label,
    required this.icon,
    required this.colorValue,
  });

  Color get color => Color(colorValue);
  String get localizedLabel => trCatName(label);
}

class GoalHistoryEntry {
  String id;
  double value;
  double delta;
  String timestampIso;

  GoalHistoryEntry({
    required this.id,
    required this.value,
    required this.delta,
    String? timestampIso,
  }) : timestampIso = timestampIso ?? DateTime.now().toIso8601String();

  GoalHistoryEntry copy() => GoalHistoryEntry(
        id: id,
        value: value,
        delta: delta,
        timestampIso: timestampIso,
      );

  String get shortDateText {
    final dt = DateTime.tryParse(timestampIso);
    if (dt == null) return '';
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'value': value,
        'delta': delta,
        'timestampIso': timestampIso,
      };

  factory GoalHistoryEntry.fromJson(Map<String, dynamic> json) {
    return GoalHistoryEntry(
      id: (json['id'] ?? 'h_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
      delta: (json['delta'] as num?)?.toDouble() ?? 0.0,
      timestampIso: json['timestampIso']?.toString(),
    );
  }
}

class GoalSubTask {
  String id;
  String title;
  bool done;

  GoalSubTask({
    required this.id,
    required this.title,
    this.done = false,
  });

  GoalSubTask copy() => GoalSubTask(id: id, title: title, done: done);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'done': done,
      };

  factory GoalSubTask.fromJson(Map<String, dynamic> json) {
    return GoalSubTask(
      id: (json['id'] ?? 'st_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      title: (json['title'] ?? '').toString(),
      done: json['done'] == true,
    );
  }
}

class GoalItem {
  String id;
  String title;
  double current;
  double target;
  GoalCalcMode mode;
  bool isDecimal;
  String unit;
  double startValue;
  String note;
  bool isPaused;
  String updatedAtIso;
  List<GoalHistoryEntry> history;
  List<GoalSubTask> checklist;

  GoalItem({
    required this.id,
    required this.title,
    required this.current,
    required this.target,
    this.mode = GoalCalcMode.normal,
    this.isDecimal = false,
    this.unit = '',
    this.startValue = 120.0,
    this.note = '',
    this.isPaused = false,
    String? updatedAtIso,
    List<GoalHistoryEntry>? history,
    List<GoalSubTask>? checklist,
  })  : updatedAtIso = updatedAtIso ?? DateTime.now().toIso8601String(),
        history = history ?? [],
        checklist = checklist ?? [];

  GoalItem copy() => GoalItem(
        id: id,
        title: title,
        current: current,
        target: target,
        mode: mode,
        isDecimal: isDecimal,
        unit: unit,
        startValue: startValue,
        note: note,
        isPaused: isPaused,
        updatedAtIso: updatedAtIso,
        history: history.map((h) => h.copy()).toList(),
        checklist: checklist.map((s) => s.copy()).toList(),
      );

  int get checkedSubTasksCount => checklist.where((s) => s.done).length;

  /// Records a progress/weight update in history, coalescing rapid taps within 90 seconds
  /// and seeding an initial baseline point so the trend chart appears immediately.
  void recordProgressUpdate(double oldVal, double newVal) {
    final diff = ((newVal - oldVal) * 100).round() / 100.0;
    if (diff.abs() < 0.005) return;
    final now = DateTime.now();
    updatedAtIso = now.toIso8601String();

    if (history.isEmpty) {
      final prevTime =
          now.subtract(const Duration(minutes: 5)).toIso8601String();
      history.add(
        GoalHistoryEntry(
          id: 'h_base_${now.microsecondsSinceEpoch}',
          value: oldVal,
          delta: 0.0,
          timestampIso: prevTime,
        ),
      );
      history.add(
        GoalHistoryEntry(
          id: 'h_${now.microsecondsSinceEpoch}',
          value: newVal,
          delta: diff,
          timestampIso: updatedAtIso,
        ),
      );
      return;
    }

    final last = history.last;
    final lastTime = DateTime.tryParse(last.timestampIso);
    if (lastTime != null &&
        now.difference(lastTime).inSeconds.abs() <= 90 &&
        history.length >= 2) {
      last.value = newVal;
      last.delta = ((last.delta + diff) * 100).round() / 100.0;
      last.timestampIso = updatedAtIso;
    } else {
      history.add(
        GoalHistoryEntry(
          id: 'h_${now.microsecondsSinceEpoch}',
          value: newVal,
          delta: diff,
          timestampIso: updatedAtIso,
        ),
      );
      if (history.length > 60) {
        history.removeAt(0);
      }
    }
  }

  /// Toggles a checklist sub-item and automatically increments/decrements normal goal count.
  void toggleSubTask(GoalSubTask sub) {
    sub.done = !sub.done;
    if (mode == GoalCalcMode.normal) {
      final prev = current;
      final step = sub.done ? 1.0 : -1.0;
      final next = (prev + step) < 0 ? 0.0 : (prev + step);
      current = next;
      recordProgressUpdate(prev, next);
    } else {
      updatedAtIso = DateTime.now().toIso8601String();
    }
  }

  /// Smart required monthly/weekly pace calculator for remaining time in [planYear].
  String? smartRequiredPaceArabic(String planYear) {
    if (isPaused || rawPercentage >= 100.0) return null;
    final yr = int.tryParse(planYear) ?? DateTime.now().year;
    final now = DateTime.now();
    if (yr < now.year) return null;

    final int remainingDays = yr > now.year
        ? 365
        : (DateTime(yr, 12, 31)
                    .difference(DateTime(now.year, now.month, now.day))
                    .inDays +
                1)
            .clamp(1, 365);
    final double remainingWeeks = (remainingDays / 7.0).clamp(1.0, 52.14);
    final double remainingMonths = (remainingDays / 30.4375).clamp(0.5, 12.0);

    if (mode == GoalCalcMode.reverse || mode == GoalCalcMode.excelReverse) {
      if (current <= target) return null;
      final toLose = current - target;
      final perMonth = toLose / remainingMonths;
      final perWeek = toLose / remainingWeeks;
      final u = unit.trim().isEmpty ? tr('كجم', 'kg') : trUnit(unit);
      if (AppLang.isEn) {
        return '💡 To reach ${formatValue(target)} $u by end of $yr: -${perMonth.toStringAsFixed(1)} $u/mo (${perWeek.toStringAsFixed(2)}/wk)';
      }
      return '💡 للوصول لـ ${formatValue(target)} $u بنهاية $yr: نزول ${perMonth.toStringAsFixed(1)} $u/شهر (${perWeek.toStringAsFixed(2)}/أسبوع)';
    }

    if (target <= 1 || current >= target) return null;
    final remaining = target - current;
    final uLocalized = trUnit(unit);
    final u = uLocalized.isEmpty ? '' : ' $uLocalized';

    if (remaining >= remainingWeeks * 0.8) {
      final perWeek = remaining / remainingWeeks;
      final rateStr = (perWeek - perWeek.roundToDouble()).abs() < 0.08
          ? '${perWeek.round()}'
          : perWeek.toStringAsFixed(1);
      if (AppLang.isEn) {
        return '💡 To finish by end of $yr: $rateStr$u per week';
      }
      return '💡 لختم الهدف بنهاية $yr: مطلوب $rateStr$u بالأسبوع';
    }

    final perMonth = remaining / remainingMonths;
    if (perMonth >= 0.45) {
      final rateStr = (perMonth - perMonth.roundToDouble()).abs() < 0.08
          ? '${perMonth.round()}'
          : perMonth.toStringAsFixed(1);
      if (AppLang.isEn) {
        return '💡 To finish by end of $yr: $rateStr$u per month';
      }
      return '💡 لختم الهدف بنهاية $yr: مطلوب $rateStr$u بالشهر';
    }

    if (AppLang.isEn) {
      return '💡 Only ${formatValue(remaining)}$u left to complete your $yr goal';
    }
    return '💡 باقي لك ${formatValue(remaining)}$u فقط لختم هدف $yr';
  }

  /// Checks whether an active goal is lagging behind the expected calendar pace for [planYear].
  bool isBehindAnnualPace(String planYear) {
    if (isPaused || rawPercentage >= 100.0) return false;
    final yr = int.tryParse(planYear) ?? DateTime.now().year;
    final now = DateTime.now();
    if (yr < now.year) return true;
    if (yr > now.year) return rawPercentage < 0.0;
    final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays + 1;
    final expectedPct = (dayOfYear / 365.0) * 100.0;
    if (expectedPct >= 10.0 && rawPercentage + 10.0 < expectedPct) {
      return true;
    }
    if (daysSinceUpdate >= 21 && rawPercentage < 85.0) {
      return true;
    }
    return false;
  }

  double get rawPercentage {
    if (mode == GoalCalcMode.excelReverse) {
      if (target == 0) return 0;
      return ((target - current) / target) * 100.0;
    }
    if (mode == GoalCalcMode.reverse) {
      final denom = startValue - target;
      if (denom == 0) return 100.0;
      return ((startValue - current) / denom) * 100.0;
    }
    if (target <= 0) return 0;
    return (current / target) * 100.0;
  }

  double effectivePercentage({required bool capAt100}) {
    final raw = rawPercentage;
    if (capAt100) {
      return raw.clamp(0.0, 100.0);
    }
    return raw;
  }

  int get daysSinceUpdate {
    final parsed = DateTime.tryParse(updatedAtIso);
    if (parsed == null) return 0;
    final diff = DateTime.now().difference(parsed).inDays;
    return diff < 0 ? 0 : diff;
  }

  String formatValue(double val) {
    if (!isDecimal) {
      if (val == val.roundToDouble()) {
        return val.round().toString();
      }
      return val.toStringAsFixed(1);
    }
    final rounded2 = (val * 100).round() / 100.0;
    if ((rounded2 * 10).round() != rounded2 * 10) {
      return rounded2.toStringAsFixed(2);
    }
    return rounded2.toStringAsFixed(1);
  }

  String get progressFractionText {
    final cur = formatValue(current);
    final tgt = formatValue(target);
    final uLocalized = trUnit(unit);
    final suffix = uLocalized.isEmpty ? '' : ' $uLocalized';
    return '$cur / $tgt$suffix';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'current': current,
        'target': target,
        'mode': mode.toJson(),
        'isDecimal': isDecimal,
        'unit': unit,
        'startValue': startValue,
        'note': note,
        'isPaused': isPaused,
        'updatedAtIso': updatedAtIso,
        'history': history.map((h) => h.toJson()).toList(),
        'checklist': checklist.map((s) => s.toJson()).toList(),
      };

  factory GoalItem.fromJson(Map<String, dynamic> json) {
    final parsedHistory = <GoalHistoryEntry>[];
    final rawHist = json['history'];
    if (rawHist is List) {
      for (final h in rawHist.take(60)) {
        if (h is Map) {
          parsedHistory
              .add(GoalHistoryEntry.fromJson(Map<String, dynamic>.from(h)));
        }
      }
    }

    final parsedChecklist = <GoalSubTask>[];
    final rawCheck = json['checklist'];
    if (rawCheck is List) {
      for (final s in rawCheck.take(100)) {
        if (s is Map) {
          parsedChecklist
              .add(GoalSubTask.fromJson(Map<String, dynamic>.from(s)));
        }
      }
    }

    return GoalItem(
      id: _safeBoundedText(
        json['id'],
        'g_${DateTime.now().microsecondsSinceEpoch}',
        80,
      ),
      title: _safeBoundedText(json['title'], tr('هدف', 'Goal'), 200),
      current: _safeFiniteDouble(json['current'], 0.0),
      target: _safeFiniteDouble(json['target'], 1.0, minVal: 0.0001),
      mode: GoalCalcMode.fromJson(json['mode']?.toString()),
      isDecimal: json['isDecimal'] == true,
      unit: _safeBoundedText(json['unit'], '', 30),
      startValue: _safeFiniteDouble(
        json['startValue'] ?? json['startVal'],
        120.0,
      ),
      note: _safeBoundedText(json['note'], '', 1500),
      isPaused: json['isPaused'] == true,
      updatedAtIso: json['updatedAtIso']?.toString(),
      history: parsedHistory,
      checklist: parsedChecklist,
    );
  }
}

class GoalCategory {
  String id;
  String name;
  String iconKey;
  int colorValue;
  List<GoalItem> goals;

  GoalCategory({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.colorValue,
    List<GoalItem>? goals,
  }) : goals = goals ?? [];

  Color get color => Color(colorValue);
  IconData get iconData => CategoryIconCatalog.iconFor(iconKey);
  String get displayName => trCatName(name);

  List<GoalItem> get activeGoals => goals.where((g) => !g.isPaused).toList();

  GoalCategory copy({bool zeroGoalsForNewYear = false}) {
    return GoalCategory(
      id: id,
      name: name,
      iconKey: iconKey,
      colorValue: colorValue,
      goals: goals.map((g) {
        final cloned = g.copy();
        if (zeroGoalsForNewYear) {
          if (cloned.mode == GoalCalcMode.reverse ||
              cloned.mode == GoalCalcMode.excelReverse) {
            cloned.startValue = cloned.current;
          } else {
            cloned.current = 0;
          }
          cloned.isPaused = false;
          cloned.history.clear();
          for (final sub in cloned.checklist) {
            sub.done = false;
          }
          cloned.updatedAtIso = DateTime.now().toIso8601String();
        }
        return cloned;
      }).toList(),
    );
  }

  double categoryPercentage({required bool capAt100}) {
    final active = activeGoals;
    if (active.isEmpty) return 0.0;
    final total = active.fold<double>(
      0.0,
      (sum, g) => sum + g.effectivePercentage(capAt100: capAt100),
    );
    return total / active.length;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'iconKey': iconKey,
        'colorValue': colorValue,
        'goals': goals.map((g) => g.toJson()).toList(),
      };

  factory GoalCategory.fromJson(Map<String, dynamic> json) {
    int parsedColor = 0xFF10B981;
    final rawColor = json['colorValue'] ?? json['color'];
    if (rawColor is int) {
      parsedColor = rawColor;
    } else if (rawColor is String) {
      final cleaned = rawColor.replaceFirst('#', '');
      if (cleaned.length == 6) {
        parsedColor = int.tryParse('FF$cleaned', radix: 16) ?? 0xFF10B981;
      } else if (cleaned.length == 8) {
        parsedColor = int.tryParse(cleaned, radix: 16) ?? 0xFF10B981;
      }
    }

    final rawGoals = json['goals'];
    final parsedGoals = <GoalItem>[];
    if (rawGoals is List) {
      for (final item in rawGoals) {
        if (item is Map) {
          parsedGoals.add(GoalItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    return GoalCategory(
      id: (json['id'] ?? 'cat_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      name: (json['name'] ?? 'مجال').toString(),
      iconKey: (json['iconKey'] ?? 'target').toString(),
      colorValue: parsedColor,
      goals: parsedGoals,
    );
  }
}

class YearPlan {
  String year;
  List<GoalCategory> categories;

  YearPlan({
    required this.year,
    List<GoalCategory>? categories,
  }) : categories = categories ?? [];

  double annualPercentage({required bool capAt100}) {
    final activeCats =
        categories.where((c) => c.activeGoals.isNotEmpty).toList();
    if (activeCats.isEmpty) return 0.0;
    final sum = activeCats.fold<double>(
      0.0,
      (acc, c) => acc + c.categoryPercentage(capAt100: capAt100),
    );
    return sum / activeCats.length;
  }

  int get totalGoalsCount =>
      categories.fold<int>(0, (sum, c) => sum + c.goals.length);

  int get activeGoalsCount =>
      categories.fold<int>(0, (sum, c) => sum + c.activeGoals.length);

  int get pausedGoalsCount => categories.fold<int>(
        0,
        (sum, c) => sum + c.goals.where((g) => g.isPaused).length,
      );

  int get completedGoalsCount => categories.fold<int>(
        0,
        (sum, c) =>
            sum + c.activeGoals.where((g) => g.rawPercentage >= 100.0).length,
      );

  Map<String, dynamic> toJson() => {
        'year': year,
        'categories': categories.map((c) => c.toJson()).toList(),
      };

  factory YearPlan.fromJson(Map<String, dynamic> json) {
    final rawCats = json['categories'];
    final parsedCats = <GoalCategory>[];
    if (rawCats is List) {
      for (final c in rawCats) {
        if (c is Map) {
          parsedCats.add(GoalCategory.fromJson(Map<String, dynamic>.from(c)));
        }
      }
    }
    return YearPlan(
      year: (json['year'] ?? DateTime.now().year.toString()).toString(),
      categories: parsedCats,
    );
  }
}

class ReminderSchedule {
  String id;
  String title;
  String? linkedCategoryId;
  String? linkedGoalId;
  int hour;
  int minute;
  ReminderRepeatType repeatType;
  List<int> weekdays; // 1 = Monday .. 7 = Sunday (DateTime.monday..sunday)
  int monthDay; // 1..31
  int intervalDays;
  bool enabled;

  ReminderSchedule({
    required this.id,
    required this.title,
    this.linkedCategoryId,
    this.linkedGoalId,
    this.hour = 20,
    this.minute = 30,
    this.repeatType = ReminderRepeatType.weeklyDays,
    List<int>? weekdays,
    this.monthDay = 25,
    this.intervalDays = 3,
    this.enabled = true,
  }) : weekdays = weekdays ?? [DateTime.friday];

  String get formattedTime {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static const Map<int, String> arabicWeekdayNames = {
    DateTime.saturday: 'السبت',
    DateTime.sunday: 'الأحد',
    DateTime.monday: 'الاثنين',
    DateTime.tuesday: 'الثلاثاء',
    DateTime.wednesday: 'الأربعاء',
    DateTime.thursday: 'الخميس',
    DateTime.friday: 'الجمعة',
  };

  String get displayTitle => trReminderTitle(title);

  String get repeatSummaryArabic {
    switch (repeatType) {
      case ReminderRepeatType.daily:
        return tr('يومياً', 'Daily');
      case ReminderRepeatType.weeklyDays:
        if (weekdays.isEmpty) return tr('أسبوعياً', 'Weekly');
        final names = weekdays
            .map((d) => AppLang.isEn
                ? trWeekdayShort(d)
                : (arabicWeekdayNames[d] ?? ''))
            .where((s) => s.isNotEmpty)
            .join(AppLang.isEn ? ', ' : '، ');
        return AppLang.isEn ? 'Every ($names)' : 'كل ($names)';
      case ReminderRepeatType.monthly:
        return AppLang.isEn
            ? 'Monthly on day $monthDay'
            : 'شهرياً يوم $monthDay';
      case ReminderRepeatType.intervalDays:
        return AppLang.isEn
            ? 'Every $intervalDays days'
            : 'كل $intervalDays أيام';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'linkedCategoryId': linkedCategoryId,
        'linkedGoalId': linkedGoalId,
        'hour': hour,
        'minute': minute,
        'repeatType': repeatType.toJson(),
        'weekdays': weekdays,
        'monthDay': monthDay,
        'intervalDays': intervalDays,
        'enabled': enabled,
      };

  factory ReminderSchedule.fromJson(Map<String, dynamic> json) {
    final rawDays = json['weekdays'];
    final days = <int>[];
    if (rawDays is List) {
      for (final d in rawDays) {
        if (d is num && d >= 1 && d <= 7) {
          days.add(d.toInt());
        }
      }
    }
    return ReminderSchedule(
      id: (json['id'] ?? 'rem_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      title: (json['title'] ?? tr('تذكير متابعة الأهداف', 'Goals Follow-up Reminder')).toString(),
      linkedCategoryId: json['linkedCategoryId']?.toString(),
      linkedGoalId: json['linkedGoalId']?.toString(),
      hour: (json['hour'] as num?)?.toInt() ?? 20,
      minute: (json['minute'] as num?)?.toInt() ?? 30,
      repeatType: ReminderRepeatType.fromJson(json['repeatType']?.toString()),
      weekdays: days.isEmpty ? [DateTime.friday] : days,
      monthDay: ((json['monthDay'] as num?)?.toInt() ?? 25).clamp(1, 31),
      intervalDays:
          ((json['intervalDays'] as num?)?.toInt() ?? 3).clamp(1, 365),
      enabled: json['enabled'] != false,
    );
  }
}

class AppDatabasePayload {
  int schemaVersion;
  String activeYear;
  String languageCode;
  bool onboardingCompleted;
  bool capAt100;
  bool biometricLockEnabled;
  bool preventScreenshots;
  String pinHash;
  String pinSalt;
  bool darkMode;
  String themePreset;
  String? lastBackupAtIso;
  List<YearPlan> years;
  List<ReminderSchedule> reminders;

  AppDatabasePayload({
    this.schemaVersion = 2,
    required this.activeYear,
    this.languageCode = 'ar',
    this.onboardingCompleted = false,
    this.capAt100 = false,
    this.biometricLockEnabled = false,
    this.preventScreenshots = false,
    this.pinHash = '',
    this.pinSalt = '',
    this.darkMode = false,
    this.themePreset = 'emerald',
    this.lastBackupAtIso,
    List<YearPlan>? years,
    List<ReminderSchedule>? reminders,
  })  : years = years ?? [],
        reminders = reminders ?? [];

  bool get hasPinConfigured => pinHash.isNotEmpty && pinSalt.isNotEmpty;

  /// Hashes and stores a new PIN using salted PBKDF2-HMAC-SHA256 (never storing plaintext).
  void setPin(String rawPin) {
    final salt = PinSecurityHelper.generateSaltHex();
    pinSalt = salt;
    pinHash = PinSecurityHelper.hashPin(rawPin, salt);
  }

  /// Verifies a candidate PIN against the stored one-way PBKDF2 hash in constant time.
  bool verifyPin(String candidatePin) {
    if (!hasPinConfigured) return false;
    return PinSecurityHelper.verifyPin(
      candidatePin: candidatePin,
      expectedHashHex: pinHash,
      saltHex: pinSalt,
    );
  }

  /// Completely clean empty state for brand-new users (no personal data preloaded!)
  factory AppDatabasePayload.freshForNewUser() {
    final currentYr = DateTime.now().year.toString();
    return AppDatabasePayload(
      schemaVersion: 2,
      activeYear: currentYr,
      languageCode: AppLang.code,
      onboardingCompleted: false,
      capAt100: false,
      biometricLockEnabled: false,
      preventScreenshots: false,
      pinHash: '',
      pinSalt: '',
      darkMode: false,
      themePreset: 'emerald',
      lastBackupAtIso: null,
      years: [YearPlan(year: currentYr, categories: [])],
      reminders: [],
    );
  }

  YearPlan get currentYearPlan {
    for (final y in years) {
      if (y.year == activeYear) return y;
    }
    if (years.isNotEmpty) {
      activeYear = years.first.year;
      return years.first;
    }
    final created = YearPlan(year: activeYear, categories: []);
    years.add(created);
    return created;
  }

  /// External backups (`includeLocalAuthSecrets = false`) NEVER expose PIN hashes, salts, or lock secrets.
  Map<String, dynamic> toJson({bool includeLocalAuthSecrets = false}) {
    final map = <String, dynamic>{
      'app': 'ahdafi_annual_goals',
      'schemaVersion': schemaVersion,
      'exportedAtIso': DateTime.now().toIso8601String(),
      'activeYear': activeYear,
      'languageCode': languageCode,
      'onboardingCompleted': onboardingCompleted,
      'capAt100': capAt100,
      'biometricLockEnabled':
          includeLocalAuthSecrets ? biometricLockEnabled : false,
      'preventScreenshots': preventScreenshots,
      'darkMode': darkMode,
      'themePreset': themePreset,
      'lastBackupAtIso': lastBackupAtIso,
      'years': years.map((y) => y.toJson()).toList(),
      'reminders': reminders.map((r) => r.toJson()).toList(),
    };
    if (includeLocalAuthSecrets && hasPinConfigured) {
      map['pinHash'] = pinHash;
      map['pinSalt'] = pinSalt;
    }
    return map;
  }

  String toPrettyJsonString() => const JsonEncoder.withIndent('  ')
      .convert(toJson(includeLocalAuthSecrets: false));

  factory AppDatabasePayload.fromJson(Map<String, dynamic> json) {
    final rawYears = json['years'];
    final parsedYears = <YearPlan>[];
    if (rawYears is List) {
      for (final y in rawYears.take(50)) {
        if (y is Map) {
          parsedYears.add(YearPlan.fromJson(Map<String, dynamic>.from(y)));
        }
      }
    }

    final rawReminders = json['reminders'];
    final parsedReminders = <ReminderSchedule>[];
    if (rawReminders is List) {
      for (final r in rawReminders.take(100)) {
        if (r is Map) {
          parsedReminders
              .add(ReminderSchedule.fromJson(Map<String, dynamic>.from(r)));
        }
      }
    }

    final defaultYr = parsedYears.isNotEmpty
        ? parsedYears.first.year
        : DateTime.now().year.toString();

    if (parsedYears.isEmpty) {
      parsedYears.add(YearPlan(year: defaultYr, categories: []));
    }

    String resolvedHash = _safeBoundedText(json['pinHash'], '', 128);
    String resolvedSalt = _safeBoundedText(json['pinSalt'], '', 64);

    // One-time transparent migration from legacy plaintext pinCode -> PBKDF2 hash
    final legacyPin = (json['pinCode']?.toString() ?? '').trim();
    if (resolvedHash.isEmpty &&
        legacyPin.isNotEmpty &&
        PinSecurityHelper.isValidPinFormat(legacyPin)) {
      resolvedSalt = PinSecurityHelper.generateSaltHex();
      resolvedHash = PinSecurityHelper.hashPin(legacyPin, resolvedSalt);
    }

    final lockRequested = json['biometricLockEnabled'] == true;
    final rawPreset = _safeBoundedText(json['themePreset'], 'emerald', 24);
    final validPreset = const {'emerald', 'royal', 'warm'}.contains(rawPreset)
        ? rawPreset
        : 'emerald';
    final rawLang =
        _safeBoundedText(json['languageCode'], 'ar', 8).toLowerCase();
    final validLang = rawLang == 'en' ? 'en' : 'ar';

    return AppDatabasePayload(
      schemaVersion: 2,
      activeYear: _safeBoundedText(json['activeYear'], defaultYr, 12),
      languageCode: validLang,
      onboardingCompleted: json['onboardingCompleted'] == true ||
          parsedYears.any((y) => y.categories.isNotEmpty),
      capAt100: json['capAt100'] == true,
      biometricLockEnabled:
          lockRequested && resolvedHash.isNotEmpty && resolvedSalt.isNotEmpty,
      preventScreenshots: json['preventScreenshots'] == true,
      pinHash: resolvedHash,
      pinSalt: resolvedSalt,
      darkMode: json['darkMode'] is bool ? (json['darkMode'] as bool) : false,
      themePreset: validPreset,
      lastBackupAtIso: json['lastBackupAtIso']?.toString(),
      years: parsedYears,
      reminders: parsedReminders,
    );
  }
}
