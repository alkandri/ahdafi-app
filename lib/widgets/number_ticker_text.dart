import 'package:material_ui/material_ui.dart';

/// Magic UI-inspired smooth rolling numeric counter (`Number Ticker`) with tabular digits
/// so numbers animate smoothly on screen entry and on every goal increment/decrement without jitter.
class NumberTickerText extends StatelessWidget {
  final double value;
  final int decimals;
  final bool smartDecimals;
  final String prefix;
  final String suffix;
  final TextStyle? style;
  final Duration duration;
  final TextAlign? textAlign;

  const NumberTickerText({
    super.key,
    required this.value,
    this.decimals = 0,
    this.smartDecimals = false,
    this.prefix = '',
    this.suffix = '',
    this.style,
    this.duration = const Duration(milliseconds: 560),
    this.textAlign,
  });

  String _format(double v) {
    if (smartDecimals) {
      final rounded1 = (v * 10).round() / 10.0;
      if ((rounded1 - rounded1.roundToDouble()).abs() >= 0.05 &&
          rounded1.abs() < 100) {
        return '$prefix${rounded1.toStringAsFixed(1)}$suffix';
      }
      return '$prefix${rounded1.round()}$suffix';
    }
    if (decimals <= 0) {
      return '$prefix${v.round()}$suffix';
    }
    return '$prefix${v.toStringAsFixed(decimals)}$suffix';
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = (style ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: value),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, animatedVal, _) {
        return Text(
          _format(animatedVal),
          textAlign: textAlign,
          style: effectiveStyle,
        );
      },
    );
  }
}

/// Smoothly animated progress bar synced with [NumberTickerText].
class AnimatedProgressBar extends StatelessWidget {
  final double value;
  final double minHeight;
  final Color backgroundColor;
  final Color color;
  final Duration duration;

  const AnimatedProgressBar({
    super.key,
    required this.value,
    required this.minHeight,
    required this.backgroundColor,
    required this.color,
    this.duration = const Duration(milliseconds: 560),
  });

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: clamped),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, animatedRatio, _) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: animatedRatio,
            minHeight: minHeight,
            backgroundColor: backgroundColor,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        );
      },
    );
  }
}
