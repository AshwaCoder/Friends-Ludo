import 'dart:math';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class DiceWidget extends StatelessWidget {
  final int value;
  final Color accentColor;
  final bool isRolling;
  final bool isEnabled;
  final double size;
  final VoidCallback? onTap;

  const DiceWidget({
    super.key,
    required this.value,
    required this.accentColor,
    this.isRolling = false,
    this.isEnabled = false,
    this.size = 54,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final safeVal = value.clamp(1, 6);
    final angle = isRolling ? (sin(safeVal * 1.9) * 0.48) : 0.0;
    final scale = isRolling ? 1.08 : (isEnabled ? 1.04 : 0.96);

    return GestureDetector(
      onTap: isEnabled ? onTap : null,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 120),
        scale: scale,
        child: AnimatedRotation(
          duration: const Duration(milliseconds: 90),
          turns: angle / (2 * pi),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size * 0.24),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFFDF9),
                  Color(0xFFF3E9D4),
                  Color(0xFFE4D5B8),
                ],
              ),
              border: Border.all(
                color: isEnabled ? accentColor : const Color(0xFFCBBBA0),
                width: isEnabled ? 2.6 : 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
                if (isEnabled)
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.55),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
              ],
            ),
            child: CustomPaint(
              painter: _DicePipsPainter(
                value: safeVal,
                pipColor: safeVal == 6 ? AppTheme.redPrimary : const Color(0xFF281F1A),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DicePipsPainter extends CustomPainter {
  final int value;
  final Color pipColor;

  _DicePipsPainter({required this.value, required this.pipColor});

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width * 0.095;
    final left = size.width * 0.27;
    final mid = size.width * 0.5;
    final right = size.width * 0.73;
    final top = size.height * 0.27;
    final bottom = size.height * 0.73;

    final pts = <Offset>[];
    switch (value) {
      case 1:
        pts.add(Offset(mid, mid));
        break;
      case 2:
        pts.addAll([Offset(left, top), Offset(right, bottom)]);
        break;
      case 3:
        pts.addAll([Offset(left, top), Offset(mid, mid), Offset(right, bottom)]);
        break;
      case 4:
        pts.addAll([
          Offset(left, top),
          Offset(right, top),
          Offset(left, bottom),
          Offset(right, bottom),
        ]);
        break;
      case 5:
        pts.addAll([
          Offset(left, top),
          Offset(right, top),
          Offset(mid, mid),
          Offset(left, bottom),
          Offset(right, bottom),
        ]);
        break;
      case 6:
        pts.addAll([
          Offset(left, top),
          Offset(right, top),
          Offset(left, mid),
          Offset(right, mid),
          Offset(left, bottom),
          Offset(right, bottom),
        ]);
        break;
    }

    final shadow = Paint()..color = Colors.white.withValues(alpha: 0.7);
    final fill = Paint()..color = pipColor;
    for (final p in pts) {
      canvas.drawCircle(p.translate(0, 0.9), r, shadow);
      canvas.drawCircle(p, r, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _DicePipsPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.pipColor != pipColor;
}
