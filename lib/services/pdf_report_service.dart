import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/goal_models.dart';
import '../utils/app_strings.dart';
import '../utils/smart_motto_generator.dart';

class _PdfGoalRow {
  final GoalCategory category;
  final GoalItem goal;

  const _PdfGoalRow(this.category, this.goal);
}

class PdfReportService {
  static const int _pageWidthPx = 892;
  static const int _pageHeightPx = 1263;
  static const int _pdfPtWidth = 595;
  static const int _pdfPtHeight = 842;

  /// Generates a multi-page A4 Arabic RTL or English LTR PDF report with colored charts and goals table,
  /// then opens the native system Share / Save / Print sheet.
  static Future<void> exportAndShareAnnualPdf(
    YearPlan plan, {
    required bool capAt100,
  }) async {
    final pdfBytes = await buildAnnualPdfBytes(plan, capAt100: capAt100);
    final dateStamp = DateTime.now().toIso8601String().split('T').first;
    final fileName = 'ahdafi_report_${plan.year}_$dateStamp.pdf';

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            pdfBytes,
            mimeType: 'application/pdf',
            name: fileName,
          ),
        ],
        fileNameOverrides: [fileName],
        subject: tr(
          'التقرير السنوي للأهداف - سنة ${plan.year}',
          'Annual Goals Report - ${plan.year}',
        ),
        text: tr(
          'التقرير السنوي المصوّر لأهداف سنة ${plan.year}',
          'Visual Annual Goals Report for ${plan.year}',
        ),
        downloadFallbackEnabled: true,
      ),
    );
  }

  /// Builds valid ISO PDF-1.4 binary bytes containing crisp A4 Arabic RTL or English LTR pages.
  static Future<Uint8List> buildAnnualPdfBytes(
    YearPlan plan, {
    required bool capAt100,
  }) async {
    final allRows = <_PdfGoalRow>[];
    for (final cat in plan.categories) {
      for (final g in cat.goals) {
        allRows.add(_PdfGoalRow(cat, g));
      }
    }

    // Page 1 shows Header + Donut + KPI cards + Category Bars + up to 11 goal rows.
    // Subsequent pages show up to 24 goal rows each.
    const int firstPageCap = 11;
    const int nextPageCap = 24;

    final pageSlices = <List<_PdfGoalRow>>[];
    if (allRows.length <= firstPageCap) {
      pageSlices.add(allRows);
    } else {
      pageSlices.add(allRows.sublist(0, firstPageCap));
      int cursor = firstPageCap;
      while (cursor < allRows.length) {
        final end = math.min(cursor + nextPageCap, allRows.length);
        pageSlices.add(allRows.sublist(cursor, end));
        cursor = end;
      }
    }

    final compressedPages = <List<int>>[];
    for (int i = 0; i < pageSlices.length; i++) {
      final rgbBytes = await _renderA4PageRgb(
        plan: plan,
        capAt100: capAt100,
        rowsOnPage: pageSlices[i],
        pageIndex: i,
        totalPages: pageSlices.length,
      );
      compressedPages.add(zlib.encode(rgbBytes));
    }

    return _assemblePdfDocument(compressedPages);
  }

  static Future<Uint8List> _renderA4PageRgb({
    required YearPlan plan,
    required bool capAt100,
    required List<_PdfGoalRow> rowsOnPage,
    required int pageIndex,
    required int totalPages,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, _pageWidthPx.toDouble(), _pageHeightPx.toDouble()),
    );

    final isEn = AppLang.isEn;
    final w = _pageWidthPx.toDouble();
    final h = _pageHeightPx.toDouble();

    // Crisp white paper background
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFFFFFFF),
    );

    double y = 36.0;
    const double sidePad = 42.0;
    final contentW = w - sidePad * 2;

    if (pageIndex == 0) {
      // 1. Dark Teal Executive Header Banner
      const headerH = 152.0;
      final headerRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(sidePad, y, contentW, headerH),
        const Radius.circular(22),
      );
      canvas.drawRRect(
        headerRect,
        Paint()..color = const Color(0xFF0F172A),
      );

      final annualPct = plan.annualPercentage(capAt100: capAt100);
      final dateStr = DateTime.now().toIso8601String().split('T').first;
      final activeMotto = SmartMottoGenerator.resolveActiveMotto(plan);

      if (isEn) {
        _drawLtrText(
          canvas,
          text: 'Annual Goals Report • ${plan.year}',
          leftX: sidePad + 24,
          topY: y + 26,
          maxWidth: contentW - 180,
          fontSize: 25,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        );
        _drawLtrText(
          canvas,
          text:
              'Date: $dateStr   |   Completed: ${plan.completedGoalsCount} of ${plan.activeGoalsCount} active goals',
          leftX: sidePad + 24,
          topY: y + 68,
          maxWidth: contentW - 180,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF94A3B8),
        );
        _drawLtrText(
          canvas,
          text: activeMotto.isNotEmpty
              ? '❝ $activeMotto ❞'
              : 'Ahdafi Annual Goals — Executive Progress & Category Breakdown',
          leftX: sidePad + 24,
          topY: y + 100,
          maxWidth: contentW - 180,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF2DD4BF),
        );
        _drawMiniDonut(
          canvas,
          center: Offset(w - sidePad - 82, y + headerH / 2),
          radius: 50,
          strokeWidth: 13,
          plan: plan,
          annualPct: annualPct,
          capAt100: capAt100,
        );
      } else {
        _drawRtlText(
          canvas,
          text: 'التقرير السنوي للأهداف • ${plan.year}',
          rightX: w - sidePad - 24,
          topY: y + 26,
          maxWidth: contentW - 180,
          fontSize: 25,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        );
        _drawRtlText(
          canvas,
          text:
              'تاريخ التقرير: $dateStr   |   المكتمل: ${plan.completedGoalsCount} من ${plan.activeGoalsCount} هدف نشط',
          rightX: w - sidePad - 24,
          topY: y + 68,
          maxWidth: contentW - 180,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF94A3B8),
        );
        _drawRtlText(
          canvas,
          text: activeMotto.isNotEmpty
              ? '❝ $activeMotto ❞'
              : 'تطبيق أهدافي السنوية — ملخص الإنجاز وتوزيع المجالات',
          rightX: w - sidePad - 24,
          topY: y + 100,
          maxWidth: contentW - 180,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF2DD4BF),
        );
        _drawMiniDonut(
          canvas,
          center: Offset(sidePad + 82, y + headerH / 2),
          radius: 50,
          strokeWidth: 13,
          plan: plan,
          annualPct: annualPct,
          capAt100: capAt100,
        );
      }

      y += headerH + 20;

      // 2. Category Ranking Horizontal Bars Card
      final sortedCats = [...plan.categories]..sort(
          (a, b) => b
              .categoryPercentage(capAt100: capAt100)
              .compareTo(a.categoryPercentage(capAt100: capAt100)),
        );

      if (sortedCats.isNotEmpty) {
        final shownCats = sortedCats.take(8).toList();
        final catBoxH = 48.0 + shownCats.length * 32.0;
        final catBoxRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(sidePad, y, contentW, catBoxH),
          const Radius.circular(18),
        );
        canvas.drawRRect(
          catBoxRect,
          Paint()..color = const Color(0xFFF8FAFC),
        );
        canvas.drawRRect(
          catBoxRect,
          Paint()
            ..color = const Color(0xFFE2E8F0)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );

        if (isEn) {
          _drawLtrText(
            canvas,
            text: 'Categories Ranked by Completion %',
            leftX: sidePad + 18,
            topY: y + 14,
            maxWidth: contentW - 36,
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF0F172A),
          );
        } else {
          _drawRtlText(
            canvas,
            text: 'ترتيب المجالات حسب نسبة الإنجاز',
            rightX: w - sidePad - 18,
            topY: y + 14,
            maxWidth: contentW - 36,
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF0F172A),
          );
        }

        double cy = y + 44;
        for (final cat in shownCats) {
          final pct = cat.categoryPercentage(capAt100: capAt100);
          final ratio = (pct / 100.0).clamp(0.0, 1.0);

          if (isEn) {
            _drawLtrText(
              canvas,
              text: cat.displayName,
              leftX: sidePad + 18,
              topY: cy,
              maxWidth: 195,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E293B),
            );
            final barLeft = sidePad + 225;
            final barRight = w - sidePad - 82;
            final barW = barRight - barLeft;
            final trackRRect = RRect.fromRectAndRadius(
              Rect.fromLTWH(barLeft, cy + 5, barW, 11),
              const Radius.circular(99),
            );
            canvas.drawRRect(
              trackRRect,
              Paint()..color = const Color(0xFFE2E8F0),
            );
            if (ratio > 0) {
              final fillW = math.max(8.0, barW * ratio);
              canvas.drawRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(barLeft, cy + 5, fillW, 11),
                  const Radius.circular(99),
                ),
                Paint()..color = cat.color,
              );
            }
            _drawRtlText(
              canvas,
              text: '${pct.toStringAsFixed(0)}%',
              rightX: w - sidePad - 18,
              topY: cy,
              maxWidth: 60,
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF0F172A),
            );
          } else {
            _drawRtlText(
              canvas,
              text: cat.displayName,
              rightX: w - sidePad - 18,
              topY: cy,
              maxWidth: 195,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E293B),
            );

            final barRight = w - sidePad - 225;
            final barLeft = sidePad + 82;
            final barW = barRight - barLeft;
            final trackRRect = RRect.fromRectAndRadius(
              Rect.fromLTWH(barLeft, cy + 5, barW, 11),
              const Radius.circular(99),
            );
            canvas.drawRRect(
              trackRRect,
              Paint()..color = const Color(0xFFE2E8F0),
            );
            if (ratio > 0) {
              final fillW = math.max(8.0, barW * ratio);
              canvas.drawRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(barRight - fillW, cy + 5, fillW, 11),
                  const Radius.circular(99),
                ),
                Paint()..color = cat.color,
              );
            }

            _drawRtlText(
              canvas,
              text: '${pct.toStringAsFixed(0)}%',
              rightX: sidePad + 68,
              topY: cy,
              maxWidth: 60,
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF0F172A),
            );
          }

          cy += 31;
        }
        y += catBoxH + 20;
      }
    } else {
      // Continuation page compact header
      if (isEn) {
        _drawLtrText(
          canvas,
          text:
              'Continued: ${plan.year} Goals Table (Page ${pageIndex + 1})',
          leftX: sidePad,
          topY: y,
          maxWidth: contentW,
          fontSize: 18,
          fontWeight: FontWeight.w900,
          color: const Color(0xFF0F172A),
        );
      } else {
        _drawRtlText(
          canvas,
          text: 'تابع: جدول أهداف سنة ${plan.year} (صفحة ${pageIndex + 1})',
          rightX: w - sidePad,
          topY: y,
          maxWidth: contentW,
          fontSize: 18,
          fontWeight: FontWeight.w900,
          color: const Color(0xFF0F172A),
        );
      }
      y += 38;
    }

    // 3. Goals Table Section
    if (isEn) {
      _drawLtrText(
        canvas,
        text: pageIndex == 0 ? 'Registered Goals Breakdown' : 'Remaining Goals',
        leftX: sidePad,
        topY: y,
        maxWidth: contentW,
        fontSize: 16,
        fontWeight: FontWeight.w900,
        color: const Color(0xFF0F172A),
      );
    } else {
      _drawRtlText(
        canvas,
        text: pageIndex == 0 ? 'تفاصيل الأهداف المسجلة' : 'بقية الأهداف',
        rightX: w - sidePad,
        topY: y,
        maxWidth: contentW,
        fontSize: 16,
        fontWeight: FontWeight.w900,
        color: const Color(0xFF0F172A),
      );
    }
    y += 28;

    // Table Header
    final thRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(sidePad, y, contentW, 36),
      const Radius.circular(10),
    );
    canvas.drawRRect(thRect, Paint()..color = const Color(0xFF0F172A));
    if (isEn) {
      _drawLtrText(
        canvas,
        text: 'Goal',
        leftX: sidePad + 14,
        topY: y + 8,
        maxWidth: 340,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      );
      _drawLtrText(
        canvas,
        text: 'Category',
        leftX: w - sidePad - 370,
        topY: y + 8,
        maxWidth: 145,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      );
      _drawLtrText(
        canvas,
        text: 'Current / Target',
        leftX: w - sidePad - 215,
        topY: y + 8,
        maxWidth: 125,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      );
      _drawRtlText(
        canvas,
        text: 'Progress',
        rightX: w - sidePad - 14,
        topY: y + 8,
        maxWidth: 72,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      );
    } else {
      _drawRtlText(
        canvas,
        text: 'الهدف',
        rightX: w - sidePad - 14,
        topY: y + 8,
        maxWidth: 340,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      );
      _drawRtlText(
        canvas,
        text: 'المجال',
        rightX: sidePad + 370,
        topY: y + 8,
        maxWidth: 145,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      );
      _drawRtlText(
        canvas,
        text: 'الحالي / المستهدف',
        rightX: sidePad + 215,
        topY: y + 8,
        maxWidth: 125,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      );
      _drawRtlText(
        canvas,
        text: 'الإنجاز',
        rightX: sidePad + 76,
        topY: y + 8,
        maxWidth: 68,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      );
    }
    y += 42;

    if (rowsOnPage.isEmpty) {
      if (isEn) {
        _drawLtrText(
          canvas,
          text: 'No goals recorded for this year yet.',
          leftX: sidePad + 14,
          topY: y + 12,
          maxWidth: contentW - 28,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF64748B),
        );
      } else {
        _drawRtlText(
          canvas,
          text: 'لا توجد أهداف مسجلة في هذه السنة بعد.',
          rightX: w - sidePad - 14,
          topY: y + 12,
          maxWidth: contentW - 28,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF64748B),
        );
      }
    } else {
      for (int idx = 0; idx < rowsOnPage.length; idx++) {
        final row = rowsOnPage[idx];
        final g = row.goal;
        final cat = row.category;
        final pct = g.effectivePercentage(capAt100: capAt100);

        final rowRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(sidePad, y, contentW, 38),
          const Radius.circular(8),
        );
        canvas.drawRRect(
          rowRect,
          Paint()
            ..color = idx.isEven
                ? const Color(0xFFF8FAFC)
                : const Color(0xFFFFFFFF),
        );

        final statusStr = g.isPaused
            ? tr('مؤجل', 'Paused')
            : '${pct.toStringAsFixed(g.isDecimal ? 1 : 0)}%';
        final statusColor = g.isPaused
            ? const Color(0xFFD97706)
            : (g.rawPercentage >= 100
                ? const Color(0xFF059669)
                : const Color(0xFF0D9488));

        if (isEn) {
          canvas.drawCircle(
            Offset(sidePad + 14, y + 19),
            5,
            Paint()..color = cat.color,
          );
          _drawLtrText(
            canvas,
            text: g.title,
            leftX: sidePad + 28,
            topY: y + 9,
            maxWidth: 380,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
          );
          _drawLtrText(
            canvas,
            text: cat.displayName,
            leftX: w - sidePad - 370,
            topY: y + 9,
            maxWidth: 145,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF475569),
          );
          _drawLtrText(
            canvas,
            text: g.progressFractionText,
            leftX: w - sidePad - 215,
            topY: y + 9,
            maxWidth: 125,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1E293B),
          );
          _drawRtlText(
            canvas,
            text: statusStr,
            rightX: w - sidePad - 14,
            topY: y + 9,
            maxWidth: 72,
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: statusColor,
          );
        } else {
          canvas.drawCircle(
            Offset(w - sidePad - 14, y + 19),
            5,
            Paint()..color = cat.color,
          );
          _drawRtlText(
            canvas,
            text: g.title,
            rightX: w - sidePad - 28,
            topY: y + 9,
            maxWidth: 380,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
          );
          _drawRtlText(
            canvas,
            text: cat.displayName,
            rightX: sidePad + 370,
            topY: y + 9,
            maxWidth: 145,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF475569),
          );
          _drawRtlText(
            canvas,
            text: g.progressFractionText,
            rightX: sidePad + 215,
            topY: y + 9,
            maxWidth: 125,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1E293B),
          );
          _drawRtlText(
            canvas,
            text: statusStr,
            rightX: sidePad + 76,
            topY: y + 9,
            maxWidth: 68,
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: statusColor,
          );
        }

        y += 41;
      }
    }

    // Footer
    if (isEn) {
      _drawLtrText(
        canvas,
        text:
            'Ahdafi Annual Goals  •  Page ${pageIndex + 1} of $totalPages  •  alkandri13@gmail.com',
        leftX: sidePad,
        topY: h - 42,
        maxWidth: contentW,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF94A3B8),
      );
    } else {
      _drawRtlText(
        canvas,
        text:
            'أهدافي السنوية  •  صفحة ${pageIndex + 1} من $totalPages  •  alkandri13@gmail.com',
        rightX: w - sidePad,
        topY: h - 42,
        maxWidth: contentW,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF94A3B8),
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(_pageWidthPx, _pageHeightPx);
    final byteData =
        await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    picture.dispose();

    final rgba = byteData!.buffer.asUint8List();
    final pixelCount = _pageWidthPx * _pageHeightPx;
    final rgb = Uint8List(pixelCount * 3);
    int src = 0;
    int dst = 0;
    for (int i = 0; i < pixelCount; i++) {
      rgb[dst++] = rgba[src];
      rgb[dst++] = rgba[src + 1];
      rgb[dst++] = rgba[src + 2];
      src += 4;
    }
    return rgb;
  }

  static void _drawMiniDonut(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required double strokeWidth,
    required YearPlan plan,
    required double annualPct,
    required bool capAt100,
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
        ..color = const Color(0x28FFFFFF),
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
      final gap = plan.categories.length > 1 ? 0.05 : 0.0;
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

    final tp = TextPainter(
      text: TextSpan(
        text: '${annualPct.toStringAsFixed(1)}%',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
    );
  }

  static void _drawLtrText(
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

  static void _drawRtlText(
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

  static Uint8List _assemblePdfDocument(List<List<int>> compressedRgbPages) {
    final out = BytesBuilder(copy: false);
    final offsets = <int>[0]; // index 0 is free object

    void writeAscii(String s) {
      out.add(latin1.encode(s));
    }

    writeAscii('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');

    final pageCount = compressedRgbPages.length;
    final pageObjIds = List.generate(pageCount, (i) => 3 + i * 3);

    // 1 0 obj: Catalog
    offsets.add(out.length);
    writeAscii('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');

    // 2 0 obj: Pages
    offsets.add(out.length);
    final kidsStr = pageObjIds.map((id) => '$id 0 R').join(' ');
    writeAscii(
      '2 0 obj\n<< /Type /Pages /Kids [$kidsStr] /Count $pageCount >>\nendobj\n',
    );

    // Each page uses 3 objects: Page, Content stream, and Image XObject
    for (int i = 0; i < pageCount; i++) {
      final pageId = 3 + i * 3;
      final contentId = pageId + 1;
      final imageId = pageId + 2;
      final compressed = compressedRgbPages[i];

      // Page object
      offsets.add(out.length);
      writeAscii(
        '$pageId 0 obj\n'
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $_pdfPtWidth $_pdfPtHeight] '
        '/Resources << /XObject << /Im0 $imageId 0 R >> >> '
        '/Contents $contentId 0 R >>\n'
        'endobj\n',
      );

      // Content stream
      final contentStream =
          'q $_pdfPtWidth 0 0 $_pdfPtHeight 0 0 cm /Im0 Do Q\n';
      final contentBytes = ascii.encode(contentStream);
      offsets.add(out.length);
      writeAscii(
        '$contentId 0 obj\n<< /Length ${contentBytes.length} >>\nstream\n',
      );
      out.add(contentBytes);
      writeAscii('\nendstream\nendobj\n');

      // Image XObject
      offsets.add(out.length);
      writeAscii(
        '$imageId 0 obj\n'
        '<< /Type /XObject /Subtype /Image /Width $_pageWidthPx /Height $_pageHeightPx '
        '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode '
        '/Length ${compressed.length} >>\n'
        'stream\n',
      );
      out.add(compressed);
      writeAscii('\nendstream\nendobj\n');
    }

    final xrefOffset = out.length;
    final totalObjs = offsets.length;
    writeAscii('xref\n0 $totalObjs\n');
    writeAscii('0000000000 65535 f \n');
    for (int i = 1; i < totalObjs; i++) {
      final offStr = offsets[i].toString().padLeft(10, '0');
      writeAscii('$offStr 00000 n \n');
    }

    writeAscii(
      'trailer\n<< /Size $totalObjs /Root 1 0 R >>\n'
      'startxref\n$xrefOffset\n%%EOF\n',
    );

    return out.toBytes();
  }
}
