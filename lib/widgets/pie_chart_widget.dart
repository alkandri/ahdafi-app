import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/goal_models.dart';

class InteractiveGoalsPieChart extends StatelessWidget {
  final List<GoalCategory> categories;
  final String year;
  final double annualPercentage;
  final bool capAt100;
  final ValueChanged<GoalCategory>? onCategoryTap;
  final double size;

  const InteractiveGoalsPieChart({
    super.key,
    required this.categories,
    required this.year,
    required this.annualPercentage,
    required this.capAt100,
    this.onCategoryTap,
    this.size = 256,
  });

  List<double> _computeSliceWeights() {
    return categories.map((c) {
      final pct = c.categoryPercentage(capAt100: capAt100);
      return pct.clamp(0.0, 120.0) < 20.0 ? 20.0 : pct.clamp(20.0, 120.0);
    }).toList();
  }

  void _handleTapUp(TapUpDetails details) {
    if (categories.isEmpty || onCategoryTap == null) return;
    final center = Offset(size / 2, size / 2);
    final pos = details.localPosition - center;
    final dist = pos.distance;
    final outerR = size * 0.445;
    final innerR = size * 0.255;

    if (dist < innerR * 0.85 || dist > outerR * 1.08) return;

    // Normalize angle starting from top (-pi/2) clockwise in [0, 2*pi)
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
    final theme = Theme.of(context);
    final annualText = '${annualPercentage.toStringAsFixed(1)}%';

    if (categories.isEmpty) {
      return Container(
        height: 200,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Text(
          'أضف مجالك الأول لتظهر دائرتك السنوية',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return Center(
      child: GestureDetector(
        onTapUp: _handleTapUp,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size(size, size),
                painter: _GoalsDonutPainter(
                  categories: categories,
                  weights: _computeSliceWeights(),
                  capAt100: capAt100,
                  dividerColor: theme.scaffoldBackgroundColor,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'إنجاز $year',
                    textDirection: TextDirection.rtl,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontSize: size < 200 ? 11.5 : 12.5,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      annualText,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        fontSize: size < 200 ? 22 : 26,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoalsDonutPainter extends CustomPainter {
  final List<GoalCategory> categories;
  final List<double> weights;
  final bool capAt100;
  final Color dividerColor;

  _GoalsDonutPainter({
    required this.categories,
    required this.weights,
    required this.capAt100,
    required this.dividerColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (categories.isEmpty) return;
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width * 0.445;
    final innerR = size.width * 0.258;
    final ringThickness = outerR - innerR;
    final midR = innerR + ringThickness / 2;

    final totalW = weights.fold<double>(0.0, (a, b) => a + b);
    if (totalW <= 0) return;

    double startAngle = -math.pi / 2;
    final gapRadians = categories.length > 1 ? 0.032 : 0.0;

    for (int i = 0; i < categories.length; i++) {
      final cat = categories[i];
      final fullSweep = (weights[i] / totalW) * math.pi * 2;
      final drawSweep = math.max(0.02, fullSweep - gapRadians);
      final drawStart = startAngle + gapRadians / 2;

      final paint = Paint()
        ..color = cat.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringThickness
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: midR),
        drawStart,
        drawSweep,
        false,
        paint,
      );

      final pct = cat.categoryPercentage(capAt100: capAt100).round();
      // Only draw percentage inside wide slices when > 0% so 0% is not repeated 7 times
      if (fullSweep >= 0.63 && pct > 0) {
        final midAngle = startAngle + fullSweep / 2;
        final labelPos = Offset(
          center.dx + midR * math.cos(midAngle),
          center.dy + midR * math.sin(midAngle),
        );
        final tp = TextPainter(
          text: TextSpan(
            text: '$pct%',
            style: TextStyle(
              color: Colors.white,
              fontSize: size.width < 200 ? 11 : 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        tp.paint(
          canvas,
          Offset(labelPos.dx - tp.width / 2, labelPos.dy - tp.height / 2),
        );
      }

      startAngle += fullSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _GoalsDonutPainter oldDelegate) => true;
}
