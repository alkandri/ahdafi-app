import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/goal_models.dart';
import '../utils/app_strings.dart';

class GoalTrendSparkline extends StatelessWidget {
  final List<GoalHistoryEntry> history;
  final double targetValue;
  final Color accentColor;
  final bool isDecimal;
  final String unit;
  final bool hideNumbers;

  const GoalTrendSparkline({
    super.key,
    required this.history,
    required this.targetValue,
    required this.accentColor,
    required this.isDecimal,
    this.unit = '',
    this.hideNumbers = false,
  });

  String _fmt(double v) {
    if (hideNumbers) return isDecimal ? '••.•' : '••••';
    if (!isDecimal && v == v.roundToDouble()) return v.round().toString();
    return v.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    if (history.length < 2) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final recent = history.length > 15
        ? history.sublist(history.length - 15)
        : history;
    final firstVal = recent.first.value;
    final lastVal = recent.last.value;
    final uLocalized = trUnit(unit);
    final suffix = uLocalized.isEmpty ? '' : ' $uLocalized';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('📈 منحنى تطور الهدف', '📈 Goal Progress Trend'),
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  '${_fmt(firstVal)} → ${_fmt(lastVal)}$suffix',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 68,
            child: CustomPaint(
              painter: _SparklinePainter(
                entries: recent,
                targetValue: targetValue,
                color: accentColor,
                gridColor: theme.dividerColor.withValues(alpha: 0.25),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<GoalHistoryEntry> entries;
  final double targetValue;
  final Color color;
  final Color gridColor;

  _SparklinePainter({
    required this.entries,
    required this.targetValue,
    required this.color,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (entries.length < 2) return;

    double minV = targetValue;
    double maxV = targetValue;
    for (final e in entries) {
      minV = math.min(minV, e.value);
      maxV = math.max(maxV, e.value);
    }
    final range = (maxV - minV).abs() < 0.001 ? 1.0 : (maxV - minV);
    final padY = 8.0;
    final padX = 6.0;
    final usableW = size.width - padX * 2;
    final usableH = size.height - padY * 2;

    double yFor(double val) {
      final norm = (val - minV) / range;
      return size.height - padY - norm * usableH;
    }

    // Dashed target reference line
    final targetY = yFor(targetValue);
    final dashPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.1;
    for (double x = padX; x < size.width - padX; x += 8) {
      canvas.drawLine(
        Offset(x, targetY),
        Offset(math.min(x + 4, size.width - padX), targetY),
        dashPaint,
      );
    }

    final points = <Offset>[];
    for (int i = 0; i < entries.length; i++) {
      final x = padX + (i / (entries.length - 1)) * usableW;
      final y = yFor(entries[i].value);
      points.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      linePath.lineTo(points[i].dx, points[i].dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(points.last.dx, size.height - 2)
      ..lineTo(points.first.dx, size.height - 2)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.26),
          color.withValues(alpha: 0.01),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);

    final dotPaint = Paint()..color = color;
    for (final pt in points) {
      canvas.drawCircle(pt, 3.0, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) => true;
}
