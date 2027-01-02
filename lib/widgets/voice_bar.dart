import 'package:flutter/material.dart';
import '../audio/voice_service.dart';
import '../theme/app_theme.dart';

class VoiceBar extends StatelessWidget {
  final VoiceService voice;
  final bool isNetworkGame;
  final int unreadChatCount;
  final VoidCallback onOpenChat;

  const VoiceBar({
    super.key,
    required this.voice,
    required this.isNetworkGame,
    required this.unreadChatCount,
    required this.onOpenChat,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final isPtt = voice.talkMode == TalkMode.pushToTalk;
        final transmitting = voice.isTransmitting;
        final status = isNetworkGame ? voice.statusMessage : null;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (status != null && status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: status.toLowerCase().contains('denied') ||
                            status.toLowerCase().contains('error') ||
                            status.toLowerCase().contains('could not')
                        ? AppTheme.danger
                        : AppTheme.brass,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.borderSubtle),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  if (isNetworkGame) ...[
                    // Deafen / Audio toggle
                    _IconToggle(
                      icon: voice.isDeafened
                          ? Icons.headset_off_rounded
                          : (voice.speakerOn
                              ? Icons.volume_up_rounded
                              : Icons.hearing_rounded),
                      active: !voice.isDeafened,
                      tooltip: voice.isDeafened ? 'Audio muted' : 'Audio on',
                      onTap: () => voice.toggleDeafen(),
                    ),
                    const SizedBox(width: 6),
                    // Talk Mode chip (PTT vs OPEN)
                    GestureDetector(
                      onTap: () => voice.setTalkMode(
                        isPtt ? TalkMode.openMic : TalkMode.pushToTalk,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 7),
                        decoration: BoxDecoration(
                          color: isPtt
                              ? AppTheme.bgMid
                              : AppTheme.success.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isPtt
                                ? AppTheme.borderSubtle
                                : AppTheme.success.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Text(
                          isPtt ? 'PTT' : 'OPEN',
                          style: TextStyle(
                            color: isPtt ? AppTheme.brass : AppTheme.success,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Main Talk button (Listener for instant zero-delay PTT, Tap for Open Mic)
                    Expanded(
                      child: isPtt
                          ? Listener(
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: (_) => voice.setPttPressed(true),
                              onPointerUp: (_) => voice.setPttPressed(false),
                              onPointerCancel: (_) => voice.setPttPressed(false),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 90),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: transmitting
                                      ? AppTheme.success
                                      : AppTheme.surfaceElevated,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: transmitting
                                        ? Colors.white70
                                        : AppTheme.borderSubtle,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      transmitting
                                          ? Icons.mic_rounded
                                          : Icons.mic_none_rounded,
                                      size: 18,
                                      color: transmitting
                                          ? AppTheme.bgDark
                                          : AppTheme.ivory,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      transmitting
                                          ? 'Speaking...'
                                          : 'Hold to Talk',
                                      style: TextStyle(
                                        color: transmitting
                                            ? AppTheme.bgDark
                                            : AppTheme.ivory,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (transmitting) ...[
                                      const SizedBox(width: 6),
                                      _LevelDot(level: voice.localLevel),
                                    ],
                                  ],
                                ),
                              ),
                            )
                          : GestureDetector(
                              onTap: () => voice.toggleMute(),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 120),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: voice.isMuted || !voice.isActive
                                      ? AppTheme.surfaceElevated
                                      : (transmitting
                                          ? AppTheme.success
                                          : AppTheme.success
                                              .withValues(alpha: 0.2)),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: voice.isMuted || !voice.isActive
                                        ? AppTheme.borderSubtle
                                        : AppTheme.success,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      voice.isMuted || !voice.isActive
                                          ? Icons.mic_off_rounded
                                          : Icons.mic_rounded,
                                      size: 18,
                                      color: voice.isMuted || !voice.isActive
                                          ? AppTheme.textSecondary
                                          : (transmitting
                                              ? AppTheme.bgDark
                                              : AppTheme.success),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      voice.isMuted || !voice.isActive
                                          ? 'Tap to Unmute'
                                          : (transmitting
                                              ? 'Speaking...'
                                              : 'Mic Live'),
                                      style: TextStyle(
                                        color: voice.isMuted || !voice.isActive
                                            ? AppTheme.textSecondary
                                            : (transmitting
                                                ? AppTheme.bgDark
                                                : AppTheme.success),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (!voice.isMuted && voice.isActive) ...[
                                      const SizedBox(width: 6),
                                      _LevelDot(level: voice.localLevel),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: 8),
                  ] else ...[
                    Expanded(
                      child: Row(
                        children: const [
                          Icon(Icons.forum_outlined,
                              size: 17, color: AppTheme.textSecondary),
                          SizedBox(width: 7),
                          Text(
                            'Pass & Play banter & emotes',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  // Chat Drawer Trigger
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _IconToggle(
                        icon: Icons.chat_bubble_rounded,
                        active: true,
                        accentColor: AppTheme.brass,
                        tooltip: 'Open chat',
                        onTap: onOpenChat,
                      ),
                      if (unreadChatCount > 0)
                        Positioned(
                          right: -4,
                          top: -4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppTheme.redPrimary,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: AppTheme.surface, width: 1.5),
                            ),
                            child: Text(
                              unreadChatCount > 9 ? '9+' : '$unreadChatCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LevelDot extends StatelessWidget {
  final double level;

  const _LevelDot({required this.level});

  @override
  Widget build(BuildContext context) {
    final norm = level.clamp(0.0, 1.0);
    return Container(
      width: 24,
      height: 6,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: norm < 0.12 ? 0.12 : norm,
        child: Container(
          decoration: BoxDecoration(
            color: AppTheme.ivory,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }
}

class _IconToggle extends StatelessWidget {
  final IconData icon;
  final bool active;
  final Color? accentColor;
  final String tooltip;
  final VoidCallback onTap;

  const _IconToggle({
    required this.icon,
    required this.active,
    this.accentColor,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? (accentColor ?? AppTheme.ivory) : AppTheme.textSecondary;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppTheme.bgMid,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active && accentColor != null
                  ? accentColor!.withValues(alpha: 0.55)
                  : AppTheme.borderSubtle,
            ),
          ),
          child: Icon(icon, size: 19, color: fg),
        ),
      ),
    );
  }
}
