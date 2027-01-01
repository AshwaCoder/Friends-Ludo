import 'package:flutter/material.dart';
import '../models/ludo_types.dart';
import '../theme/app_theme.dart';

/// Shared colour-picker swatch bar for P2P and Online lobbies.
/// Disables only seats currently occupied by ANOTHER human player.
class LobbyColorPicker extends StatelessWidget {
  final List<PlayerSeat> seats;
  final LudoColor? myColor;
  final String localPeerId;
  final String playerName;
  final ValueChanged<LudoColor> onPickColor;

  const LobbyColorPicker({
    super.key,
    required this.seats,
    required this.myColor,
    required this.localPeerId,
    required this.playerName,
    required this.onPickColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$playerName (Bottom-Left)',
          style: const TextStyle(
            color: AppTheme.brass,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: LudoColor.values.map((color) {
            PlayerSeat? seat;
            for (final s in seats) {
              if (s.color == color) {
                seat = s;
                break;
              }
            }
            final isMine = myColor == color ||
                (seat?.peerId != null && seat!.peerId == localPeerId);
            final takenByOtherHuman = seat != null &&
                seat.kind == PlayerKind.human &&
                !isMine;
            final isBot = seat != null && seat.kind == PlayerKind.ai;

            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(
                  onTap: takenByOtherHuman || isMine
                      ? null
                      : () => onPickColor(color),
                  borderRadius: BorderRadius.circular(14),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: takenByOtherHuman ? 0.42 : 1.0,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: isMine
                            ? color.primary.withValues(alpha: 0.24)
                            : AppTheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isMine
                              ? AppTheme.brass
                              : color.primary.withValues(alpha: 0.4),
                          width: isMine ? 2.0 : 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color.primary,
                              border: Border.all(
                                color: isMine ? AppTheme.ivory : Colors.white24,
                                width: isMine ? 2.0 : 1.0,
                              ),
                            ),
                            child: isMine
                                ? const Icon(Icons.check_rounded,
                                    size: 15, color: Colors.white)
                                : (takenByOtherHuman
                                    ? const Icon(Icons.lock_rounded,
                                        size: 12, color: Colors.white)
                                    : (isBot
                                        ? const Icon(Icons.smart_toy_rounded,
                                            size: 13, color: Colors.white)
                                        : null)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            color.label,
                            style: TextStyle(
                              color: isMine
                                  ? AppTheme.ivory
                                  : AppTheme.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

/// Compact pill badge used in lobby seat lists (YOU / HOST / BOT).
class LobbySeatBadge extends StatelessWidget {
  final String label;
  final Color color;

  const LobbySeatBadge({
    super.key,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 5),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.55), width: 0.7),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
