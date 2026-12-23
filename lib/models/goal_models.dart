import 'dart:convert';
import 'package:material_ui/material_ui.dart';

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
  String updatedAtIso;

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
    String? updatedAtIso,
  }) : updatedAtIso = updatedAtIso ?? DateTime.now().toIso8601String();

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
        updatedAtIso: updatedAtIso,
      );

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
    final suffix = unit.trim().isEmpty ? '' : ' ${unit.trim()}';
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
        'updatedAtIso': updatedAtIso,
      };

  factory GoalItem.fromJson(Map<String, dynamic> json) {
    return GoalItem(
      id: (json['id'] ?? 'g_${DateTime.now().microsecondsSinceEpoch}').toString(),
      title: (json['title'] ?? 'هدف').toString(),
      current: (json['current'] as num?)?.toDouble() ?? 0.0,
      target: (json['target'] as num?)?.toDouble() ?? 1.0,
      mode: GoalCalcMode.fromJson(json['mode']?.toString()),
      isDecimal: json['isDecimal'] == true,
      unit: (json['unit'] ?? '').toString(),
      startValue: (json['startValue'] as num?)?.toDouble() ??
          (json['startVal'] as num?)?.toDouble() ??
          120.0,
      note: (json['note'] ?? '').toString(),
      updatedAtIso: json['updatedAtIso']?.toString(),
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
          cloned.updatedAtIso = DateTime.now().toIso8601String();
        }
        return cloned;
      }).toList(),
    );
  }

  double categoryPercentage({required bool capAt100}) {
    if (goals.isEmpty) return 0.0;
    final total = goals.fold<double>(
      0.0,
      (sum, g) => sum + g.effectivePercentage(capAt100: capAt100),
    );
    return total / goals.length;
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
    final activeCats = categories.where((c) => c.goals.isNotEmpty).toList();
    if (activeCats.isEmpty) return 0.0;
    final sum = activeCats.fold<double>(
      0.0,
      (acc, c) => acc + c.categoryPercentage(capAt100: capAt100),
    );
    return sum / activeCats.length;
  }

  int get totalGoalsCount =>
      categories.fold<int>(0, (sum, c) => sum + c.goals.length);

  int get completedGoalsCount => categories.fold<int>(
        0,
        (sum, c) =>
            sum + c.goals.where((g) => g.rawPercentage >= 100.0).length,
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

  String get repeatSummaryArabic {
    switch (repeatType) {
      case ReminderRepeatType.daily:
        return 'يومياً';
      case ReminderRepeatType.weeklyDays:
        if (weekdays.isEmpty) return 'أسبوعياً';
        final names = weekdays
            .map((d) => arabicWeekdayNames[d] ?? '')
            .where((s) => s.isNotEmpty)
            .join('، ');
        return 'كل ($names)';
      case ReminderRepeatType.monthly:
        return 'شهرياً يوم $monthDay';
      case ReminderRepeatType.intervalDays:
        return 'كل $intervalDays أيام';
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
      title: (json['title'] ?? 'تذكير متابعة الأهداف').toString(),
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
  bool onboardingCompleted;
  bool capAt100;
  bool biometricLockEnabled;
  String pinCode;
  bool darkMode;
  String? lastBackupAtIso;
  List<YearPlan> years;
  List<ReminderSchedule> reminders;

  AppDatabasePayload({
    this.schemaVersion = 1,
    required this.activeYear,
    this.onboardingCompleted = false,
    this.capAt100 = false,
    this.biometricLockEnabled = false,
    this.pinCode = '',
    this.darkMode = true,
    this.lastBackupAtIso,
    List<YearPlan>? years,
    List<ReminderSchedule>? reminders,
  })  : years = years ?? [],
        reminders = reminders ?? [];

  /// Completely clean empty state for brand-new users (no personal data preloaded!)
  factory AppDatabasePayload.freshForNewUser() {
    final currentYr = DateTime.now().year.toString();
    return AppDatabasePayload(
      schemaVersion: 1,
      activeYear: currentYr,
      onboardingCompleted: false,
      capAt100: false,
      biometricLockEnabled: false,
      pinCode: '',
      darkMode: true,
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

  Map<String, dynamic> toJson() => {
        'app': 'ahdafi_annual_goals',
        'schemaVersion': schemaVersion,
        'exportedAtIso': DateTime.now().toIso8601String(),
        'activeYear': activeYear,
        'onboardingCompleted': onboardingCompleted,
        'capAt100': capAt100,
        'biometricLockEnabled': biometricLockEnabled,
        'pinCode': pinCode,
        'darkMode': darkMode,
        'lastBackupAtIso': lastBackupAtIso,
        'years': years.map((y) => y.toJson()).toList(),
        'reminders': reminders.map((r) => r.toJson()).toList(),
      };

  String toPrettyJsonString() =>
      const JsonEncoder.withIndent('  ').convert(toJson());

  factory AppDatabasePayload.fromJson(Map<String, dynamic> json) {
    final rawYears = json['years'];
    final parsedYears = <YearPlan>[];
    if (rawYears is List) {
      for (final y in rawYears) {
        if (y is Map) {
          parsedYears.add(YearPlan.fromJson(Map<String, dynamic>.from(y)));
        }
      }
    }

    final rawReminders = json['reminders'];
    final parsedReminders = <ReminderSchedule>[];
    if (rawReminders is List) {
      for (final r in rawReminders) {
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

    return AppDatabasePayload(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      activeYear: (json['activeYear'] ?? defaultYr).toString(),
      onboardingCompleted: json['onboardingCompleted'] == true ||
          parsedYears.any((y) => y.categories.isNotEmpty),
      capAt100: json['capAt100'] == true,
      biometricLockEnabled: json['biometricLockEnabled'] == true,
      pinCode: (json['pinCode'] ?? '').toString(),
      darkMode: json['darkMode'] != false,
      lastBackupAtIso: json['lastBackupAtIso']?.toString(),
      years: parsedYears,
      reminders: parsedReminders,
    );
  }
}
