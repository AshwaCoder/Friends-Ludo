import 'dart:math';
import 'package:flutter/material.dart';
import '../models/ludo_board_coords.dart';
import '../models/ludo_types.dart';
import '../services/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/token_painter.dart';
import 'game_screen.dart';
import 'offline_setup_screen.dart';
import 'online_lobby_screen.dart';
import 'p2p_lobby_screen.dart';
import 'stats_rules_sheets.dart';

class HomeScreen extends StatelessWidget {
  final SessionController session;

  const HomeScreen({super.key, required this.session});

  void _editName(BuildContext context) {
    final ctrl = TextEditingController(text: session.playerName);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Your Player Name'),
        content: TextField(
          controller: ctrl,
          maxLength: 16,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Enter nickname'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              session.updatePlayerName(ctrl.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final hasResume = session.savedOfflineGame != null;
        return Scaffold(
          body: Container(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.55),
                radius: 1.25,
                colors: [
                  Color(0xFF33261E),
                  AppTheme.bgMid,
                  AppTheme.bgDark,
                ],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Column(
                  children: [
                    // Top bar with player chip + sound toggle
                    Row(
                      children: [
                        InkWell(
                          onTap: () => _editName(context),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppTheme.borderSubtle),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CircleAvatar(
                                  radius: 10,
                                  backgroundColor: AppTheme.brass,
                                  child: Icon(Icons.person_rounded,
                                      size: 13, color: AppTheme.bgDark),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  session.playerName,
                                  style: const TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.edit_rounded,
                                    size: 13, color: AppTheme.textSecondary),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Ludo Coins badge
                        InkWell(
                          onTap: () => StatsRulesSheets.showCoinInfo(
                            context,
                            coins: session.coins,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: AppTheme.brass.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: AppTheme.brass.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.monetization_on_rounded,
                                  size: 16,
                                  color: AppTheme.yellowPrimary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${session.coins}',
                                  style: const TextStyle(
                                    color: AppTheme.ivory,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: session.toggleSound,
                          tooltip: session.sound.enabled
                              ? 'Mute sounds'
                              : 'Enable sounds',
                          style: IconButton.styleFrom(
                            backgroundColor: AppTheme.surface,
                            side: const BorderSide(color: AppTheme.borderSubtle),
                          ),
                          icon: Icon(
                            session.sound.enabled
                                ? Icons.volume_up_rounded
                                : Icons.volume_off_rounded,
                            color: session.sound.enabled
                                ? AppTheme.brass
                                : AppTheme.textSecondary,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(flex: 1),
                    // Emblem & Title
                    _LudoEmblem(size: 112, tokenShape: session.tokenShape),
                    const SizedBox(height: 16),
                    const Text(
                      'Friends Ludo',
                      style: TextStyle(
                        color: AppTheme.ivory,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Offline • Nearby P2P • Online • Live Talk',
                      style: TextStyle(
                        color: AppTheme.brass,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const Spacer(flex: 1),
                    // Resume saved game
                    if (hasResume) ...[
                      _ModeCard(
                        icon: Icons.play_circle_fill_rounded,
                        iconColor: AppTheme.success,
                        title: 'Resume Offline Game',
                        subtitle:
                            'Turn ${session.savedOfflineGame!.turnNumber} • ${session.savedOfflineGame!.seatFor(session.savedOfflineGame!.currentTurn).name}\'s turn',
                        highlight: true,
                        onTap: () async {
                          final nav = Navigator.of(context);
                          await session.resumeOfflineGame();
                          if (session.gameState == null) return;
                          nav.push(
                            MaterialPageRoute<void>(
                              builder: (_) => GameScreen(session: session),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    // 3 Primary Modes
                    _ModeCard(
                      icon: Icons.people_alt_rounded,
                      iconColor: AppTheme.yellowPrimary,
                      title: 'Play Offline',
                      subtitle: 'Earn 100 / 200 / 300 coins vs CPU or Pass & Play',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => OfflineSetupScreen(session: session),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ModeCard(
                      icon: Icons.wifi_tethering_rounded,
                      iconColor: AppTheme.greenPrimary,
                      title: 'P2P Nearby (No Internet)',
                      subtitle: 'No coins • Hotspot/Wi-Fi • live voice',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => P2pLobbyScreen(session: session),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ModeCard(
                      icon: Icons.public_rounded,
                      iconColor: AppTheme.bluePrimary,
                      title: 'Play Online',
                      subtitle: 'Bet coins with friends • voice & 1-min rejoin',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => OnlineLobbyScreen(session: session),
                        ),
                      ),
                    ),
                    const Spacer(flex: 1),
                    // Bottom utility links
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _UtilityButton(
                          icon: Icons.bar_chart_rounded,
                          label: 'Stats',
                          onTap: () => StatsRulesSheets.showStats(
                            context,
                            session.stats,
                            coins: session.coins,
                          ),
                        ),
                        const SizedBox(width: 14),
                        _UtilityButton(
                          icon: Icons.menu_book_rounded,
                          label: 'Rules',
                          onTap: () => StatsRulesSheets.showRules(context),
                        ),
                        const SizedBox(width: 14),
                        _UtilityButton(
                          icon: Icons.mic_rounded,
                          label: 'Voice',
                          onTap: () => StatsRulesSheets.showVoiceTips(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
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

class _ModeCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool highlight;
  final VoidCallback onTap;

  const _ModeCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.highlight = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: BoxDecoration(
            color: highlight ? AppTheme.surfaceElevated : AppTheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: highlight
                  ? AppTheme.success.withValues(alpha: 0.65)
                  : AppTheme.borderSubtle,
              width: highlight ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: iconColor.withValues(alpha: 0.4)),
                ),
                child: Icon(icon, color: iconColor, size: 25),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppTheme.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _UtilityButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _UtilityButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: AppTheme.textSecondary,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppTheme.borderSubtle),
        ),
      ),
      icon: Icon(icon, size: 17, color: AppTheme.brass),
      label: Text(
        label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _LudoEmblem extends StatelessWidget {
  final double size;
  final TokenShape tokenShape;
  const _LudoEmblem({required this.size, required this.tokenShape});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE5C47B), Color(0xFFA77F34)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: CustomPaint(
          size: Size.square(size - 10),
          painter: _MiniLudoBoardPainter(tokenShape: tokenShape),
        ),
      ),
    );
  }
}

class _MiniLudoBoardPainter extends CustomPainter {
  final TokenShape tokenShape;
  _MiniLudoBoardPainter({required this.tokenShape});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.width / 15.0;
    canvas.drawRect(Offset.zero & size, Paint()..color = AppTheme.ivory);

    // Track grid
    final grid = Paint()
      ..color = const Color(0xFFCBBEA8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;
    for (final pos in LudoBoardCoords.outerTrack) {
      canvas.drawRect(Rect.fromLTWH(pos.col * c, pos.row * c, c, c), grid);
    }

    // Home stretches & start blocks
    for (final color in LudoColor.values) {
      for (final pos in LudoBoardCoords.homeStretch[color]!) {
        canvas.drawRect(
          Rect.fromLTWH(pos.col * c, pos.row * c, c, c),
          Paint()..color = color.primary,
        );
      }
      final start = LudoBoardCoords.outerTrack[color.startTrackIndex];
      final startRect = Rect.fromLTWH(start.col * c, start.row * c, c, c);
      canvas.drawRect(startRect, Paint()..color = color.primary);
      _star(canvas, startRect.center, c * 0.34, Colors.white);
    }

    // Black safe stars
    for (final idx in LudoBoardCoords.starTrackIndices) {
      final center = LudoBoardCoords.outerTrack[idx].toCenterOffset(c);
      _star(canvas, center, c * 0.34, const Color(0xFF161412));
    }

    // 4 yards
    for (final color in LudoColor.values) {
      final (r0, c0) = LudoBoardCoords.yardOrigin(color);
      final yardRect = Rect.fromLTWH(c0 * c, r0 * c, 6 * c, 6 * c);
      canvas.drawRect(yardRect, Paint()..color = color.primary);
      final tray = RRect.fromRectAndRadius(
        yardRect.deflate(c * 0.9),
        Radius.circular(c * 0.5),
      );
      canvas.drawRRect(tray, Paint()..color = AppTheme.ivory);
      for (final slot in LudoBoardCoords.yardSlots(color)) {
        canvas.drawCircle(
          slot.toCenterOffset(c),
          c * 0.52,
          Paint()..color = color.light,
        );
      }
    }

    // Center 4-triangle home
    final rect = Rect.fromLTWH(6 * c, 6 * c, 3 * c, 3 * c);
    final mid = rect.center;
    void tri(Offset a, Offset b, Color col) {
      final p = Path()
        ..moveTo(mid.dx, mid.dy)
        ..lineTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..close();
      canvas.drawPath(p, Paint()..color = col);
    }
    tri(rect.topLeft, rect.bottomLeft, LudoColor.red.primary);
    tri(rect.topLeft, rect.topRight, LudoColor.green.primary);
    tri(rect.topRight, rect.bottomRight, LudoColor.yellow.primary);
    tri(rect.bottomRight, rect.bottomLeft, LudoColor.blue.primary);

    // 1 token per player at each player's starting square!
    for (final color in LudoColor.values) {
      final startCenter =
          LudoBoardCoords.outerTrack[color.startTrackIndex].toCenterOffset(c);
      TokenPainter.drawToken(
        canvas,
        center: startCenter,
        radius: c * 0.62,
        color: color,
        shape: tokenShape,
      );
    }
  }

  void _star(Canvas canvas, Offset center, double outerR, Color fill) {
    const points = 5;
    final innerR = outerR * 0.45;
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
  }

  @override
  bool shouldRepaint(covariant _MiniLudoBoardPainter oldDelegate) =>
      oldDelegate.tokenShape != tokenShape;
}
