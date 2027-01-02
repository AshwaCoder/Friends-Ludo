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

    final badgeColor = seat.isForfeited ? AppTheme.danger : seat.color.primary;
    final rejoinSecs = seat.remainingRejoinSeconds();
    final avatar = Stack(
      alignment: Alignment.center,
      children: [
        if (isSpeaking && !seat.isForfeited)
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
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: seat.isForfeited
                  ? [
                      AppTheme.danger.withValues(alpha: 0.7),
                      const Color(0xFF5A1A1A),
                    ]
                  : [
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
          child: seat.isForfeited
              ? const Icon(Icons.close_rounded, size: 15, color: Colors.white)
              : (seat.kind == PlayerKind.ai
                  ? const Icon(Icons.smart_toy_rounded,
                      size: 15, color: Colors.white)
                  : Text(
                      seat.name.isNotEmpty ? seat.name[0].toUpperCase() : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    )),
        ),
        if (!seat.isConnected && !seat.isForfeited)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: AppTheme.warning,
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
        Text(
          seat.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: seat.isForfeited
                ? AppTheme.textSecondary
                : AppTheme.textPrimary,
            fontSize: 12.5,
            decoration: seat.isForfeited ? TextDecoration.lineThrough : null,
            fontWeight: isCurrentTurn ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (seat.isForfeited)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 0.5),
                decoration: BoxDecoration(
                  color: AppTheme.danger.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: AppTheme.danger.withValues(alpha: 0.75),
                    width: 0.7,
                  ),
                ),
                child: const Text(
                  'LOST',
                  style: TextStyle(
                    color: AppTheme.danger,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                  ),
                ),
              )
            else ...[
              ...List.generate(4, (i) {
                final done = i < finishedCount;
                return Container(
                  width: 6.5,
                  height: 6.5,
                  margin: const EdgeInsets.only(right: 2.5),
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
              if (rejoinSecs != null) ...[
                const SizedBox(width: 2),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: AppTheme.warning.withValues(alpha: 0.7),
                      width: 0.6,
                    ),
                  ),
                  child: Text(
                    '${rejoinSecs}s',
                    style: const TextStyle(
                      color: AppTheme.warning,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
            if (isLocalPlayer && !seat.isForfeited) ...[
              const SizedBox(width: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
                decoration: BoxDecoration(
                  color: AppTheme.brass.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: AppTheme.brass.withValues(alpha: 0.5),
                    width: 0.6,
                  ),
                ),
                child: const Text(
                  'YOU',
                  style: TextStyle(
                    color: AppTheme.brass,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
            if (isSpeaking && !seat.isForfeited) ...[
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
        AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: seat.isForfeited ? 0.62 : 1.0,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: BoxDecoration(
              color: seat.isForfeited
                  ? AppTheme.danger.withValues(alpha: 0.1)
                  : (isCurrentTurn
                      ? AppTheme.surfaceElevated
                      : AppTheme.surface),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: seat.isForfeited
                    ? AppTheme.danger.withValues(alpha: 0.65)
                    : (isSpeaking
                        ? AppTheme.success
                        : (isCurrentTurn
                            ? badgeColor
                            : (rejoinSecs != null
                                ? AppTheme.warning.withValues(alpha: 0.7)
                                : AppTheme.borderSubtle))),
                width: isCurrentTurn || isSpeaking || seat.isForfeited ? 1.8 : 1.0,
              ),
              boxShadow: isCurrentTurn && !seat.isForfeited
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
                  ? [Flexible(child: info), const SizedBox(width: 6), avatar]
                  : [avatar, const SizedBox(width: 6), Flexible(child: info)],
            ),
          ),
        ),
      ],
    );
  }
}
