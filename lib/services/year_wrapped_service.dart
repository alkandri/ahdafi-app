import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/goal_models.dart';
import '../utils/app_snackbar.dart';
import '../utils/app_strings.dart';
import '../utils/smart_motto_generator.dart';
import '../utils/stitch_theme.dart';

enum WrappedCardStyle {
  emeraldNight,
  royalMidnight,
  goldenObsidian,
}

class YearWrappedService {
  static const int _cardW = 1080;
  static const int _cardH = 1350;

  /// Generates a crisp 1080x1350 PNG image summarizing the user's annual progress.
  /// When [hidePrivateGoalDetails] is true (default), NO personal goal titles or raw numbers
  /// (weights, money, notes) are drawn—only overall %, category bars, and goal counts.
  static Future<Uint8List> buildWrappedPngBytes({
    required AppDatabasePayload db,
    bool hidePrivateGoalDetails = true,
    WrappedCardStyle style = WrappedCardStyle.emeraldNight,
    DateTime? referenceDate,
  }) async {
    final plan = db.currentYearPlan;
    final isEn = AppLang.isEn;
    final cap = db.capAt100;
    final annualPct = plan.annualPercentage(capAt100: cap);
    final timeBalance = plan.computeTimeBalance(
      capAt100: cap,
      referenceDate: referenceDate,
    );
    final streakWeeks = db.computeWeeklyStreak(now: referenceDate);
    final activeMotto = SmartMottoGenerator.resolveActiveMotto(plan);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, _cardW.toDouble(), _cardH.toDouble()),
    );

    final w = _cardW.toDouble();
    final h = _cardH.toDouble();

    final (Color bgTop, Color bgBottom, Color accent, Color cardSurface) =
        switch (style) {
      WrappedCardStyle.emeraldNight => (
          const Color(0xFF071A1C),
          const Color(0xFF0B1320),
          const Color(0xFF14B8A6),
          const Color(0xFF11232B),
        ),
      WrappedCardStyle.royalMidnight => (
          const Color(0xFF0A1228),
          const Color(0xFF090D1A),
          const Color(0xFF60A5FA),
          const Color(0xFF131E38),
        ),
      WrappedCardStyle.goldenObsidian => (
          const Color(0xFF17130D),
          const Color(0xFF0E0D0C),
          const Color(0xFFF59E0B),
          const Color(0xFF231D14),
        ),
    };

    // 1. Rich Gradient Background
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w, h),
          [bgTop, bgBottom],
        ),
    );

    // Decorative ambient glow circles
    canvas.drawCircle(
      Offset(isEn ? w - 160 : 160, 190),
      250,
      Paint()..color = accent.withValues(alpha: 0.09),
    );
    canvas.drawCircle(
      Offset(isEn ? 150 : w - 150, h - 180),
      270,
      Paint()..color = accent.withValues(alpha: 0.06),
    );

    const side = 64.0;
    final contentW = w - side * 2;
    double y = 58.0;

    // 2. Top Brand Pill + Privacy Badge
    final pillText = isEn
        ? '🎯 AHDAFI • ${plan.year} WRAPPED'
        : '🎯 أهدافي السنوية • حصاد ${plan.year}';
    _drawAlignedText(
      canvas,
      text: pillText,
      isEn: isEn,
      side: side,
      w: w,
      topY: y,
      maxWidth: contentW,
      fontSize: 22,
      fontWeight: FontWeight.w900,
      color: accent,
    );
    y += 40;

    _drawAlignedText(
      canvas,
      text: isEn
          ? 'My Annual Achievement Summary'
          : 'ملخص إنجازي السنوي وتقدم مجالاتي',
      isEn: isEn,
      side: side,
      w: w,
      topY: y,
      maxWidth: contentW,
      fontSize: 36,
      fontWeight: FontWeight.w900,
      color: Colors.white,
    );
    y += 56;

    if (activeMotto.isNotEmpty) {
      final mottoRRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(side, y, contentW, 54),
        const Radius.circular(18),
      );
      canvas.drawRRect(
        mottoRRect,
        Paint()..color = accent.withValues(alpha: 0.14),
      );
      canvas.drawRRect(
        mottoRRect,
        Paint()
          ..color = accent.withValues(alpha: 0.36)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      _drawAlignedText(
        canvas,
        text: '❝ $activeMotto ❞',
        isEn: isEn,
        side: side + 20,
        w: w,
        topY: y + 13,
        maxWidth: contentW - 40,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      );
      y += 72;
    }

    // 3. Hero Card: Donut Ring + 3 KPI Tiles
    const heroH = 310.0;
    final heroRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(side, y, contentW, heroH),
      const Radius.circular(36),
    );
    canvas.drawRRect(heroRRect, Paint()..color = cardSurface);
    canvas.drawRRect(
      heroRRect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    final donutCenter = Offset(
      isEn ? (side + 170) : (w - side - 170),
      y + heroH / 2,
    );
    _drawWrappedDonut(
      canvas,
      center: donutCenter,
      radius: 104,
      strokeWidth: 26,
      plan: plan,
      annualPct: annualPct,
      capAt100: cap,
      accent: accent,
      isEn: isEn,
    );

    // KPI Column on opposite side of Donut
    final kpiLeft = isEn ? (side + 332) : (side + 34);
    final kpiWidth = contentW - 366;
    final completedGoals = plan.completedGoalsCount;
    final activeGoals = plan.activeGoalsCount;

    final paceLabel = switch (timeBalance.status) {
      TimeBalanceStatus.ahead => isEn
          ? 'Ahead +${timeBalance.deltaPct.round()}% 🚀'
          : 'متقدم +${timeBalance.deltaPct.round()}% 🚀',
      TimeBalanceStatus.onTrack =>
        isEn ? 'Right on Track ✨' : 'متوازن مع الوقت ✨',
      TimeBalanceStatus.behind => isEn
          ? '${timeBalance.elapsedYearPct.round()}% Year Elapsed ⏱️'
          : 'مرّ ${timeBalance.elapsedYearPct.round()}% من السنة ⏱️',
      TimeBalanceStatus.notStarted =>
        isEn ? 'Early Kickoff 🌱' : 'انطلاقة مبكرة 🌱',
      TimeBalanceStatus.ended => isEn ? 'Year Completed 🏁' : 'ختام السنة 🏁',
    };

    final kpis = <(String title, String value, Color valColor)>[
      (
        isEn ? 'Completed Goals' : 'الأهداف المكتملة',
        isEn
            ? '$completedGoals / $activeGoals done'
            : '$completedGoals من $activeGoals مكتمل',
        const Color(0xFF34D399),
      ),
      (
        isEn ? 'Consistency Streak' : 'سلسلة الالتزام الأسبوعي',
        streakWeeks > 0
            ? (isEn ? '🔥 $streakWeeks weeks' : '🔥 $streakWeeks أسابيع متتالية')
            : (isEn ? '🌱 Active Plan' : '🌱 خطة نشطة'),
        const Color(0xFFFBBF24),
      ),
      (
        isEn ? 'Time Balance' : 'التوازن مع وقت السنة',
        paceLabel,
        accent,
      ),
    ];

    double ky = y + 28;
    for (final item in kpis) {
      final tileRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(kpiLeft, ky, kpiWidth, 76),
        const Radius.circular(20),
      );
      canvas.drawRRect(
        tileRect,
        Paint()..color = Colors.white.withValues(alpha: 0.05),
      );
      _drawBoxText(
        canvas,
        text: item.$1,
        boxLeft: kpiLeft + 18,
        boxRight: kpiLeft + kpiWidth - 18,
        topY: ky + 11,
        isEn: isEn,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF94A3B8),
      );
      _drawBoxText(
        canvas,
        text: item.$2,
        boxLeft: kpiLeft + 18,
        boxRight: kpiLeft + kpiWidth - 18,
        topY: ky + 37,
        isEn: isEn,
        fontSize: 21,
        fontWeight: FontWeight.w900,
        color: item.$3,
      );
      ky += 88;
    }

    y += heroH + 30;

    // 4. Categories Breakdown Card
    final sortedCats = [...plan.categories]..sort(
        (a, b) => b
            .categoryPercentage(capAt100: cap)
            .compareTo(a.categoryPercentage(capAt100: cap)),
      );
    final maxCatRows = activeMotto.isNotEmpty
        ? (hidePrivateGoalDetails ? 7 : 5)
        : (hidePrivateGoalDetails ? 8 : 6);
    final shownCats = sortedCats.take(maxCatRows).toList();
    final catCardH = shownCats.isEmpty
        ? 140.0
        : (82.0 + shownCats.length * 64.0);

    final catRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(side, y, contentW, catCardH),
      const Radius.circular(34),
    );
    canvas.drawRRect(catRRect, Paint()..color = cardSurface);
    canvas.drawRRect(
      catRRect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.09)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    _drawAlignedText(
      canvas,
      text: isEn ? 'Life Categories Progress' : 'نسب إنجاز مجالات الحياة',
      isEn: isEn,
      side: side + 28,
      w: w,
      topY: y + 22,
      maxWidth: contentW - 56,
      fontSize: 23,
      fontWeight: FontWeight.w900,
      color: Colors.white,
    );

    if (shownCats.isEmpty) {
      _drawAlignedText(
        canvas,
        text: isEn
            ? 'Add categories & goals to generate your chart'
            : 'أضف مجالاتك وأهدافك ليظهر توزيع حصاد السنة',
        isEn: isEn,
        side: side + 28,
        w: w,
        topY: y + 76,
        maxWidth: contentW - 56,
        fontSize: 19,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF94A3B8),
      );
    } else {
      double cy = y + 76;
      for (final cat in shownCats) {
        final pct = cat.categoryPercentage(capAt100: cap);
        final ratio = (pct / 100.0).clamp(0.0, 1.0);
        final doneCnt =
            cat.activeGoals.where((g) => g.rawPercentage >= 100.0).length;
        final totalCnt = cat.activeGoals.length;
        final cntStr = totalCnt == 0
            ? ''
            : (isEn ? '($doneCnt/$totalCnt)' : '($doneCnt/$totalCnt)');

        if (isEn) {
          _drawLtr(
            canvas,
            text: '${cat.displayName} $cntStr'.trim(),
            leftX: side + 28,
            topY: cy,
            maxWidth: 300,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: const Color(0xFFF1F5F9),
          );
          final barLeft = side + 345;
          final barRight = w - side - 118;
          final barW = barRight - barLeft;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(barLeft, cy + 8, barW, 14),
              const Radius.circular(99),
            ),
            Paint()..color = Colors.white.withValues(alpha: 0.10),
          );
          if (ratio > 0) {
            final fillW = math.max(12.0, barW * ratio);
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(barLeft, cy + 8, fillW, 14),
                const Radius.circular(99),
              ),
              Paint()..color = cat.color,
            );
          }
          _drawRtl(
            canvas,
            text: '${pct.round()}%',
            rightX: w - side - 28,
            topY: cy,
            maxWidth: 82,
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: cat.color,
          );
        } else {
          _drawRtl(
            canvas,
            text: '${cat.displayName} $cntStr'.trim(),
            rightX: w - side - 28,
            topY: cy,
            maxWidth: 300,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: const Color(0xFFF1F5F9),
          );
          final barRight = w - side - 345;
          final barLeft = side + 118;
          final barW = barRight - barLeft;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(barLeft, cy + 8, barW, 14),
              const Radius.circular(99),
            ),
            Paint()..color = Colors.white.withValues(alpha: 0.10),
          );
          if (ratio > 0) {
            final fillW = math.max(12.0, barW * ratio);
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(barRight - fillW, cy + 8, fillW, 14),
                const Radius.circular(99),
              ),
              Paint()..color = cat.color,
            );
          }
          _drawLtr(
            canvas,
            text: '${pct.round()}%',
            leftX: side + 28,
            topY: cy,
            maxWidth: 82,
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: cat.color,
          );
        }
        cy += 62;
      }
    }

    y += catCardH + 26;

    // 5. Optional Top Goals Highlight Box (ONLY when hidePrivateGoalDetails == false)
    if (!hidePrivateGoalDetails) {
      final allActiveGoals = <GoalItem>[];
      for (final c in plan.categories) {
        allActiveGoals.addAll(c.activeGoals);
      }
      allActiveGoals.sort((a, b) => b.rawPercentage.compareTo(a.rawPercentage));
      final topGoals = allActiveGoals.take(3).toList();

      if (topGoals.isNotEmpty && y + 195 < h - 70) {
        final boxH = 62.0 + topGoals.length * 44.0;
        final hlRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(side, y, contentW, boxH),
          const Radius.circular(28),
        );
        canvas.drawRRect(hlRect, Paint()..color = cardSurface);
        _drawAlignedText(
          canvas,
          text: isEn ? '🌟 Top Goal Highlights' : '🌟 أبرز أهدافي المنجزة',
          isEn: isEn,
          side: side + 24,
          w: w,
          topY: y + 16,
          maxWidth: contentW - 48,
          fontSize: 20,
          fontWeight: FontWeight.w900,
          color: accent,
        );
        double gy = y + 54;
        for (final g in topGoals) {
          final gp = g.effectivePercentage(capAt100: cap).round();
          _drawAlignedText(
            canvas,
            text: '• ${g.title} ($gp%)',
            isEn: isEn,
            side: side + 24,
            w: w,
            topY: gy,
            maxWidth: contentW - 48,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          );
          gy += 42;
        }
      }
    }

    // 6. Footer Watermark
    final privacyTag = hidePrivateGoalDetails
        ? (isEn
            ? '🔒 Private Mode (Goal details hidden)'
            : '🔒 وضع الخصوصية (بدون إظهار تفاصيل الأهداف)')
        : (isEn ? '✨ Personal Detailed Edition' : '✨ نسخة شخصية مفصّلة');
    _drawAlignedText(
      canvas,
      text: isEn
          ? 'Ahdafi Annual Goals App  •  $privacyTag'
          : 'تطبيق أهدافي السنوية  •  $privacyTag',
      isEn: isEn,
      side: side,
      w: w,
      topY: h - 54,
      maxWidth: contentW,
      fontSize: 17,
      fontWeight: FontWeight.w700,
      color: const Color(0xFF94A3B8),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(_cardW, _cardH);
    final pngData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();

    return pngData!.buffer.asUint8List();
  }

  static void _drawWrappedDonut(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required double strokeWidth,
    required YearPlan plan,
    required double annualPct,
    required bool capAt100,
    required Color accent,
    required bool isEn,
  }) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = Colors.white.withValues(alpha: 0.10),
    );

    if (plan.categories.isNotEmpty) {
      final weights = plan.categories
          .map(
            (c) => c
                .categoryPercentage(capAt100: capAt100)
                .clamp(0.0, 120.0)
                .clamp(20.0, 120.0),
          )
          .toList();
      final totalW = weights.fold<double>(0, (a, b) => a + b);
      final gap = plan.categories.length > 1 ? 0.055 : 0.0;
      double startRad = -math.pi / 2;

      for (int i = 0; i < plan.categories.length; i++) {
        final sweep = (weights[i] / (totalW <= 0 ? 1 : totalW)) * math.pi * 2;
        final drawSweep = math.max(0.04, sweep - gap);
        canvas.drawArc(
          rect,
          startRad + gap / 2,
          drawSweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..color = plan.categories[i].color,
        );
        startRad += sweep;
      }
    }

    final pctTp = TextPainter(
      text: TextSpan(
        text: '${annualPct.toStringAsFixed(1)}%',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 36,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final subTp = TextPainter(
      text: TextSpan(
        text: isEn ? 'Overall' : 'الإنجاز العام',
        style: TextStyle(
          color: accent,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: isEn ? TextDirection.ltr : TextDirection.rtl,
    )..layout();

    subTp.paint(
      canvas,
      Offset(center.dx - subTp.width / 2, center.dy - 30),
    );
    pctTp.paint(
      canvas,
      Offset(center.dx - pctTp.width / 2, center.dy - 4),
    );
  }

  static void _drawAlignedText(
    Canvas canvas, {
    required String text,
    required bool isEn,
    required double side,
    required double w,
    required double topY,
    required double maxWidth,
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
  }) {
    if (isEn) {
      _drawLtr(
        canvas,
        text: text,
        leftX: side,
        topY: topY,
        maxWidth: maxWidth,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      );
    } else {
      _drawRtl(
        canvas,
        text: text,
        rightX: w - side,
        topY: topY,
        maxWidth: maxWidth,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      );
    }
  }

  static void _drawBoxText(
    Canvas canvas, {
    required String text,
    required double boxLeft,
    required double boxRight,
    required double topY,
    required bool isEn,
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
  }) {
    final maxW = (boxRight - boxLeft).clamp(20.0, 2000.0);
    if (isEn) {
      _drawLtr(
        canvas,
        text: text,
        leftX: boxLeft,
        topY: topY,
        maxWidth: maxW,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      );
    } else {
      _drawRtl(
        canvas,
        text: text,
        rightX: boxRight,
        topY: topY,
        maxWidth: maxW,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      );
    }
  }

  static void _drawLtr(
    Canvas canvas, {
    required String text,
    required double leftX,
    required double topY,
    required double maxWidth,
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.left,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    tp.paint(canvas, Offset(leftX, topY));
  }

  static void _drawRtl(
    Canvas canvas, {
    required String text,
    required double rightX,
    required double topY,
    required double maxWidth,
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    tp.paint(canvas, Offset(rightX - tp.width, topY));
  }

  /// Opens an interactive preview sheet allowing the user to toggle private goal details,
  /// choose a card color style, preview the generated PNG live, and share/save it.
  static Future<void> showYearWrappedSheet(
    BuildContext context,
    AppDatabasePayload db,
  ) async {
    bool hidePrivateDetails = true;
    WrappedCardStyle style = switch (db.themePreset) {
      'royal' => WrappedCardStyle.royalMidnight,
      'warm' => WrappedCardStyle.goldenObsidian,
      _ => WrappedCardStyle.emeraldNight,
    };
    Uint8List? cachedBytes = await buildWrappedPngBytes(
      db: db,
      hidePrivateGoalDetails: hidePrivateDetails,
      style: style,
    );
    bool busy = false;

    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        final palette = StitchPalette.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            Future<void> regenerate() async {
              setModalState(() => busy = true);
              final next = await buildWrappedPngBytes(
                db: db,
                hidePrivateGoalDetails: hidePrivateDetails,
                style: style,
              );
              if (ctx.mounted) {
                setModalState(() {
                  cachedBytes = next;
                  busy = false;
                });
              }
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: palette.border,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            tr(
                              '📸 بطاقة حصاد السنة (${db.activeYear})',
                              '📸 ${db.activeYear} Annual Wrapped Card',
                            ),
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: palette.text,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Live PNG Image Preview
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 350),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (cachedBytes != null)
                                Image.memory(
                                  cachedBytes!,
                                  fit: BoxFit.contain,
                                ),
                              if (busy)
                                Container(
                                  color: Colors.black38,
                                  padding: const EdgeInsets.all(14),
                                  child: const CircularProgressIndicator(),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Style Chips
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final item in [
                          (
                            WrappedCardStyle.emeraldNight,
                            tr('زمردي', 'Emerald'),
                            const Color(0xFF0D9488),
                          ),
                          (
                            WrappedCardStyle.royalMidnight,
                            tr('ملكي', 'Royal'),
                            const Color(0xFF2563EB),
                          ),
                          (
                            WrappedCardStyle.goldenObsidian,
                            tr('ذهبي', 'Golden'),
                            const Color(0xFFD97706),
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                              label: Text(
                                item.$2,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              selected: style == item.$1,
                              selectedColor: item.$3.withValues(alpha: 0.22),
                              onSelected: (_) {
                                if (style == item.$1) return;
                                style = item.$1;
                                regenerate();
                              },
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Privacy Toggle Card
                    Container(
                      decoration: BoxDecoration(
                        color: palette.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: palette.border),
                      ),
                      child: SwitchListTile(
                        dense: true,
                        value: hidePrivateDetails,
                        activeTrackColor: palette.primary,
                        title: Text(
                          tr(
                            'إخفاء تفاصيل وأسماء الأهداف الخاصة 🔒',
                            'Hide Private Goal Titles & Numbers 🔒',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(
                          tr(
                            'تظهر النسب والمجالات فقط لمشاركتها مع الربع بخصوصية تامة',
                            'Shows only % and categories so you can share safely with friends',
                          ),
                          style: TextStyle(
                            fontSize: 11.2,
                            color: palette.muted,
                          ),
                        ),
                        onChanged: (val) {
                          hidePrivateDetails = val;
                          regenerate();
                        },
                      ),
                    ),
                    const SizedBox(height: 12),

                    FilledButton.icon(
                      onPressed: busy || cachedBytes == null
                          ? null
                          : () async {
                              try {
                                final fileName =
                                    'ahdafi_wrapped_${db.activeYear}.png';
                                await SharePlus.instance.share(
                                  ShareParams(
                                    files: [
                                      XFile.fromData(
                                        cachedBytes!,
                                        mimeType: 'image/png',
                                        name: fileName,
                                      ),
                                    ],
                                    fileNameOverrides: [fileName],
                                    subject: tr(
                                      'حصاد إنجازي السنوي ${db.activeYear}',
                                      'My ${db.activeYear} Annual Goals Wrapped',
                                    ),
                                    text: tr(
                                      'بطاقة حصاد إنجازي السنوي (${db.activeYear}) من تطبيق أهدافي السنوية 🎯',
                                      'My ${db.activeYear} Annual Goals Wrapped card 🎯',
                                    ),
                                    downloadFallbackEnabled: true,
                                  ),
                                );
                              } catch (_) {
                                if (ctx.mounted) {
                                  showAppSnackBar(
                                    ctx,
                                    message: tr(
                                      'تعذرت مشاركة الصورة حالياً، يرجى المحاولة مجدداً',
                                      'Could not share image right now — please try again',
                                    ),
                                  );
                                }
                              }
                            },
                      icon: const Icon(Icons.ios_share_rounded),
                      label: Text(
                        tr(
                          'مشاركة أو حفظ البطاقة كصورة 📸',
                          'Share or Save Wrapped Image 📸',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
