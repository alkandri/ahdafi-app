import 'package:material_ui/material_ui.dart';

/// Global reactive language state ('ar' or 'en') chosen by the user and persisted locally.
class AppLang {
  static String code = 'ar';

  static bool get isEn => code == 'en';
  static bool get isAr => code != 'en';

  static Locale get locale => Locale(isEn ? 'en' : 'ar');

  static TextDirection get textDirection =>
      isEn ? TextDirection.ltr : TextDirection.rtl;

  static void setCode(String? raw) {
    code = (raw?.trim().toLowerCase() == 'en') ? 'en' : 'ar';
  }
}

/// Concise inline bilingual translator (Arabic / English).
String tr(String ar, String en) => AppLang.isEn ? en : ar;

const Map<String, String> _arToEnCategories = {
  'الصحي': 'Health & Fitness',
  'الصحي والرياضي': 'Health & Fitness',
  'الاجتماعي': 'Family & Social',
  'العائلي والإجتماعي': 'Family & Social',
  'العائلي والاجتماعي': 'Family & Social',
  'المالي والإستثماري': 'Finance & Investing',
  'المالي والاستثماري': 'Finance & Investing',
  'المالي': 'Finance & Investing',
  'الوظيفي': 'Career & Work',
  'العلمي والعملي': 'Career & Learning',
  'الترفيهي': 'Travel & Leisure',
  'الترفيهي والسفر': 'Travel & Leisure',
  'التطويري الشخصي': 'Personal Growth',
  'الجانب الشرعي': 'Spiritual & Faith',
  'الديني': 'Spiritual & Faith',
  'أهداف عامة': 'General Goals',
  'المنزل والعائلة': 'Home & Family',
  'مشاريع خاصة': 'Side Projects',
  'العطاء والمبادرات': 'Giving & Impact',
  'مجال': 'Category',
};

const Map<String, String> _enToArCategories = {
  'Health & Fitness': 'الصحي',
  'Family & Social': 'الاجتماعي',
  'Finance & Investing': 'المالي والإستثماري',
  'Career & Work': 'الوظيفي',
  'Career & Learning': 'العلمي والعملي',
  'Travel & Leisure': 'الترفيهي',
  'Personal Growth': 'التطويري الشخصي',
  'Spiritual & Faith': 'الجانب الشرعي',
  'General Goals': 'أهداف عامة',
  'Home & Family': 'المنزل والعائلة',
  'Side Projects': 'مشاريع خاصة',
  'Giving & Impact': 'العطاء والمبادرات',
  'Category': 'مجال',
};

/// Translates built-in category names dynamically while preserving custom user-typed names.
String trCatName(String raw) {
  final trimmed = raw.trim();
  if (AppLang.isEn) {
    return _arToEnCategories[trimmed] ?? raw;
  }
  return _enToArCategories[trimmed] ?? raw;
}

const Map<String, String> _arToEnUnits = {
  'كجم': 'kg',
  'كيلو': 'kg',
  'كتاب': 'books',
  'كتب': 'books',
  'ساعة': 'hrs',
  'ساعات': 'hrs',
  'يوم': 'days',
  'أيام': 'days',
  'شهر': 'months',
  'أشهر': 'months',
  'مرة': 'times',
  'مرات': 'times',
  'د.ك': 'KWD',
};

const Map<String, String> _enToArUnits = {
  'kg': 'كجم',
  'books': 'كتاب',
  'hrs': 'ساعة',
  'days': 'يوم',
  'months': 'شهر',
  'times': 'مرة',
  'KWD': 'د.ك',
};

/// Translates common built-in units dynamically while preserving custom user units.
String trUnit(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (AppLang.isEn) {
    return _arToEnUnits[trimmed] ?? trimmed;
  }
  return _enToArUnits[trimmed] ?? trimmed;
}

/// Translates default reminder titles dynamically while keeping custom titles intact.
String trReminderTitle(String raw) {
  final trimmed = raw.trim();
  if (AppLang.isEn) {
    if (trimmed == 'مراجعة أهدافي الأسبوعية') return 'Weekly Goals Review';
    if (trimmed == 'تذكير متابعة الأهداف') return 'Goals Follow-up Reminder';
    return raw;
  } else {
    if (trimmed == 'Weekly Goals Review') return 'مراجعة أهدافي الأسبوعية';
    if (trimmed == 'Goals Follow-up Reminder') return 'تذكير متابعة الأهداف';
    return raw;
  }
}

String trWeekdayFull(int weekday) {
  switch (weekday) {
    case DateTime.saturday:
      return tr('السبت', 'Saturday');
    case DateTime.sunday:
      return tr('الأحد', 'Sunday');
    case DateTime.monday:
      return tr('الاثنين', 'Monday');
    case DateTime.tuesday:
      return tr('الثلاثاء', 'Tuesday');
    case DateTime.wednesday:
      return tr('الأربعاء', 'Wednesday');
    case DateTime.thursday:
      return tr('الخميس', 'Thursday');
    case DateTime.friday:
      return tr('الجمعة', 'Friday');
    default:
      return '';
  }
}

String trWeekdayShort(int weekday) {
  switch (weekday) {
    case DateTime.saturday:
      return tr('سبت', 'Sat');
    case DateTime.sunday:
      return tr('أحد', 'Sun');
    case DateTime.monday:
      return tr('اثنين', 'Mon');
    case DateTime.tuesday:
      return tr('ثلاثاء', 'Tue');
    case DateTime.wednesday:
      return tr('أربعاء', 'Wed');
    case DateTime.thursday:
      return tr('خميس', 'Thu');
    case DateTime.friday:
      return tr('جمعة', 'Fri');
    default:
      return '';
  }
}
