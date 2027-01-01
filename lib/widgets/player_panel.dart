import 'package:flutter/material.dart';
import '../models/chat_message.dart';
import '../models/ludo_types.dart';
import '../theme/app_theme.dart';

class PlayerPanel extends StatelessWidget {
  final PlayerSeat seat;
  final int finishedCount;
  final bool isCurrentTurn;
  final bool isLocalPlayer;
  final bool isSpeaking;
  final ChatMessage? bubble;
  final bool alignRight;

  const PlayerPanel({
    super.key,
    required this.seat,
    required this.finishedCount,
    required this.isCurrentTurn,
    required this.isLocalPlayer,
    this.isSpeaking = false,
    this.bubble,
    this.alignRight = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!seat.isActive) {
      return const SizedBox(height: 52);
    }

    final badgeColor = seat.color.primary;
    final avatar = Stack(
      alignment: Alignment.center,
      children: [
        if (isSpeaking)
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.success.withValues(alpha: 0.25),
              border: Border.all(color: AppTheme.success, width: 2),
            ),
          ),
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(badgeColor, Colors.white, 0.22)!,
                seat.color.deep,
              ],
            ),
            border: Border.all(
              color: isCurrentTurn ? AppTheme.ivory : Colors.white24,
              width: isCurrentTurn ? 2 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: seat.kind == PlayerKind.ai
              ? const Icon(Icons.smart_toy_rounded, size: 16, color: Colors.white)
              : Text(
                  seat.name.isNotEmpty ? seat.name[0].toUpperCase() : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
        ),
        if (!seat.isConnected)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: AppTheme.danger,
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.bgDark, width: 1.5),
              ),
            ),
          ),
      ],
    );

    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                seat.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 12.5,
                  fontWeight: isCurrentTurn ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            if (isLocalPlayer) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: AppTheme.brass.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'YOU',
                  style: TextStyle(
                    color: AppTheme.brass,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ...List.generate(4, (i) {
              final done = i < finishedCount;
              return Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? badgeColor : AppTheme.borderSubtle,
                  border: Border.all(
                    color: done ? AppTheme.ivory : Colors.transparent,
                    width: 0.8,
                  ),
                ),
              );
            }),
            if (isSpeaking) ...[
              const SizedBox(width: 2),
              const Icon(Icons.graphic_eq_rounded,
                  size: 13, color: AppTheme.success),
            ],
          ],
        ),
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (bubble != null)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            constraints: const BoxConstraints(maxWidth: 155),
            decoration: BoxDecoration(
              color: AppTheme.ivory,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Text(
              bubble!.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.bgDark,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: isCurrentTurn ? AppTheme.surfaceElevated : AppTheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSpeaking
                  ? AppTheme.success
                  : (isCurrentTurn ? badgeColor : AppTheme.borderSubtle),
              width: isCurrentTurn || isSpeaking ? 1.8 : 1.0,
            ),
            boxShadow: isCurrentTurn
                ? [
                    BoxShadow(
                      color: badgeColor.withValues(alpha: 0.25),
                      blurRadius: 12,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: alignRight
                ? [Flexible(child: info), const SizedBox(width: 8), avatar]
                : [avatar, const SizedBox(width: 8), Flexible(child: info)],
          ),
        ),
      ],
    );
  }
}
