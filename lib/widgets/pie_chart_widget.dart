import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/goal_models.dart';
import '../utils/app_strings.dart';
import '../utils/stitch_theme.dart';
import 'number_ticker_text.dart';

class InteractiveGoalsPieChart extends StatelessWidget {
  final List<GoalCategory> categories;
  final String year;
  final double annualPercentage;
  final bool capAt100;
  final String? highlightedCategoryId;
  final ValueChanged<GoalCategory>? onCategoryTap;
  final VoidCallback? onCenterTap;
  final double size;

  const InteractiveGoalsPieChart({
    super.key,
    required this.categories,
    required this.year,
    required this.annualPercentage,
    required this.capAt100,
    this.highlightedCategoryId,
    this.onCategoryTap,
    this.onCenterTap,
    this.size = 160,
  });

  List<double> _computeSliceWeights() {
    return categories.map((c) {
      final pct = c.categoryPercentage(capAt100: capAt100);
      return pct.clamp(0.0, 120.0) < 22.0 ? 22.0 : pct.clamp(22.0, 120.0);
    }).toList();
  }

  void _handleTapUp(TapUpDetails details) {
    if (categories.isEmpty) return;
    final center = Offset(size / 2, size / 2);
    final pos = details.localPosition - center;
    final dist = pos.distance;
    final midR = size * 0.375;
    final halfStroke = size * 0.075;

    if (dist < midR - halfStroke * 1.45) {
      onCenterTap?.call();
      return;
    }
    if (dist > midR + halfStroke * 1.55 || onCategoryTap == null) return;

    double angle = math.atan2(pos.dy, pos.dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;

    final weights = _computeSliceWeights();
    final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);
    if (totalWeight <= 0) return;

    double running = 0.0;
    for (int i = 0; i < categories.length; i++) {
      final sweep = (weights[i] / totalWeight) * math.pi * 2;
      if (angle >= running && angle <= running + sweep) {
        onCategoryTap!(categories[i]);
        return;
      }
      running += sweep;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = StitchPalette.of(context);
    final highlightedCat = highlightedCategoryId == null
        ? null
        : categories
            .where((c) => c.id == highlightedCategoryId)
            .firstOrNull;

    final displayPct = highlightedCat != null
        ? highlightedCat.categoryPercentage(capAt100: capAt100)
        : annualPercentage;
    final useIntegerHighlight = highlightedCat != null &&
        (displayPct - displayPct.roundToDouble()).abs() < 0.05;
    final subtitleText = highlightedCat != null
        ? highlightedCat.displayName
        : tr('الإنجاز العام', 'Overall');

    if (categories.isEmpty) {
      return Container(
        height: 132,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: palette.surfaceAlt,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: palette.border),
        ),
        child: Text(
          tr(
            'أضف مجالك الأول لتظهر حلقة الإنجاز السنوية 🎯',
            'Add your first category to display your annual progress ring 🎯',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.muted,
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
          ),
        ),
      );
    }

    final compact = size < 155;
    final ultraCompact = size < 118;
    final weights = _computeSliceWeights();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: _handleTapUp,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (context, sweepFactor, _) {
                return CustomPaint(
                  size: Size(size, size),
                  painter: _StitchDonutPainter(
                    categories: categories,
                    weights: weights,
                    highlightedCategoryId: highlightedCategoryId,
                    trackColor: palette.surfaceAlt,
                    sweepFactor: sweepFactor,
                  ),
                );
              },
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: size * 0.165),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: NumberTickerText(
                        value: displayPct,
                        decimals: useIntegerHighlight ? 0 : 1,
                        suffix: '%',
                        style: TextStyle(
                          color: highlightedCat?.color ?? palette.text,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          fontSize: ultraCompact ? 16.5 : (compact ? 18 : 21),
                          height: 1.05,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    subtitleText,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.muted,
                      fontWeight: FontWeight.w800,
                      fontSize: ultraCompact ? 8.6 : (compact ? 9.5 : 10.5),
                      height: 1.12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StitchDonutPainter extends CustomPainter {
  final List<GoalCategory> categories;
  final List<double> weights;
  final String? highlightedCategoryId;
  final Color trackColor;
  final double sweepFactor;

  _StitchDonutPainter({
    required this.categories,
    required this.weights,
    required this.highlightedCategoryId,
    required this.trackColor,
    this.sweepFactor = 1.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (categories.isEmpty) return;
    final center = Offset(size.width / 2, size.height / 2);
    final midR = size.width * 0.382;
    final baseStroke = (size.width * 0.095).clamp(11.0, 17.0);

    // Subtle background ring track
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = baseStroke;
    canvas.drawCircle(center, midR, trackPaint);

    final totalW = weights.fold<double>(0.0, (a, b) => a + b);
    if (totalW <= 0 || sweepFactor <= 0.001) return;

    double startAngle = -math.pi / 2;
    final maxAllowedAngle = -math.pi / 2 + (math.pi * 2 * sweepFactor);
    final useRoundedCaps = categories.length <= 8;
    final capCompensation = useRoundedCaps ? (baseStroke / midR) : 0.0;
    final visualGap = categories.length > 1 ? 0.055 : 0.0;

    for (int i = 0; i < categories.length; i++) {
      if (startAngle >= maxAllowedAngle) break;
      final cat = categories[i];
      final fullSweep = (weights[i] / totalW) * math.pi * 2;
      final isHighlighted =
          highlightedCategoryId != null && highlightedCategoryId == cat.id;
      final isDimmed =
          highlightedCategoryId != null && highlightedCategoryId != cat.id;

      final totalGap = categories.length > 1
          ? math.min(fullSweep * 0.65, capCompensation + visualGap)
          : 0.0;
      final rawDrawSweep = math.max(0.025, fullSweep - totalGap);
      final drawStart = startAngle + totalGap / 2;
      if (drawStart >= maxAllowedAngle) break;
      final drawSweep = math.min(rawDrawSweep, maxAllowedAngle - drawStart);

      final strokeW = isHighlighted ? baseStroke * 1.24 : baseStroke;
      final segColor =
          isDimmed ? cat.color.withValues(alpha: 0.26) : cat.color;

      final paint = Paint()
        ..color = segColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap =
            (useRoundedCaps && fullSweep > capCompensation + 0.07)
                ? StrokeCap.round
                : StrokeCap.butt;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: midR),
        drawStart,
        drawSweep,
        false,
        paint,
      );

      startAngle += fullSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _StitchDonutPainter oldDelegate) => true;
}
