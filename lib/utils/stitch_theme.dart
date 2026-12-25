import 'package:material_ui/material_ui.dart';
import 'app_strings.dart';

/// Google Stitch Design System presets (`DESIGN.md` tokens) for Ahdafi Annual Goals.
class StitchThemeCatalog {
  static const String emerald = 'emerald';
  static const String royal = 'royal';
  static const String warm = 'warm';

  static const List<String> validPresets = [emerald, royal, warm];

  static String normalize(String? raw) {
    if (raw != null && validPresets.contains(raw)) return raw;
    return emerald;
  }

  static List<({
    String id,
    String title,
    String subtitle,
    Color primary,
    Color accent,
  })> get options => [
        (
          id: emerald,
          title: tr('الزمردي التنفيذي (Emerald Bento)', 'Emerald Bento'),
          subtitle: tr(
            'هادئ وعصري بتدرجات الزمرد والبطاقات النقية',
            'Calm & modern emerald tones with crisp cards',
          ),
          primary: const Color(0xFF0D9488),
          accent: const Color(0xFF4F46E5),
        ),
        (
          id: royal,
          title: tr('الكحلي الملكي والذهبي (Royal & Gold)', 'Royal Indigo & Gold'),
          subtitle: tr(
            'طابع فخم بالأزرق الملكي ولمسات العنبر الذهبي',
            'Executive royal indigo paired with warm gold accents',
          ),
          primary: const Color(0xFF4338CA),
          accent: const Color(0xFFD97706),
        ),
        (
          id: warm,
          title: tr('الماتيريال الدافئ الناعم (Warm Minimal)', 'Warm Minimal'),
          subtitle: tr(
            'خلفيات دافئة مريحة للعين مع أزرق سماوي واضح',
            'Soft warm surfaces paired with clear sky blue',
          ),
          primary: const Color(0xFF0284C7),
          accent: const Color(0xFF059669),
        ),
      ];
}

@immutable
class StitchPalette extends ThemeExtension<StitchPalette> {
  final String presetId;
  final bool isDark;
  final Color primary;
  final Color primarySoft;
  final Color accent;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color text;
  final Color muted;
  final Color navBg;

  const StitchPalette({
    required this.presetId,
    required this.isDark,
    required this.primary,
    required this.primarySoft,
    required this.accent,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.text,
    required this.muted,
    required this.navBg,
  });

  factory StitchPalette.resolve({
    required String preset,
    required bool isDark,
  }) {
    final key = StitchThemeCatalog.normalize(preset);
    switch (key) {
      case StitchThemeCatalog.royal:
        final prim = isDark ? const Color(0xFF6366F1) : const Color(0xFF4338CA);
        return StitchPalette(
          presetId: key,
          isDark: isDark,
          primary: prim,
          primarySoft: prim.withValues(alpha: isDark ? 0.18 : 0.12),
          accent: isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706),
          bg: isDark ? const Color(0xFF0B0E1A) : const Color(0xFFF5F6FB),
          surface: isDark ? const Color(0xFF14192D) : const Color(0xFFFFFFFF),
          surfaceAlt:
              isDark ? const Color(0xFF1D2440) : const Color(0xFFECEEF8),
          border: isDark ? const Color(0xFF283154) : const Color(0xFFE0E4F2),
          text: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF111827),
          muted: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
          navBg: isDark ? const Color(0xFF161C33) : const Color(0xFFFFFFFF),
        );

      case StitchThemeCatalog.warm:
        final prim = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
        return StitchPalette(
          presetId: key,
          isDark: isDark,
          primary: prim,
          primarySoft: prim.withValues(alpha: isDark ? 0.18 : 0.12),
          accent: isDark ? const Color(0xFF10B981) : const Color(0xFF059669),
          bg: isDark ? const Color(0xFF121316) : const Color(0xFFFAF8F5),
          surface: isDark ? const Color(0xFF1B1D22) : const Color(0xFFFFFFFF),
          surfaceAlt:
              isDark ? const Color(0xFF24272E) : const Color(0xFFF2EFE9),
          border: isDark ? const Color(0xFF2F333D) : const Color(0xFFE7E2D8),
          text: isDark ? const Color(0xFFF5F5F4) : const Color(0xFF1C1917),
          muted: isDark ? const Color(0xFFA8A29E) : const Color(0xFF78716C),
          navBg: isDark ? const Color(0xFF1E2026) : const Color(0xFFFFFFFF),
        );

      case StitchThemeCatalog.emerald:
      default:
        final prim = isDark ? const Color(0xFF14B8A6) : const Color(0xFF0D9488);
        return StitchPalette(
          presetId: StitchThemeCatalog.emerald,
          isDark: isDark,
          primary: prim,
          primarySoft: prim.withValues(alpha: isDark ? 0.18 : 0.12),
          accent: isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
          bg: isDark ? const Color(0xFF0B1218) : const Color(0xFFF4F7F8),
          surface: isDark ? const Color(0xFF131E27) : const Color(0xFFFFFFFF),
          surfaceAlt:
              isDark ? const Color(0xFF1A2834) : const Color(0xFFEEF3F5),
          border: isDark ? const Color(0xFF233443) : const Color(0xFFE2E8F0),
          text: isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
          muted: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          navBg: isDark ? const Color(0xFF15222C) : const Color(0xFFFFFFFF),
        );
    }
  }

  static StitchPalette of(BuildContext context) {
    final ext = Theme.of(context).extension<StitchPalette>();
    if (ext != null) return ext;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return StitchPalette.resolve(
      preset: StitchThemeCatalog.emerald,
      isDark: dark,
    );
  }

  ThemeData toThemeData() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: isDark ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: primary,
      secondary: accent,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerHighest: surfaceAlt,
      outlineVariant: border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: bg,
      dividerColor: border,
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        actionTextColor: isDark ? primary : const Color(0xFF5EEAD4),
        closeIconColor: Colors.white70,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[this],
    );
  }

  List<BoxShadow> get subtleShadow => isDark
      ? const []
      : [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ];

  @override
  StitchPalette copyWith({
    String? presetId,
    bool? isDark,
    Color? primary,
    Color? primarySoft,
    Color? accent,
    Color? bg,
    Color? surface,
    Color? surfaceAlt,
    Color? border,
    Color? text,
    Color? muted,
    Color? navBg,
  }) {
    return StitchPalette(
      presetId: presetId ?? this.presetId,
      isDark: isDark ?? this.isDark,
      primary: primary ?? this.primary,
      primarySoft: primarySoft ?? this.primarySoft,
      accent: accent ?? this.accent,
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      border: border ?? this.border,
      text: text ?? this.text,
      muted: muted ?? this.muted,
      navBg: navBg ?? this.navBg,
    );
  }

  @override
  StitchPalette lerp(ThemeExtension<StitchPalette>? other, double t) {
    if (other is! StitchPalette) return this;
    return StitchPalette(
      presetId: t < 0.5 ? presetId : other.presetId,
      isDark: t < 0.5 ? isDark : other.isDark,
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t) ?? primarySoft,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      bg: Color.lerp(bg, other.bg, t) ?? bg,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t) ?? surfaceAlt,
      border: Color.lerp(border, other.border, t) ?? border,
      text: Color.lerp(text, other.text, t) ?? text,
      muted: Color.lerp(muted, other.muted, t) ?? muted,
      navBg: Color.lerp(navBg, other.navBg, t) ?? navBg,
    );
  }
}
