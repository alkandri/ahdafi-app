import '../models/goal_models.dart';
import 'app_strings.dart';

enum _MottoTheme {
  health,
  finance,
  spiritual,
  growth,
  career,
  social,
  leisure,
}

/// Generates personalized, inspiring annual mottos in Arabic or English
/// by analyzing the user's actual categories and goals, while supporting
/// user customization or complete hiding.
class SmartMottoGenerator {
  /// Returns the effective motto to display on Home, Year Wrapped, and PDF.
  /// Returns `''` if the user disabled the motto, or if there are no goals yet
  /// and the user has not entered a custom motto.
  static String resolveActiveMotto(YearPlan plan) {
    if (plan.mottoDisabled) return '';
    final custom = plan.customMotto.trim();
    if (custom.isNotEmpty) return custom;
    if (plan.totalGoalsCount == 0) return '';
    return suggestPrimaryMotto(plan);
  }

  /// True when the motto currently shown is auto-generated rather than user-typed.
  static bool isUsingAutoMotto(YearPlan plan) {
    return !plan.mottoDisabled &&
        plan.customMotto.trim().isEmpty &&
        plan.totalGoalsCount > 0;
  }

  /// Analyzes the user's goals and categories to suggest the best fitting motto.
  static String suggestPrimaryMotto(YearPlan plan) {
    final ranked = _rankThemes(plan);
    final hasWeight = _hasWeightGoal(plan);

    if (ranked.length >= 2) {
      final pair = _pairMotto(
        ranked[0],
        ranked[1],
        hasWeight: hasWeight,
      );
      if (pair != null) return pair;
    }

    if (ranked.isNotEmpty) {
      return _singleThemeMotto(ranked.first, hasWeight: hasWeight);
    }

    return tr(
      'عام التوازن الشامل والإنجاز المتدرج بثبات',
      'A Year of Balanced Living & Steady Achievement',
    );
  }

  /// Returns 4 distinct, goal-aware suggestions for the motto editor sheet.
  static List<String> generateSuggestions(YearPlan plan) {
    final results = <String>[];
    void addUnique(String s) {
      final trimmed = s.trim();
      if (trimmed.isNotEmpty && !results.contains(trimmed)) {
        results.add(trimmed);
      }
    }

    final ranked = _rankThemes(plan);
    final hasWeight = _hasWeightGoal(plan);

    // 1. Primary tailored suggestion
    addUnique(suggestPrimaryMotto(plan));

    // 2. Secondary pair or top theme focus
    if (ranked.isNotEmpty) {
      addUnique(_singleThemeMotto(ranked.first, hasWeight: hasWeight));
    }
    if (ranked.length >= 2) {
      addUnique(_singleThemeMotto(ranked[1], hasWeight: hasWeight));
    }
    if (ranked.length >= 3) {
      final altPair = _pairMotto(
        ranked[0],
        ranked[2],
        hasWeight: hasWeight,
      );
      if (altPair != null) addUnique(altPair);
    }

    // 3. Universal high-clarity fallbacks so there are always 4 rich options
    final fallbacks = <String>[
      tr(
        'قليلٌ دائم بعزيمة خيرٌ من كثيرٍ منقطع',
        'Small Daily Steps Build Extraordinary Years',
      ),
      tr(
        'عام التوازن الشامل والتركيز على ما يصنع الأثر',
        'A Year of Mindful Balance & Meaningful Impact',
      ),
      tr(
        'انضباطٌ هادئ اليوم.. وحصادٌ نفخر به آخر العام',
        'Quiet Discipline Today, Proud Harvest Tomorrow',
      ),
      tr(
        'كل هدفٍ يُقاس بوضوح يقترب من التحقق',
        'What Gets Measured Mindfully Gets Achieved',
      ),
    ];

    for (final fb in fallbacks) {
      if (results.length >= 4) break;
      addUnique(fb);
    }

    return results.take(4).toList();
  }

  static bool _hasWeightGoal(YearPlan plan) {
    for (final c in plan.categories) {
      for (final g in c.goals) {
        if (g.isPaused) continue;
        if (g.mode == GoalCalcMode.reverse ||
            g.mode == GoalCalcMode.excelReverse) {
          return true;
        }
        final t = '${g.title} ${g.unit}'.toLowerCase();
        if (t.contains('وزن') ||
            t.contains('كجم') ||
            t.contains('weight') ||
            t.contains('kg')) {
          return true;
        }
      }
    }
    return false;
  }

  static List<_MottoTheme> _rankThemes(YearPlan plan) {
    final scores = <_MottoTheme, double>{};

    void addScore(_MottoTheme theme, double pts) {
      scores[theme] = (scores[theme] ?? 0) + pts;
    }

    for (final cat in plan.categories) {
      final activeGoals = cat.activeGoals;
      final baseCatWeight = activeGoals.isNotEmpty
          ? (3.0 + activeGoals.length * 2.0)
          : (cat.goals.isNotEmpty ? 1.5 : 0.6);

      final catTheme = _detectThemeFromCategory(cat);
      if (catTheme != null) {
        addScore(catTheme, baseCatWeight);
      }

      for (final g in activeGoals) {
        final goalTheme = _detectThemeFromText('${g.title} ${g.unit}');
        if (goalTheme != null) {
          addScore(goalTheme, 2.5);
        }
      }
    }

    final entries = scores.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.map((e) => e.key).toList();
  }

  static _MottoTheme? _detectThemeFromCategory(GoalCategory cat) {
    switch (cat.iconKey) {
      case 'heart':
        return _MottoTheme.health;
      case 'wallet':
        return _MottoTheme.finance;
      case 'crescent':
        return _MottoTheme.spiritual;
      case 'book':
        return _MottoTheme.growth;
      case 'briefcase':
      case 'star':
        return _MottoTheme.career;
      case 'users':
      case 'home':
        return _MottoTheme.social;
      case 'plane':
        return _MottoTheme.leisure;
    }
    return _detectThemeFromText(cat.name);
  }

  static _MottoTheme? _detectThemeFromText(String raw) {
    final s = raw.toLowerCase();
    if (s.contains('صح') ||
        s.contains('وزن') ||
        s.contains('نادي') ||
        s.contains('رياض') ||
        s.contains('مشي') ||
        s.contains('كجم') ||
        s.contains('health') ||
        s.contains('weight') ||
        s.contains('gym') ||
        s.contains('fit') ||
        s.contains('run')) {
      return _MottoTheme.health;
    }
    if (s.contains('مال') ||
        s.contains('استثمار') ||
        s.contains('ادخار') ||
        s.contains('توفير') ||
        s.contains('سهم') ||
        s.contains('محفظ') ||
        s.contains('د.ك') ||
        s.contains('financ') ||
        s.contains('invest') ||
        s.contains('sav') ||
        s.contains('money')) {
      return _MottoTheme.finance;
    }
    if (s.contains('شرع') ||
        s.contains('دين') ||
        s.contains('قرآن') ||
        s.contains('ختم') ||
        s.contains('حفظ') ||
        s.contains('صلا') ||
        s.contains('صدق') ||
        s.contains('quran') ||
        s.contains('spirit') ||
        s.contains('faith') ||
        s.contains('pray')) {
      return _MottoTheme.spiritual;
    }
    if (s.contains('تطوير') ||
        s.contains('كتاب') ||
        s.contains('كتب') ||
        s.contains('قراء') ||
        s.contains('دور') ||
        s.contains('تعلم') ||
        s.contains('لغ') ||
        s.contains('book') ||
        s.contains('read') ||
        s.contains('learn') ||
        s.contains('course') ||
        s.contains('growth')) {
      return _MottoTheme.growth;
    }
    if (s.contains('وظيف') ||
        s.contains('عمل') ||
        s.contains('مهن') ||
        s.contains('مشروع') ||
        s.contains('career') ||
        s.contains('work') ||
        s.contains('project') ||
        s.contains('business')) {
      return _MottoTheme.career;
    }
    if (s.contains('اجتماع') ||
        s.contains('عائل') ||
        s.contains('أهل') ||
        s.contains('منزل') ||
        s.contains('زيار') ||
        s.contains('family') ||
        s.contains('social') ||
        s.contains('home')) {
      return _MottoTheme.social;
    }
    if (s.contains('ترفيه') ||
        s.contains('سفر') ||
        s.contains('رحل') ||
        s.contains('travel') ||
        s.contains('trip') ||
        s.contains('leisure')) {
      return _MottoTheme.leisure;
    }
    return null;
  }

  static String _singleThemeMotto(_MottoTheme theme, {required bool hasWeight}) {
    switch (theme) {
      case _MottoTheme.health:
        return hasWeight
            ? tr(
                'سنة الرشاقة الصحية والنشاط المستدام',
                'A Year of Healthy Fitness & Lasting Vitality',
              )
            : tr(
                'صحتي أولويتي.. طاقة متجددة وعادات يومية راسخة',
                'Health First — Renewed Energy & Strong Daily Habits',
              );
      case _MottoTheme.finance:
        return tr(
          'عام الوعي المالي وبناء الاستثمار الذكي',
          'A Year of Smart Investing & Financial Growth',
        );
      case _MottoTheme.spiritual:
        return tr(
          'عام السكينة الروحية والبركة في الوقت والعمل',
          'A Year of Spiritual Serenity & Blessed Purpose',
        );
      case _MottoTheme.growth:
        return tr(
          'عقلٌ يتجدد بالمعرفة.. وتطورٌ لا يتوقف',
          'Continuous Learning & Daily Personal Mastery',
        );
      case _MottoTheme.career:
        return tr(
          'سنة التميز المهني وصناعة الإنجاز الفارق',
          'A Year of Career Excellence & High-Impact Work',
        );
      case _MottoTheme.social:
        return tr(
          'عام دفء العلاقات وأثر المحبة مع العائلة والأحباب',
          'A Year of Deeper Family Bonds & Meaningful Connections',
        );
      case _MottoTheme.leisure:
        return tr(
          'توازنٌ جميل بين الجد وتجديد طاقة الحياة',
          'Work Hard, Recharge Mindfully, Live Fully',
        );
    }
  }

  static String? _pairMotto(
    _MottoTheme a,
    _MottoTheme b, {
    required bool hasWeight,
  }) {
    final set = {a, b};
    if (set.containsAll({_MottoTheme.health, _MottoTheme.finance})) {
      return hasWeight
          ? tr(
              'سنة الرشاقة الصحية والنمو المالي الذكي',
              'A Year of Healthy Fitness & Smart Financial Growth',
            )
          : tr(
              'عام العافية الجسدية والحرية المالية المتوازنة',
              'A Year of Physical Vitality & Financial Balance',
            );
    }
    if (set.containsAll({_MottoTheme.health, _MottoTheme.spiritual})) {
      return tr(
        'عام السكينة الروحية والعافية الجسدية',
        'A Year of Spiritual Peace & Healthy Vitality',
      );
    }
    if (set.containsAll({_MottoTheme.health, _MottoTheme.growth})) {
      return tr(
        'جسدٌ أكثر صحة ونشاطاً.. وعقلٌ يزداد معرفةً كل يوم',
        'A Stronger, Healthier Body & A Sharper Mind',
      );
    }
    if (set.containsAll({_MottoTheme.finance, _MottoTheme.career})) {
      return tr(
        'سنة التميز المهني وبناء الحرية المالية',
        'A Year of Career Excellence & Financial Freedom',
      );
    }
    if (set.containsAll({_MottoTheme.spiritual, _MottoTheme.growth})) {
      return tr(
        'عام صفاء الروح واتساع المعرفة والتطوير',
        'A Year of Spiritual Clarity & Continuous Growth',
      );
    }
    if (set.containsAll({_MottoTheme.spiritual, _MottoTheme.finance})) {
      return tr(
        'سنة البركة الروحية والنمو المالي المتزن',
        'A Year of Mindful Purpose & Financial Stewardship',
      );
    }
    if (set.containsAll({_MottoTheme.growth, _MottoTheme.career})) {
      return tr(
        'عام صقل المهارات والتقدم المهني الواثق',
        'A Year of Mastering Skills & Career Advancement',
      );
    }
    if (set.contains(_MottoTheme.social) &&
        (set.contains(_MottoTheme.health) ||
            set.contains(_MottoTheme.spiritual))) {
      return tr(
        'سنة التوازن بين دفء العائلة والعافية والسكينة',
        'A Year Balancing Family Warmth, Health & Inner Peace',
      );
    }
    if (set.contains(_MottoTheme.social) &&
        set.contains(_MottoTheme.finance)) {
      return tr(
        'عام الاستقرار الأسري وبناء المستقبل المالي',
        'A Year of Family Harmony & Financial Security',
      );
    }
    return null;
  }
}
