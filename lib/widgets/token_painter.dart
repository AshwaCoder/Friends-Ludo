import 'dart:math';
import 'package:flutter/material.dart';
import '../models/ludo_types.dart';

/// Shared high-contrast token silhouette painter used on the LudoBoard,
/// the home emblem, and the interactive Token Shape picker.
class TokenPainter {
  TokenPainter._();

  static const Color darkOutline = Color(0xFF1A1411);
  static const Color whiteCollar = Color(0xFFFFFDF8);

  /// Draws a single glossy, high-contrast token of [shape] centered at [center]
  /// with radius [r]. Uses [color.tokenColor]/[tokenLight]/[tokenDeep] so tokens
  /// stand out unmistakably even on top of their own colored board squares.
  static void drawToken(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required LudoColor color,
    required TokenShape shape,
    double liftY = 0.0,
    bool isAnimating = false,
  }) {
    final drawCenter = Offset(center.dx, center.dy + liftY);
    final r = radius;

    // Ground shadow for depth separation from the flat board
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + r * 0.36),
        width: r * 1.95,
        height: r * 1.25,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: isAnimating ? 0.22 : 0.38),
    );

    final path = buildShapePath(drawCenter, r, shape);
    final fillShader = RadialGradient(
      center: const Alignment(-0.32, -0.38),
      radius: 1.05,
      colors: [
        color.tokenLight,
        color.tokenColor,
        color.tokenDeep,
      ],
      stops: const [0.0, 0.56, 1.0],
    ).createShader(Rect.fromCircle(center: drawCenter, radius: r * 1.15));

    // Outer thick dark outline (pops sharply on ivory & yellow squares)
    canvas.drawPath(
      path,
      Paint()
        ..color = darkOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = (r * 0.28).clamp(2.2, 5.2)
        ..strokeJoin = StrokeJoin.round,
    );

    // Bright white collar border (pops sharply on colored start & home squares)
    canvas.drawPath(
      path,
      Paint()
        ..color = whiteCollar
        ..style = PaintingStyle.stroke
        ..strokeWidth = (r * 0.16).clamp(1.3, 3.2)
        ..strokeJoin = StrokeJoin.round,
    );

    // High-contrast jewel-tone fill
    canvas.drawPath(path, Paint()..shader = fillShader);

    // Inner specular highlight & crisp detail mark per shape
    _drawInteriorDetail(canvas, drawCenter, r, shape);
  }

  /// Builds the exact normalized silhouette path for each selectable [TokenShape].
  static Path buildShapePath(Offset c, double r, TokenShape shape) {
    switch (shape) {
      case TokenShape.pawn:
        final p = Path();
        // Rounded board-game pawn / pin silhouette (clearly distinct from flat discs)
        p.moveTo(c.dx - r * 0.78, c.dy + r * 0.88);
        p.quadraticBezierTo(c.dx - r * 0.82, c.dy + r * 0.42, c.dx - r * 0.38, c.dy + r * 0.16);
        p.lineTo(c.dx - r * 0.32, c.dy - r * 0.08);
        p.arcToPoint(
          Offset(c.dx + r * 0.32, c.dy - r * 0.08),
          radius: Radius.circular(r * 0.56),
          largeArc: true,
          clockwise: true,
        );
        p.lineTo(c.dx + r * 0.38, c.dy + r * 0.16);
        p.quadraticBezierTo(c.dx + r * 0.82, c.dy + r * 0.42, c.dx + r * 0.78, c.dy + r * 0.88);
        p.quadraticBezierTo(c.dx, c.dy + r * 1.05, c.dx - r * 0.78, c.dy + r * 0.88);
        p.close();
        return p;

      case TokenShape.diamond:
        return Path()
          ..moveTo(c.dx, c.dy - r * 1.02)
          ..lineTo(c.dx + r * 0.90, c.dy)
          ..lineTo(c.dx, c.dy + r * 1.02)
          ..lineTo(c.dx - r * 0.90, c.dy)
          ..close();

      case TokenShape.shield:
        return Path()
          ..moveTo(c.dx, c.dy - r * 0.96)
          ..lineTo(c.dx + r * 0.88, c.dy - r * 0.62)
          ..lineTo(c.dx + r * 0.78, c.dy + r * 0.18)
          ..quadraticBezierTo(c.dx + r * 0.56, c.dy + r * 0.72, c.dx, c.dy + r * 1.02)
          ..quadraticBezierTo(c.dx - r * 0.56, c.dy + r * 0.72, c.dx - r * 0.78, c.dy + r * 0.18)
          ..lineTo(c.dx - r * 0.88, c.dy - r * 0.62)
          ..close();

      case TokenShape.star:
        const points = 5;
        final outerR = r * 1.05;
        final innerR = r * 0.48;
        final p = Path();
        for (var i = 0; i < points * 2; i++) {
          final rad = i.isEven ? outerR : innerR;
          final a = (i * pi / points) - pi / 2;
          final pt = Offset(c.dx + cos(a) * rad, c.dy + sin(a) * rad);
          if (i == 0) {
            p.moveTo(pt.dx, pt.dy);
          } else {
            p.lineTo(pt.dx, pt.dy);
          }
        }
        p.close();
        return p;

      case TokenShape.hexagon:
        final p = Path();
        for (var i = 0; i < 6; i++) {
          final a = (i * pi / 3) - pi / 2;
          final pt = Offset(c.dx + cos(a) * r * 0.96, c.dy + sin(a) * r * 0.96);
          if (i == 0) {
            p.moveTo(pt.dx, pt.dy);
          } else {
            p.lineTo(pt.dx, pt.dy);
          }
        }
        p.close();
        return p;

      case TokenShape.crown:
        return Path()
          ..moveTo(c.dx - r * 0.88, c.dy + r * 0.76)
          ..lineTo(c.dx - r * 0.98, c.dy - r * 0.44)
          ..lineTo(c.dx - r * 0.40, c.dy + r * 0.02)
          ..lineTo(c.dx, c.dy - r * 0.86)
          ..lineTo(c.dx + r * 0.40, c.dy + r * 0.02)
          ..lineTo(c.dx + r * 0.98, c.dy - r * 0.44)
          ..lineTo(c.dx + r * 0.88, c.dy + r * 0.76)
          ..quadraticBezierTo(c.dx, c.dy + r * 0.96, c.dx - r * 0.88, c.dy + r * 0.76)
          ..close();
    }
  }

  static void _drawInteriorDetail(
    Canvas canvas,
    Offset c,
    double r,
    TokenShape shape,
  ) {
    final gloss = Paint()..color = Colors.white.withValues(alpha: 0.48);
    final rim = Paint()
      ..color = Colors.white.withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (r * 0.09).clamp(0.8, 1.8);

    switch (shape) {
      case TokenShape.pawn:
        // Collar band line
        canvas.drawLine(
          Offset(c.dx - r * 0.38, c.dy + r * 0.08),
          Offset(c.dx + r * 0.38, c.dy + r * 0.08),
          rim,
        );
        // Gloss on pawn head
        canvas.drawCircle(
          Offset(c.dx - r * 0.17, c.dy - r * 0.56),
          r * 0.16,
          gloss,
        );
        break;
      case TokenShape.diamond:
        canvas.drawPath(buildShapePath(c, r * 0.54, TokenShape.diamond), rim);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(c.dx - r * 0.18, c.dy - r * 0.30),
            width: r * 0.34,
            height: r * 0.18,
          ),
          gloss,
        );
        break;
      case TokenShape.shield:
        canvas.drawLine(
          Offset(c.dx, c.dy - r * 0.65),
          Offset(c.dx, c.dy + r * 0.68),
          rim,
        );
        canvas.drawCircle(
          Offset(c.dx - r * 0.28, c.dy - r * 0.32),
          r * 0.13,
          gloss,
        );
        break;
      case TokenShape.star:
        canvas.drawCircle(c, r * 0.24, Paint()..color = Colors.white.withValues(alpha: 0.35));
        canvas.drawCircle(
          Offset(c.dx - r * 0.12, c.dy - r * 0.38),
          r * 0.11,
          gloss,
        );
        break;
      case TokenShape.hexagon:
        canvas.drawPath(buildShapePath(c, r * 0.56, TokenShape.hexagon), rim);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(c.dx - r * 0.20, c.dy - r * 0.30),
            width: r * 0.36,
            height: r * 0.18,
          ),
          gloss,
        );
        break;
      case TokenShape.crown:
        canvas.drawLine(
          Offset(c.dx - r * 0.68, c.dy + r * 0.44),
          Offset(c.dx + r * 0.68, c.dy + r * 0.44),
          rim,
        );
        canvas.drawCircle(Offset(c.dx, c.dy - r * 0.46), r * 0.12, gloss);
        break;
    }
  }
}

/// Small standalone preview widget showing a token in any [TokenShape] & [LudoColor].
class TokenPreviewBadge extends StatelessWidget {
  final LudoColor color;
  final TokenShape shape;
  final double size;

  const TokenPreviewBadge({
    super.key,
    required this.color,
    required this.shape,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _TokenPreviewPainter(color: color, shape: shape),
    );
  }
}

class _TokenPreviewPainter extends CustomPainter {
  final LudoColor color;
  final TokenShape shape;

  _TokenPreviewPainter({required this.color, required this.shape});

  @override
  void paint(Canvas canvas, Size size) {
    TokenPainter.drawToken(
      canvas,
      center: Offset(size.width / 2, size.height / 2),
      radius: size.width * 0.38,
      color: color,
      shape: shape,
    );
  }

  @override
  bool shouldRepaint(covariant _TokenPreviewPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.shape != shape;
}
