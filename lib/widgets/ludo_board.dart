import 'dart:math';
import 'package:flutter/material.dart';
import '../models/ludo_board_coords.dart';
import '../models/ludo_types.dart';
import '../theme/app_theme.dart';

class LudoBoard extends StatefulWidget {
  final LudoGameState state;
  final List<int> selectableTokenIds;
  final LudoColor? animatingColor;
  final int? animatingTokenId;
  final int? animatingStep;
  final void Function(int tokenId)? onTokenTap;

  const LudoBoard({
    super.key,
    required this.state,
    this.selectableTokenIds = const [],
    this.animatingColor,
    this.animatingTokenId,
    this.animatingStep,
    this.onTokenTap,
  });

  @override
  State<LudoBoard> createState() => _LudoBoardState();
}

class _LudoBoardState extends State<LudoBoard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  List<_TokenVisual> _computeTokenVisuals(double cellSize) {
    final activeColors = widget.state.activeSeats.map((s) => s.color).toSet();
    final grouped = <String, List<LudoToken>>{};
    final allTokens = <LudoToken>[];

    for (final color in LudoColor.values) {
      if (!activeColors.contains(color)) continue;
      for (final token in widget.state.tokens[color] ?? const []) {
        final effectiveStep =
            (widget.animatingColor == color && widget.animatingTokenId == token.id)
                ? (widget.animatingStep ?? token.step)
                : token.step;
        final effToken = token.copyWith(step: effectiveStep);
        allTokens.add(effToken);
        if (effectiveStep >= 0 && effectiveStep <= 55) {
          final pos =
              LudoBoardCoords.positionFor(color, token.id, effectiveStep);
          final key = '${pos.row.round()}_${pos.col.round()}';
          grouped.putIfAbsent(key, () => []).add(effToken);
        }
      }
    }

    final visuals = <_TokenVisual>[];
    for (final token in allTokens) {
      final isSelectable = token.color == widget.state.currentTurn &&
          widget.selectableTokenIds.contains(token.id);
      final isAnimating = widget.animatingColor == token.color &&
          widget.animatingTokenId == token.id;

      final basePos =
          LudoBoardCoords.positionFor(token.color, token.id, token.step);
      var center = basePos.toCenterOffset(cellSize);
      var scale = 1.0;

      if (token.step >= 0 && token.step <= 55) {
        final key = '${basePos.row.round()}_${basePos.col.round()}';
        final stack = grouped[key] ?? const [];
        if (stack.length > 1) {
          final idx = stack.indexWhere(
              (t) => t.color == token.color && t.id == token.id);
          scale = stack.length == 2 ? 0.78 : 0.68;
          final spread = cellSize * 0.2;
          if (stack.length == 2) {
            center += Offset(idx == 0 ? -spread : spread, idx == 0 ? -spread * 0.45 : spread * 0.45);
          } else {
            final angle = (idx / stack.length) * 2 * pi - pi / 4;
            center += Offset(cos(angle) * spread, sin(angle) * spread);
          }
        }
      } else if (token.isFinished) {
        scale = 0.62;
      } else {
        scale = 1.08;
      }

      visuals.add(_TokenVisual(
        token: token,
        center: center,
        radius: cellSize * 0.36 * scale,
        isSelectable: isSelectable,
        isAnimating: isAnimating,
      ));
    }

    // Draw selectable & animating tokens on top so they are easy to see & tap.
    visuals.sort((a, b) {
      final aPri = (a.isAnimating ? 2 : 0) + (a.isSelectable ? 1 : 0);
      final bPri = (b.isAnimating ? 2 : 0) + (b.isSelectable ? 1 : 0);
      return aPri.compareTo(bPri);
    });
    return visuals;
  }

  void _handleTapUp(TapUpDetails details, double boardSize) {
    if (widget.selectableTokenIds.isEmpty || widget.onTokenTap == null) return;
    final cellSize = boardSize / 15.0;
    final visuals = _computeTokenVisuals(cellSize);
    final tap = details.localPosition;

    _TokenVisual? best;
    var bestDist = double.infinity;
    final hitRadius = cellSize * 0.85;

    for (final v in visuals) {
      if (!v.isSelectable) continue;
      final d = (v.center - tap).distance;
      if (d <= hitRadius && d < bestDist) {
        bestDist = d;
        best = v;
      }
    }

    if (best != null) {
      widget.onTokenTap!(best.token.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFE0BE75),
              Color(0xFFB5893D),
              Color(0xFF8E6726),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: AppTheme.brass.withValues(alpha: 0.12),
              blurRadius: 10,
              spreadRadius: 1,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final boardSize = constraints.maxWidth;
              final cellSize = boardSize / 15.0;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _handleTapUp(d, boardSize),
                child: AnimatedBuilder(
                  animation: _pulseCtrl,
                  builder: (context, _) {
                    final visuals = _computeTokenVisuals(cellSize);
                    return CustomPaint(
                      size: Size.square(boardSize),
                      painter: _LudoBoardPainter(
                        state: widget.state,
                        visuals: visuals,
                        pulse: _pulseCtrl.value,
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TokenVisual {
  final LudoToken token;
  final Offset center;
  final double radius;
  final bool isSelectable;
  final bool isAnimating;

  const _TokenVisual({
    required this.token,
    required this.center,
    required this.radius,
    required this.isSelectable,
    required this.isAnimating,
  });
}

class _LudoBoardPainter extends CustomPainter {
  final LudoGameState state;
  final List<_TokenVisual> visuals;
  final double pulse;

  _LudoBoardPainter({
    required this.state,
    required this.visuals,
    required this.pulse,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.width / 15.0;

    // Warm ivory base
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppTheme.ivory,
    );

    // Subtle track grid lines
    final gridPaint = Paint()
      ..color = const Color(0xFFD5C8B3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;

    for (final pos in LudoBoardCoords.outerTrack) {
      final rect = Rect.fromLTWH(pos.col * c, pos.row * c, c, c);
      canvas.drawRect(rect, gridPaint);
    }

    // Color home stretches
    for (final color in LudoColor.values) {
      final stretch = LudoBoardCoords.homeStretch[color]!;
      for (final pos in stretch) {
        final rect = Rect.fromLTWH(pos.col * c, pos.row * c, c, c);
        canvas.drawRect(rect, Paint()..color = color.primary);
        canvas.drawRect(
          rect,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.9,
        );
      }
    }

    // Color start squares + subtle directional arrows
    for (final color in LudoColor.values) {
      final pos = LudoBoardCoords.outerTrack[color.startTrackIndex];
      final rect = Rect.fromLTWH(pos.col * c, pos.row * c, c, c);
      canvas.drawRect(rect, Paint()..color = color.primary);
      canvas.drawRect(
        rect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      _drawStar(
        canvas,
        rect.center,
        c * 0.31,
        Colors.white.withValues(alpha: 0.85),
        Colors.transparent,
      );
    }

    // Home entry gate chevrons
    _drawEntryArrow(canvas, LudoBoardCoords.outerTrack[50].toCenterOffset(c), c, 0, LudoColor.red.primary);
    _drawEntryArrow(canvas, LudoBoardCoords.outerTrack[11].toCenterOffset(c), c, pi / 2, LudoColor.green.primary);
    _drawEntryArrow(canvas, LudoBoardCoords.outerTrack[24].toCenterOffset(c), c, pi, LudoColor.yellow.primary);
    _drawEntryArrow(canvas, LudoBoardCoords.outerTrack[37].toCenterOffset(c), c, -pi / 2, LudoColor.blue.primary);

    // Safe star squares
    if (state.rules.safeStarsEnabled) {
      for (final idx in LudoBoardCoords.starTrackIndices) {
        final center = LudoBoardCoords.outerTrack[idx].toCenterOffset(c);
        canvas.drawCircle(
          center,
          c * 0.38,
          Paint()..color = const Color(0xFFEDE2CE),
        );
        _drawStar(
          canvas,
          center,
          c * 0.31,
          const Color(0xFFA88A52),
          const Color(0xFF7B6132),
        );
      }
    }

    // 4 Yards
    for (final color in LudoColor.values) {
      _drawYard(canvas, color, c);
    }

    // Center 4-triangle jewel home
    _drawCenterHome(canvas, c);

    // Outer subtle border
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = const Color(0xFF7F5C22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Tokens
    for (final v in visuals) {
      _drawToken(canvas, v);
    }
  }

  void _drawYard(Canvas canvas, LudoColor color, double c) {
    final (r0, c0) = LudoBoardCoords.yardOrigin(color);
    final yardRect = Rect.fromLTWH(c0 * c, r0 * c, 6 * c, 6 * c);
    final isTurn = state.currentTurn == color && state.phase != TurnPhase.gameOver;
    final isActive = state.seatFor(color).isActive;

    final yardPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isActive
            ? [
                color.primary,
                Color.lerp(color.primary, color.deep, 0.25)!,
              ]
            : [
                color.primary.withValues(alpha: 0.32),
                color.deep.withValues(alpha: 0.32),
              ],
      ).createShader(yardRect);
    canvas.drawRect(yardRect, yardPaint);

    // Subtle turn glow frame around current player's yard
    if (isTurn) {
      canvas.drawRect(
        yardRect.deflate(1.5),
        Paint()
          ..color = AppTheme.ivory.withValues(alpha: 0.45 + 0.4 * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
    }

    // Recessed ivory inner tray
    final trayRect = yardRect.deflate(c * 0.85);
    final trayRRect =
        RRect.fromRectAndRadius(trayRect, Radius.circular(c * 0.55));
    canvas.drawRRect(
      trayRRect.shift(const Offset(0, 2)),
      Paint()..color = Colors.black.withValues(alpha: 0.16),
    );
    canvas.drawRRect(trayRRect, Paint()..color = AppTheme.ivory);
    canvas.drawRRect(
      trayRRect,
      Paint()
        ..color = color.deep.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // 4 recessed token sockets
    for (final slot in LudoBoardCoords.yardSlots(color)) {
      final center = slot.toCenterOffset(c);
      canvas.drawCircle(
        center,
        c * 0.56,
        Paint()
          ..color = isActive
              ? color.light
              : const Color(0xFFE5DDD0),
      );
      canvas.drawCircle(
        center,
        c * 0.56,
        Paint()
          ..color = color.primary.withValues(alpha: isActive ? 0.55 : 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  void _drawCenterHome(Canvas canvas, double c) {
    final rect = Rect.fromLTWH(6 * c, 6 * c, 3 * c, 3 * c);
    final center = rect.center;

    void tri(Offset a, Offset b, Color col) {
      final p = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..close();
      canvas.drawPath(p, Paint()..color = col);
      canvas.drawPath(
        p,
        Paint()
          ..color = AppTheme.ivory.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }

    tri(rect.topLeft, rect.bottomLeft, LudoColor.red.primary);
    tri(rect.topLeft, rect.topRight, LudoColor.green.primary);
    tri(rect.topRight, rect.bottomRight, LudoColor.yellow.primary);
    tri(rect.bottomRight, rect.bottomLeft, LudoColor.blue.primary);

    // Center brass jewel medallion
    canvas.drawCircle(
      center,
      c * 0.42,
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );
    canvas.drawCircle(
      center,
      c * 0.36,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFF6DF9F), Color(0xFFC5963F)],
        ).createShader(Rect.fromCircle(center: center, radius: c * 0.36)),
    );
    _drawStar(canvas, center, c * 0.22, AppTheme.ivory, Colors.transparent);
  }

  void _drawEntryArrow(
    Canvas canvas,
    Offset center,
    double c,
    double angle,
    Color color,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final s = c * 0.24;
    final path = Path()
      ..moveTo(-s * 0.7, -s * 0.85)
      ..lineTo(s * 0.9, 0)
      ..lineTo(-s * 0.7, s * 0.85)
      ..lineTo(-s * 0.25, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.85));
    canvas.restore();
  }

  void _drawStar(
    Canvas canvas,
    Offset center,
    double outerR,
    Color fill,
    Color stroke,
  ) {
    const points = 5;
    final innerR = outerR * 0.46;
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final r = i.isEven ? outerR : innerR;
      final a = (i * pi / points) - pi / 2;
      final p = Offset(center.dx + cos(a) * r, center.dy + sin(a) * r);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = fill);
    if (stroke.a > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7,
      );
    }
  }

  void _drawToken(Canvas canvas, _TokenVisual v) {
    final c = v.center;
    final r = v.radius;
    final lift = v.isAnimating ? -r * 0.45 : (v.isSelectable ? -r * 0.14 * pulse : 0.0);
    final drawCenter = Offset(c.dx, c.dy + lift);

    // Pulsing selection halo for legal movable tokens
    if (v.isSelectable) {
      final haloR = r * (1.28 + 0.28 * pulse);
      canvas.drawCircle(
        c,
        haloR,
        Paint()
          ..color = v.token.color.primary.withValues(alpha: 0.35 - 0.18 * pulse)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        c,
        r * (1.16 + 0.18 * pulse),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.92)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // Soft ground shadow
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy + r * 0.28),
        width: r * 1.9,
        height: r * 1.35,
      ),
      Paint()..color = Colors.black.withValues(alpha: v.isAnimating ? 0.22 : 0.32),
    );

    // Outer white porcelain rim
    canvas.drawCircle(drawCenter, r, Paint()..color = const Color(0xFFFFFDF8));
    canvas.drawCircle(
      drawCenter,
      r,
      Paint()
        ..color = v.token.color.deep.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // 3D glossy colored dome
    final innerR = r * 0.78;
    final domeRect = Rect.fromCircle(center: drawCenter, radius: innerR);
    canvas.drawCircle(
      drawCenter,
      innerR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.35),
          radius: 0.95,
          colors: [
            Color.lerp(v.token.color.primary, Colors.white, 0.38)!,
            v.token.color.primary,
            v.token.color.deep,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(domeRect),
    );

    // Inner crown ring
    canvas.drawCircle(
      drawCenter,
      innerR * 0.5,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    // Specular glaze highlight
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(drawCenter.dx - innerR * 0.3, drawCenter.dy - innerR * 0.32),
        width: innerR * 0.52,
        height: innerR * 0.3,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.52),
    );
  }

  @override
  bool shouldRepaint(covariant _LudoBoardPainter oldDelegate) => true;
}
