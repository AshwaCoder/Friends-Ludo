import 'dart:math';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ConfettiOverlay extends StatefulWidget {
  const ConfettiOverlay({super.key});

  @override
  State<ConfettiOverlay> createState() => _ConfettiOverlayState();
}

class _ConfettiOverlayState extends State<ConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  final List<_Piece> _pieces = [];

  @override
  void initState() {
    super.initState();
    final rng = Random(99);
    const colors = [
      AppTheme.redPrimary,
      AppTheme.greenPrimary,
      AppTheme.yellowPrimary,
      AppTheme.bluePrimary,
      AppTheme.brass,
      AppTheme.ivory,
    ];
    for (var i = 0; i < 64; i++) {
      _pieces.add(_Piece(
        x: rng.nextDouble(),
        speed: 0.25 + rng.nextDouble() * 0.55,
        phase: rng.nextDouble(),
        size: 5 + rng.nextDouble() * 6,
        sway: (rng.nextDouble() - 0.5) * 0.14,
        rotSpeed: (rng.nextDouble() - 0.5) * 8,
        color: colors[i % colors.length],
      ));
    }
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => CustomPaint(
          size: Size.infinite,
          painter: _ConfettiPainter(pieces: _pieces, t: _ctrl.value),
        ),
      ),
    );
  }
}

class _Piece {
  final double x;
  final double speed;
  final double phase;
  final double size;
  final double sway;
  final double rotSpeed;
  final Color color;

  const _Piece({
    required this.x,
    required this.speed,
    required this.phase,
    required this.size,
    required this.sway,
    required this.rotSpeed,
    required this.color,
  });
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double t;

  _ConfettiPainter({required this.pieces, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in pieces) {
      final yNorm = (t * p.speed + p.phase) % 1.15 - 0.08;
      final xNorm = p.x + sin((t + p.phase) * 2 * pi) * p.sway;
      canvas.save();
      canvas.translate(xNorm * size.width, yNorm * size.height);
      canvas.rotate(t * p.rotSpeed);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size,
          height: p.size * 0.55,
        ),
        Paint()..color = p.color.withValues(alpha: 0.9),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => true;
}
