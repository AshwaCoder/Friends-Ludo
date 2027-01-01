import 'package:flutter/material.dart';
import '../models/emoji_pop.dart';
import '../models/ludo_board_coords.dart';
import '../models/ludo_types.dart';
import '../theme/app_theme.dart';

/// Displays bouncy floating emoji bursts directly over the player corner
/// when someone rolls a 6 (excitement) or gets a token captured (sad).
class EmojiPopOverlay extends StatelessWidget {
  final List<EmojiPopEvent> pops;
  final LudoColor bottomLeftColor;

  const EmojiPopOverlay({
    super.key,
    required this.pops,
    required this.bottomLeftColor,
  });

  Alignment _alignmentFor(LudoColor color) {
    final corners = LudoBoardCoords.cornerColorsFor(bottomLeftColor);
    if (color == corners.topLeft) return const Alignment(-0.78, -0.58);
    if (color == corners.topRight) return const Alignment(0.78, -0.58);
    if (color == corners.bottomLeft) return const Alignment(-0.78, 0.42);
    return const Alignment(0.78, 0.42);
  }

  @override
  Widget build(BuildContext context) {
    if (pops.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: Stack(
        children: pops.map((pop) {
          return Align(
            key: ValueKey(pop.id),
            alignment: _alignmentFor(pop.color),
            child: _SingleEmojiBurst(pop: pop),
          );
        }).toList(),
      ),
    );
  }
}

class _SingleEmojiBurst extends StatefulWidget {
  final EmojiPopEvent pop;

  const _SingleEmojiBurst({required this.pop});

  @override
  State<_SingleEmojiBurst> createState() => _SingleEmojiBurstState();
}

class _SingleEmojiBurstState extends State<_SingleEmojiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.pop.isSad ? AppTheme.danger : AppTheme.brass;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final t = _ctrl.value;
        // Elastic pop in (0..0.28), hold (0.28..0.68), drift up & fade out (0.68..1.0)
        final scale = t < 0.28
            ? Curves.elasticOut.transform((t / 0.28).clamp(0.0, 1.0)) * 1.15
            : 1.0;
        final opacity = t < 0.68 ? 1.0 : ((1.0 - t) / 0.32).clamp(0.0, 1.0);
        final dy = -48.0 * Curves.easeOut.transform(t);

        return Transform.translate(
          offset: Offset(0, dy),
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: scale.clamp(0.05, 1.4),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.bgDark.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.85),
                    width: 1.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.35),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.pop.emoji,
                      style: const TextStyle(fontSize: 34, height: 1.05),
                    ),
                    if (widget.pop.tag != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        widget.pop.tag!,
                        style: TextStyle(
                          color: accent,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
