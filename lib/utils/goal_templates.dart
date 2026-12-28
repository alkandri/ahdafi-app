import '../models/goal_models.dart';
import 'app_strings.dart';

class GoalPresetTemplate {
  final String emoji;
  final String titleAr;
  final String titleEn;
  final double target;
  final String unitAr;
  final String unitEn;
  final bool isReverse;
  final bool isDecimal;
  final double startValue;
  final List<String> subTasksAr;
  final List<String> subTasksEn;

  const GoalPresetTemplate({
    required this.emoji,
    required this.titleAr,
    required this.titleEn,
    required this.target,
    this.unitAr = '',
    this.unitEn = '',
    this.isReverse = false,
    this.isDecimal = false,
    this.startValue = 95.0,
    this.subTasksAr = const [],
    this.subTasksEn = const [],
  });

  String get localizedTitle => tr(titleAr, titleEn);
  String get localizedUnit => tr(unitAr, unitEn);
  List<String> get localizedSubTasks => AppLang.isEn ? subTasksEn : subTasksAr;

  String get chipLabel {
    final tgtStr =
        isDecimal ? target.toStringAsFixed(1) : target.round().toString();
    final u = localizedUnit;
    final suffix = u.isEmpty ? tgtStr : '$tgtStr $u';
    return '$emoji $localizedTitle ($suffix)';
  }
}

class GoalTemplatesCatalog {
  static const Map<String, List<GoalPresetTemplate>> _byIconKey = {
    'heart': [
      GoalPresetTemplate(
        emoji: '⚖️',
        titleAr: 'الوصول للوزن المثالي',
        titleEn: 'Reach Target Weight',
        target: 80.0,
        startValue: 92.0,
        unitAr: 'كجم',
        unitEn: 'kg',
        isReverse: true,
        isDecimal: true,
      ),
      GoalPresetTemplate(
        emoji: '🏋️',
        titleAr: 'الالتزام بالنادي والرياضة',
        titleEn: 'Gym & Workout Sessions',
        target: 150,
        unitAr: 'يوم',
        unitEn: 'days',
      ),
      GoalPresetTemplate(
        emoji: '🩺',
        titleAr: 'الفحص الطبي والتحاليل السنوية',
        titleEn: 'Annual Health Checkup & Labs',
        target: 2,
        unitAr: 'مرة',
        unitEn: 'times',
        subTasksAr: ['فحص النصف الأول من السنة', 'فحص نهاية السنة'],
        subTasksEn: ['Mid-year checkup', 'Year-end checkup'],
      ),
    ],
    'users': [
      GoalPresetTemplate(
        emoji: '👨‍👩‍👧‍👦',
        titleAr: 'صلة الرحم وزيارات العائلة',
        titleEn: 'Weekly Family Visits',
        target: 52,
        unitAr: 'مرة',
        unitEn: 'times',
      ),
      GoalPresetTemplate(
        emoji: '☕',
        titleAr: 'لقاء الأصدقاء المقربين',
        titleEn: 'Catch-up with Close Friends',
        target: 24,
        unitAr: 'مرة',
        unitEn: 'times',
      ),
      GoalPresetTemplate(
        emoji: '🎁',
        titleAr: 'مبادرات جميلة للعائلة',
        titleEn: 'Special Family Outings',
        target: 12,
        unitAr: 'مرة',
        unitEn: 'times',
      ),
    ],
    'wallet': [
      GoalPresetTemplate(
        emoji: '💰',
        titleAr: 'الادخار الشهري المنتظم',
        titleEn: 'Consistent Monthly Savings',
        target: 12,
        unitAr: 'شهر',
        unitEn: 'months',
      ),
      GoalPresetTemplate(
        emoji: '📈',
        titleAr: 'تنمية المحفظة الاستثمارية',
        titleEn: 'Grow Investment Portfolio',
        target: 5000,
        unitAr: 'د.ك',
        unitEn: 'KWD',
      ),
      GoalPresetTemplate(
        emoji: '🛡️',
        titleAr: 'استكمال صندوق الطوارئ',
        titleEn: 'Build Emergency Fund',
        target: 3000,
        unitAr: 'د.ك',
        unitEn: 'KWD',
      ),
    ],
    'briefcase': [
      GoalPresetTemplate(
        emoji: '🎓',
        titleAr: 'شهادات ودورات احترافية',
        titleEn: 'Professional Certifications',
        target: 3,
        subTasksAr: ['الدورة الأولى', 'الدورة الثانية', 'الدورة الثالثة'],
        subTasksEn: ['Course 1', 'Course 2', 'Course 3'],
      ),
      GoalPresetTemplate(
        emoji: '🚀',
        titleAr: 'إنجاز مشاريع نوعية بالعمل',
        titleEn: 'Deliver Key Work Projects',
        target: 4,
      ),
      GoalPresetTemplate(
        emoji: '🤝',
        titleAr: 'بناء علاقات مهنية جديدة',
        titleEn: 'Professional Networking',
        target: 12,
        unitAr: 'مرة',
        unitEn: 'times',
      ),
    ],
    'plane': [
      GoalPresetTemplate(
        emoji: '✈️',
        titleAr: 'سفرات وإجازات السنة',
        titleEn: 'Annual Trips & Vacations',
        target: 2,
        subTasksAr: ['سفرة الصيف', 'سفرة الشتاء'],
        subTasksEn: ['Summer Trip', 'Winter Trip'],
      ),
      GoalPresetTemplate(
        emoji: '🏕️',
        titleAr: 'تجارب وأنشطة ترفيهية جديدة',
        titleEn: 'New Weekend Experiences',
        target: 12,
        unitAr: 'مرة',
        unitEn: 'times',
      ),
    ],
    'book': [
      GoalPresetTemplate(
        emoji: '📚',
        titleAr: 'قراءة كتب خلال السنة',
        titleEn: 'Read Books This Year',
        target: 12,
        unitAr: 'كتاب',
        unitEn: 'books',
      ),
      GoalPresetTemplate(
        emoji: '🧠',
        titleAr: 'ساعات تعلم مهارة أو لغة',
        titleEn: 'Skill or Language Study',
        target: 100,
        unitAr: 'ساعة',
        unitEn: 'hrs',
      ),
      GoalPresetTemplate(
        emoji: '🎧',
        titleAr: 'ملخصات وبودكاست مفيد',
        titleEn: 'Educational Podcasts',
        target: 24,
      ),
    ],
    'mosque': [
      GoalPresetTemplate(
        emoji: '📖',
        titleAr: 'ختم القرآن الكريم',
        titleEn: 'Complete Quran Recitation',
        target: 4,
        unitAr: 'مرة',
        unitEn: 'times',
      ),
      GoalPresetTemplate(
        emoji: '🌙',
        titleAr: 'صيام التطوع والأيام البيض',
        titleEn: 'Voluntary Fasting Days',
        target: 36,
        unitAr: 'يوم',
        unitEn: 'days',
      ),
      GoalPresetTemplate(
        emoji: '🤲',
        titleAr: 'صدقة شهرية مستمرة',
        titleEn: 'Monthly Charity',
        target: 12,
        unitAr: 'شهر',
        unitEn: 'months',
      ),
    ],
    'home': [
      GoalPresetTemplate(
        emoji: '🏡',
        titleAr: 'تطوير وتنظيم المنزل',
        titleEn: 'Home Upgrades & Decluttering',
        target: 4,
      ),
      GoalPresetTemplate(
        emoji: '👨‍👩‍👧',
        titleAr: 'أيام عائلية بدون شاشات',
        titleEn: 'Screen-Free Family Days',
        target: 24,
        unitAr: 'يوم',
        unitEn: 'days',
      ),
    ],
    'rocket': [
      GoalPresetTemplate(
        emoji: '💡',
        titleAr: 'إطلاق مشروع أو منتج خاص',
        titleEn: 'Launch Side Project',
        target: 3,
        subTasksAr: ['التخطيط والتصميم', 'التنفيذ والتجربة', 'الإطلاق الفعلي'],
        subTasksEn: ['Plan & Design', 'Build & Test', 'Official Launch'],
      ),
      GoalPresetTemplate(
        emoji: '⏱️',
        titleAr: 'ساعات عمل على مشروعي الخاص',
        titleEn: 'Deep Work on Side Project',
        target: 120,
        unitAr: 'ساعة',
        unitEn: 'hrs',
      ),
    ],
    'volunteer': [
      GoalPresetTemplate(
        emoji: '🌱',
        titleAr: 'مبادرات عطاء وتطوع',
        titleEn: 'Volunteering & Giving Back',
        target: 6,
        unitAr: 'مرة',
        unitEn: 'times',
      ),
      GoalPresetTemplate(
        emoji: '🤝',
        titleAr: 'مساعدة أو إرشاد الآخرين',
        titleEn: 'Mentoring & Helping Others',
        target: 12,
        unitAr: 'مرة',
        unitEn: 'times',
      ),
    ],
  };

  static const List<GoalPresetTemplate> _generalFallback = [
    GoalPresetTemplate(
      emoji: '🎯',
      titleAr: 'إنجاز عادة شهرية طوال السنة',
      titleEn: 'Monthly Habit All Year',
      target: 12,
      unitAr: 'شهر',
      unitEn: 'months',
    ),
    GoalPresetTemplate(
      emoji: '📚',
      titleAr: 'قراءة 12 كتاب',
      titleEn: 'Read 12 Books',
      target: 12,
      unitAr: 'كتاب',
      unitEn: 'books',
    ),
    GoalPresetTemplate(
      emoji: '🏋️',
      titleAr: 'التزام أسبوعي مستمر',
      titleEn: 'Weekly Consistency Goal',
      target: 52,
      unitAr: 'مرة',
      unitEn: 'times',
    ),
  ];

  static List<GoalPresetTemplate> templatesForCategory(GoalCategory category) {
    return _byIconKey[category.iconKey] ?? _generalFallback;
  }
}
