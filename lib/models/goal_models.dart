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
  String note;

  GoalHistoryEntry({
    required this.id,
    required this.value,
    required this.delta,
    String? timestampIso,
    this.note = '',
  }) : timestampIso = timestampIso ?? DateTime.now().toIso8601String();

  GoalHistoryEntry copy() => GoalHistoryEntry(
        id: id,
        value: value,
        delta: delta,
        timestampIso: timestampIso,
        note: note,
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
        if (note.trim().isNotEmpty) 'note': note.trim(),
      };

  factory GoalHistoryEntry.fromJson(Map<String, dynamic> json) {
    return GoalHistoryEntry(
      id: (json['id'] ?? 'h_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
      delta: (json['delta'] as num?)?.toDouble() ?? 0.0,
      timestampIso: json['timestampIso']?.toString(),
      note: _safeBoundedText(json['note'], '', 140),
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

  /// Records a progress/weight update in history (with optional journal [note]),
  /// coalescing rapid taps within 90 seconds unless distinct notes were entered.
  void recordProgressUpdate(double oldVal, double newVal, {String note = ''}) {
    final diff = ((newVal - oldVal) * 100).round() / 100.0;
    final cleanNote = _safeBoundedText(note, '', 140);
    if (diff.abs() < 0.005 && cleanNote.isEmpty) return;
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
          note: cleanNote,
        ),
      );
      return;
    }

    final last = history.last;
    final lastTime = DateTime.tryParse(last.timestampIso);
    final distinctBothNotes =
        last.note.isNotEmpty && cleanNote.isNotEmpty && last.note != cleanNote;
    if (!distinctBothNotes &&
        lastTime != null &&
        now.difference(lastTime).inSeconds.abs() <= 90 &&
        history.length >= 2) {
      last.value = newVal;
      last.delta = ((last.delta + diff) * 100).round() / 100.0;
      last.timestampIso = updatedAtIso;
      if (cleanNote.isNotEmpty) {
        last.note = cleanNote;
      }
    } else {
      history.add(
        GoalHistoryEntry(
          id: 'h_${now.microsecondsSinceEpoch}',
          value: newVal,
          delta: diff,
          timestampIso: updatedAtIso,
          note: cleanNote,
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

  /// Smart required monthly/weekly pace & monthly checkpoint calculator for [planYear].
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
    final int checkpointMonth = yr > now.year ? 1 : now.month.clamp(1, 12);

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

    // Monthly milestone checkpoint (e.g. end of Jan or end of current month)
    String checkpointSuffixAr = '';
    String checkpointSuffixEn = '';
    if (target >= 4) {
      final rawMonthGoal = (target * checkpointMonth) / 12.0;
      final monthGoalStr = isDecimal
          ? rawMonthGoal.toStringAsFixed(1)
          : rawMonthGoal.ceil().clamp(1, target.round()).toString();
      if (yr > now.year) {
        checkpointSuffixAr = ' • محطة يناير: $monthGoalStr$u';
        checkpointSuffixEn = ' • Jan target: $monthGoalStr$u';
      } else if (checkpointMonth < 12) {
        checkpointSuffixAr = ' • محطة الشهر: $monthGoalStr$u';
        checkpointSuffixEn = ' • Month target: $monthGoalStr$u';
      }
    }

    if (remaining >= remainingWeeks * 0.8) {
      final perWeek = remaining / remainingWeeks;
      final rateStr = (perWeek - perWeek.roundToDouble()).abs() < 0.08
          ? '${perWeek.round()}'
          : perWeek.toStringAsFixed(1);
      if (AppLang.isEn) {
        return '💡 Pace for $yr: $rateStr$u/wk$checkpointSuffixEn';
      }
      return '💡 لختم $yr: $rateStr$u بالأسبوع$checkpointSuffixAr';
    }

    final perMonth = remaining / remainingMonths;
    if (perMonth >= 0.45) {
      final rateStr = (perMonth - perMonth.roundToDouble()).abs() < 0.08
          ? '${perMonth.round()}'
          : perMonth.toStringAsFixed(1);
      if (AppLang.isEn) {
        return '💡 Pace for $yr: $rateStr$u/mo$checkpointSuffixEn';
      }
      return '💡 لختم $yr: $rateStr$u بالشهر$checkpointSuffixAr';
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

  String formatMaskedValue(double val, {bool hideNumbers = false}) {
    if (!hideNumbers) return formatValue(val);
    return isDecimal ? '••.•' : '••••';
  }

  String get progressFractionText {
    final cur = formatValue(current);
    final tgt = formatValue(target);
    final uLocalized = trUnit(unit);
    final suffix = uLocalized.isEmpty ? '' : ' $uLocalized';
    return '$cur / $tgt$suffix';
  }

  String progressFractionDisplayText({bool hideNumbers = false}) {
    if (!hideNumbers) return progressFractionText;
    final mask = isDecimal ? '••.•' : '••••';
    final uLocalized = trUnit(unit);
    final suffix = uLocalized.isEmpty ? '' : ' $uLocalized';
    return '$mask / $mask$suffix';
  }

  String? smartRequiredPaceDisplay(
    String planYear, {
    bool hideNumbers = false,
  }) {
    final base = smartRequiredPaceArabic(planYear);
    if (base == null) return null;
    if (!hideNumbers) return base;
    return tr(
      '💡 الأرقام التفصيلية مخفية لخصوصيتك',
      '💡 Detailed numbers hidden for privacy',
    );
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

enum TimeBalanceStatus {
  notStarted,
  ended,
  ahead,
  onTrack,
  behind,
}

class YearTimeBalance {
  final TimeBalanceStatus status;
  final double elapsedYearPct;
  final double annualPct;
  final double deltaPct;
  final String year;

  const YearTimeBalance({
    required this.status,
    required this.elapsedYearPct,
    required this.annualPct,
    required this.deltaPct,
    required this.year,
  });

  String get shortBadgeText {
    final elapsed = elapsedYearPct.round();
    final diff = deltaPct.round();
    switch (status) {
      case TimeBalanceStatus.notStarted:
        return tr('⏳ خطة سنة $year جاهزة', '⏳ $year Plan Ready');
      case TimeBalanceStatus.ended:
        return tr('🏁 ختام سنة $year', '🏁 $year Completed');
      case TimeBalanceStatus.ahead:
        return tr(
          '🚀 متقدم +$diff% عن وقت السنة (مرّ $elapsed%)',
          '🚀 Ahead +$diff% vs year ($elapsed% elapsed)',
        );
      case TimeBalanceStatus.onTrack:
        return tr(
          '✨ متوازن مع وقت السنة (مرّ $elapsed%)',
          '✨ On track with year ($elapsed% elapsed)',
        );
      case TimeBalanceStatus.behind:
        return tr(
          '⏱️ مرّ $elapsed% من السنة (متأخر ${diff.abs()}%)',
          '⏱️ $elapsed% of year elapsed (${diff.abs()}% behind)',
        );
    }
  }

  String get detailedSummaryText {
    final elapsed = elapsedYearPct.toStringAsFixed(0);
    final actual = annualPct.toStringAsFixed(1);
    final diff = deltaPct.abs().round();
    switch (status) {
      case TimeBalanceStatus.notStarted:
        return tr(
          'سنة $year لم تبدأ بعد • نسبة الإنجاز المبكر $actual%',
          'Year $year has not started yet • Early progress $actual%',
        );
      case TimeBalanceStatus.ended:
        return tr(
          'انتهت سنة $year (100% من الوقت) • إنجازك النهائي $actual%',
          'Year $year has ended (100% elapsed) • Final achievement $actual%',
        );
      case TimeBalanceStatus.ahead:
        return tr(
          'مرّ $elapsed% من أيام السنة وإنجازك $actual% — متقدم بـ +$diff% 🚀',
          '$elapsed% of year elapsed vs $actual% achieved — ahead by +$diff% 🚀',
        );
      case TimeBalanceStatus.onTrack:
        return tr(
          'مرّ $elapsed% من أيام السنة وإنجازك $actual% — خطتك متوازنة تماماً ✨',
          '$elapsed% of year elapsed vs $actual% achieved — right on track ✨',
        );
      case TimeBalanceStatus.behind:
        return tr(
          'مرّ $elapsed% من أيام السنة وإنجازك $actual% — متأخر بـ $diff% عن الوقت ⏱️',
          '$elapsed% of year elapsed vs $actual% achieved — $diff% behind schedule ⏱️',
        );
    }
  }
}

class YearPlan {
  String year;
  String customMotto;
  bool mottoDisabled;
  List<GoalCategory> categories;

  YearPlan({
    required this.year,
    this.customMotto = '',
    this.mottoDisabled = false,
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

  YearTimeBalance computeTimeBalance({
    required bool capAt100,
    DateTime? referenceDate,
  }) {
    final now = referenceDate ?? DateTime.now();
    final yr = int.tryParse(year.trim()) ?? now.year;
    final actual = annualPercentage(capAt100: capAt100);

    if (now.year < yr) {
      return YearTimeBalance(
        status: TimeBalanceStatus.notStarted,
        elapsedYearPct: 0.0,
        annualPct: actual,
        deltaPct: actual,
        year: year,
      );
    }
    if (now.year > yr) {
      return YearTimeBalance(
        status: TimeBalanceStatus.ended,
        elapsedYearPct: 100.0,
        annualPct: actual,
        deltaPct: actual - 100.0,
        year: year,
      );
    }

    final startOfYear = DateTime(yr, 1, 1);
    final startOfNextYear = DateTime(yr + 1, 1, 1);
    final totalDays = startOfNextYear.difference(startOfYear).inDays.clamp(365, 366);
    final dayOfYear = (DateTime(now.year, now.month, now.day)
                .difference(startOfYear)
                .inDays +
            1)
        .clamp(1, totalDays);
    final elapsed = ((dayOfYear / totalDays) * 100.0).clamp(0.0, 100.0);
    final delta = actual - elapsed;

    final TimeBalanceStatus status;
    if (delta >= 3.0) {
      status = TimeBalanceStatus.ahead;
    } else if (delta >= -5.0) {
      status = TimeBalanceStatus.onTrack;
    } else {
      status = TimeBalanceStatus.behind;
    }

    return YearTimeBalance(
      status: status,
      elapsedYearPct: elapsed,
      annualPct: actual,
      deltaPct: delta,
      year: year,
    );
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

  static int _mondayWeekIndex(DateTime dt) {
    final anchorMonday = DateTime.utc(2020, 1, 6);
    final dayUtc = DateTime.utc(dt.year, dt.month, dt.day);
    return dayUtc.difference(anchorMonday).inDays ~/ 7;
  }

  /// Computes consecutive weekly check-in streak (🔥) strictly for this [YearPlan],
  /// preventing previous years' updates from appearing inside an unstarted 0% year.
  int computeWeeklyStreak({DateTime? now}) {
    final activeWeeks = <int>{};
    for (final c in categories) {
      for (final g in c.goals) {
        for (final h in g.history) {
          if (h.delta.abs() < 0.005 && h.note.isEmpty && g.rawPercentage <= 0) {
            continue;
          }
          final dt = DateTime.tryParse(h.timestampIso);
          if (dt != null) {
            activeWeeks.add(_mondayWeekIndex(dt));
          }
        }
        final hasProgress = (g.mode == GoalCalcMode.normal && g.current > 0) ||
            (g.mode != GoalCalcMode.normal && g.current != g.startValue) ||
            g.checklist.any((s) => s.done);
        if (hasProgress) {
          final u = DateTime.tryParse(g.updatedAtIso);
          if (u != null) {
            activeWeeks.add(_mondayWeekIndex(u));
          }
        }
      }
    }

    if (activeWeeks.isEmpty) return 0;
    final currentWeek = _mondayWeekIndex(now ?? DateTime.now());
    int cursor;
    if (activeWeeks.contains(currentWeek)) {
      cursor = currentWeek;
    } else if (activeWeeks.contains(currentWeek - 1)) {
      cursor = currentWeek - 1;
    } else {
      return 0;
    }

    int streak = 0;
    while (activeWeeks.contains(cursor)) {
      streak++;
      cursor--;
    }
    return streak;
  }

  Map<String, dynamic> toJson() => {
        'year': year,
        'customMotto': customMotto,
        'mottoDisabled': mottoDisabled,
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
      customMotto: _safeBoundedText(json['customMotto'], '', 180),
      mottoDisabled: json['mottoDisabled'] == true,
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
  bool privacyHideNumbers;
  String pinHash;
  String pinSalt;
  bool darkMode;
  String themePreset;
  String? lastBackupAtIso;
  String? backupReminderSnoozedUntilIso;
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
    this.privacyHideNumbers = false,
    this.pinHash = '',
    this.pinSalt = '',
    this.darkMode = false,
    this.themePreset = 'emerald',
    this.lastBackupAtIso,
    this.backupReminderSnoozedUntilIso,
    List<YearPlan>? years,
    List<ReminderSchedule>? reminders,
  })  : years = years ?? [],
        reminders = reminders ?? [];

  bool get hasPinConfigured => pinHash.isNotEmpty && pinSalt.isNotEmpty;

  int get totalGoalsAcrossAllYears =>
      years.fold<int>(0, (sum, y) => sum + y.totalGoalsCount);

  void markBackupSaved({DateTime? now}) {
    final ts = (now ?? DateTime.now()).toIso8601String();
    lastBackupAtIso = ts;
    backupReminderSnoozedUntilIso = null;
  }

  void snoozeBackupReminder7Days({DateTime? now}) {
    final ref = now ?? DateTime.now();
    backupReminderSnoozedUntilIso =
        ref.add(const Duration(days: 7)).toIso8601String();
  }

  int? daysSinceLastBackup({DateTime? now}) {
    if (lastBackupAtIso == null || lastBackupAtIso!.isEmpty) return null;
    final dt = DateTime.tryParse(lastBackupAtIso!);
    if (dt == null) return null;
    final diff = (now ?? DateTime.now()).difference(dt).inDays;
    return diff < 0 ? 0 : diff;
  }

  /// Returns true when the user has goals and 30+ days have elapsed without an external backup (unless snoozed).
  bool shouldShowMonthlyBackupReminder({DateTime? now}) {
    if (totalGoalsAcrossAllYears == 0) return false;
    final ref = now ?? DateTime.now();

    if (backupReminderSnoozedUntilIso != null &&
        backupReminderSnoozedUntilIso!.isNotEmpty) {
      final snoozedUntil = DateTime.tryParse(backupReminderSnoozedUntilIso!);
      if (snoozedUntil != null && ref.isBefore(snoozedUntil)) {
        return false;
      }
    }

    final daysSince = daysSinceLastBackup(now: ref);
    if (daysSince != null) {
      return daysSince >= 30;
    }

    // Never backed up yet: check if oldest goal activity is >= 30 days old
    DateTime? earliestActivity;
    for (final y in years) {
      for (final c in y.categories) {
        for (final g in c.goals) {
          final u = DateTime.tryParse(g.updatedAtIso);
          if (u != null &&
              (earliestActivity == null || u.isBefore(earliestActivity))) {
            earliestActivity = u;
          }
          for (final h in g.history) {
            final hd = DateTime.tryParse(h.timestampIso);
            if (hd != null &&
                (earliestActivity == null || hd.isBefore(earliestActivity))) {
              earliestActivity = hd;
            }
          }
        }
      }
    }
    if (earliestActivity == null) return false;
    return ref.difference(earliestActivity).inDays >= 30;
  }

  /// Computes consecutive weekly check-in streak (🔥) for the active [currentYearPlan].
  int computeWeeklyStreak({DateTime? now}) =>
      currentYearPlan.computeWeeklyStreak(now: now);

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
      privacyHideNumbers: false,
      pinHash: '',
      pinSalt: '',
      darkMode: false,
      themePreset: 'emerald',
      lastBackupAtIso: null,
      backupReminderSnoozedUntilIso: null,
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
      'privacyHideNumbers': privacyHideNumbers,
      'darkMode': darkMode,
      'themePreset': themePreset,
      'lastBackupAtIso': lastBackupAtIso,
      'backupReminderSnoozedUntilIso': backupReminderSnoozedUntilIso,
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
      privacyHideNumbers: json['privacyHideNumbers'] == true,
      pinHash: resolvedHash,
      pinSalt: resolvedSalt,
      darkMode: json['darkMode'] is bool ? (json['darkMode'] as bool) : false,
      themePreset: validPreset,
      lastBackupAtIso: json['lastBackupAtIso']?.toString(),
      backupReminderSnoozedUntilIso:
          json['backupReminderSnoozedUntilIso']?.toString(),
      years: parsedYears,
      reminders: parsedReminders,
    );
  }
}
