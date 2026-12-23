import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class CelebrationEvent {
  final String title;
  final String subtitle;
  final bool isCategoryMilestone;

  const CelebrationEvent({
    required this.title,
    required this.subtitle,
    this.isCategoryMilestone = false,
  });
}

class ConfettiCelebrationOverlay extends StatefulWidget {
  final Widget child;
  final CelebrationEvent? activeEvent;
  final VoidCallback onDismiss;

  const ConfettiCelebrationOverlay({
    super.key,
    required this.child,
    required this.activeEvent,
    required this.onDismiss,
  });

  @override
  State<ConfettiCelebrationOverlay> createState() =>
      _ConfettiCelebrationOverlayState();
}

class _ConfettiCelebrationOverlayState extends State<ConfettiCelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final List<_ConfettiPiece> _pieces = [];
  final math.Random _rng = math.Random();

  static const List<Color> _palette = [
    Color(0xFF10B981),
    Color(0xFFEAB308),
    Color(0xFF38BDF8),
    Color(0xFFF43F5E),
    Color(0xFFF97316),
    Color(0xFF06B6D4),
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onDismiss();
        }
      });
  }

  @override
  void didUpdateWidget(covariant ConfettiCelebrationOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeEvent != null &&
        widget.activeEvent != oldWidget.activeEvent) {
      _spawnConfetti(widget.activeEvent!.isCategoryMilestone ? 110 : 75);
      HapticFeedback.heavyImpact();
      _controller.forward(from: 0.0);
    }
  }

  void _spawnConfetti(int count) {
    _pieces.clear();
    for (int i = 0; i < count; i++) {
      _pieces.add(
        _ConfettiPiece(
          startXFactor: 0.2 + _rng.nextDouble() * 0.6,
          startY: 80 + _rng.nextDouble() * 50,
          vx: (_rng.nextDouble() - 0.5) * 320,
          vy: -160 - _rng.nextDouble() * 240,
          size: 5 + _rng.nextDouble() * 6,
          rotationSpeed: (_rng.nextDouble() - 0.5) * 10,
          color: _palette[_rng.nextInt(_palette.length)],
        ),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.activeEvent;
    return Stack(
      children: [
        widget.child,
        if (event != null) ...[
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _ConfettiPainter(
                      pieces: _pieces,
                      t: _controller.value,
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 14,
            left: 18,
            right: 18,
            child: Material(
              color: Colors.transparent,
              child: GestureDetector(
                onTap: () {
                  _controller.stop();
                  widget.onDismiss();
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: event.isCategoryMilestone
                          ? const [Color(0xFFD97706), Color(0xFFEAB308)]
                          : const [Color(0xFF059669), Color(0xFF0D9488)],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          event.isCategoryMilestone ? '🏆' : '🎉',
                          style: const TextStyle(fontSize: 22),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              event.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              event.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ConfettiPiece {
  final double startXFactor;
  final double startY;
  final double vx;
  final double vy;
  final double size;
  final double rotationSpeed;
  final Color color;

  _ConfettiPiece({
    required this.startXFactor,
    required this.startY,
    required this.vx,
    required this.vy,
    required this.size,
    required this.rotationSpeed,
    required this.color,
  });
}

class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiPiece> pieces;
  final double t;

  _ConfettiPainter({required this.pieces, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    final seconds = t * 2.6;
    const gravity = 520.0;
    final fade = (1.0 - t).clamp(0.0, 1.0);

    for (final p in pieces) {
      final x = p.startXFactor * size.width + p.vx * seconds;
      final y = p.startY + p.vy * seconds + 0.5 * gravity * seconds * seconds;
      if (y > size.height + 20) continue;

      final paint = Paint()..color = p.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotationSpeed * seconds);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset.zero, width: p.size, height: p.size * 0.65),
          const Radius.circular(2),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.t != t;
}
