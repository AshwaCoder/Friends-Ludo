import 'package:flutter/material.dart';
import '../models/ludo_types.dart';
import '../services/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_drawer.dart';
import '../widgets/confetti_overlay.dart';
import '../widgets/dice_widget.dart';
import '../widgets/ludo_board.dart';
import '../widgets/player_panel.dart';
import '../widgets/voice_bar.dart';
import 'stats_rules_sheets.dart';

class GameScreen extends StatelessWidget {
  final SessionController session;

  const GameScreen({super.key, required this.session});

  Future<bool> _confirmLeave(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Leave Match?'),
        content: Text(
          session.isNetworkGame
              ? 'You will disconnect from this room and voice chat.'
              : 'Your offline match is auto-saved so you can resume anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Stay'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (result == true) {
      await session.leaveSession();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final state = session.gameState;
        if (state == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final currentSeat = state.seatFor(state.currentTurn);
        final diceValue = session.isRollingDice
            ? session.rollingDiceValue
            : (state.lastDiceValue ?? session.rollingDiceValue);
        final isGameOver = state.phase == TurnPhase.gameOver;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final nav = Navigator.of(context);
            final leave = await _confirmLeave(context);
            if (leave) nav.pop();
          },
          child: Scaffold(
            body: Stack(
              children: [
                Container(
                  decoration: const BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -0.15),
                      radius: 1.2,
                      colors: [
                        Color(0xFF2D221B),
                        AppTheme.bgMid,
                        AppTheme.bgDark,
                      ],
                    ),
                  ),
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      child: Column(
                        children: [
                          // Top compact toolbar
                          Row(
                            children: [
                              IconButton(
                                onPressed: () async {
                                  final nav = Navigator.of(context);
                                  final leave = await _confirmLeave(context);
                                  if (leave) nav.pop();
                                },
                                icon: const Icon(Icons.arrow_back_rounded,
                                    color: AppTheme.ivory),
                              ),
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: AppTheme.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: AppTheme.borderSubtle),
                                ),
                                child: Text(
                                  session.isNetworkGame &&
                                          session.roomCode != null
                                      ? '${session.mode.label} • ${session.roomCode}'
                                      : '${session.mode.label} • Turn ${state.turnNumber}',
                                  style: const TextStyle(
                                    color: AppTheme.brass,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Token shape',
                                onPressed: () =>
                                    StatsRulesSheets.showTokenShapes(
                                  context,
                                  session,
                                ),
                                icon: const Icon(
                                  Icons.category_rounded,
                                  color: AppTheme.brass,
                                  size: 20,
                                ),
                              ),
                              IconButton(
                                onPressed: session.toggleSound,
                                icon: Icon(
                                  session.sound.enabled
                                      ? Icons.volume_up_rounded
                                      : Icons.volume_off_rounded,
                                  color: session.sound.enabled
                                      ? AppTheme.brass
                                      : AppTheme.textSecondary,
                                  size: 21,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          // Top player corners: Red (left) & Green (right)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: PlayerPanel(
                                  seat: state.seatFor(LudoColor.red),
                                  finishedCount:
                                      state.finishedCount(LudoColor.red),
                                  isCurrentTurn:
                                      state.currentTurn == LudoColor.red &&
                                          !isGameOver,
                                  isLocalPlayer:
                                      session.myColor == LudoColor.red,
                                  isSpeaking:
                                      session.isColorSpeaking(LudoColor.red),
                                  bubble: session.activeBubbles[LudoColor.red],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: PlayerPanel(
                                  seat: state.seatFor(LudoColor.green),
                                  finishedCount:
                                      state.finishedCount(LudoColor.green),
                                  isCurrentTurn:
                                      state.currentTurn == LudoColor.green &&
                                          !isGameOver,
                                  isLocalPlayer:
                                      session.myColor == LudoColor.green,
                                  isSpeaking:
                                      session.isColorSpeaking(LudoColor.green),
                                  bubble:
                                      session.activeBubbles[LudoColor.green],
                                  alignRight: true,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Ludo Board centered
                          Expanded(
                            child: Center(
                              child: LudoBoard(
                                state: state,
                                selectableTokenIds: session.selectableTokenIds,
                                animatingColor: session.animatingColor,
                                animatingTokenId: session.animatingTokenId,
                                animatingStep: session.animatingStep,
                                tokenShape: session.tokenShape,
                                onTokenTap: (id) => session.moveToken(id),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Bottom player corners: Blue (left) & Yellow (right)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: PlayerPanel(
                                  seat: state.seatFor(LudoColor.blue),
                                  finishedCount:
                                      state.finishedCount(LudoColor.blue),
                                  isCurrentTurn:
                                      state.currentTurn == LudoColor.blue &&
                                          !isGameOver,
                                  isLocalPlayer:
                                      session.myColor == LudoColor.blue,
                                  isSpeaking:
                                      session.isColorSpeaking(LudoColor.blue),
                                  bubble: session.activeBubbles[LudoColor.blue],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: PlayerPanel(
                                  seat: state.seatFor(LudoColor.yellow),
                                  finishedCount:
                                      state.finishedCount(LudoColor.yellow),
                                  isCurrentTurn:
                                      state.currentTurn == LudoColor.yellow &&
                                          !isGameOver,
                                  isLocalPlayer:
                                      session.myColor == LudoColor.yellow,
                                  isSpeaking:
                                      session.isColorSpeaking(LudoColor.yellow),
                                  bubble:
                                      session.activeBubbles[LudoColor.yellow],
                                  alignRight: true,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          // Interactive Dice & Status Dock
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: session.canRollDice
                                    ? state.currentTurn.primary
                                        .withValues(alpha: 0.75)
                                    : AppTheme.borderSubtle,
                                width: session.canRollDice ? 1.6 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 9,
                                            height: 9,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: state.currentTurn.primary,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              session.canRollDice
                                                  ? '${currentSeat.name} — Tap Dice!'
                                                  : (state.phase ==
                                                              TurnPhase
                                                                  .waitingForMove &&
                                                          session.isMyTurn
                                                      ? 'Tap a glowing token!'
                                                      : '${currentSeat.name}\'s turn'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppTheme.textPrimary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        state.lastEventMessage ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                DiceWidget(
                                  value: diceValue,
                                  accentColor: state.currentTurn.primary,
                                  isRolling: session.isRollingDice,
                                  isEnabled: session.canRollDice,
                                  size: 54,
                                  onTap: () => session.rollDice(),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Live Voice + Chat dock
                          VoiceBar(
                            voice: session.voice,
                            isNetworkGame: session.isNetworkGame,
                            unreadChatCount: session.unreadChatCount,
                            onOpenChat: () => ChatDrawer.show(context, session),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Victory Overlay
                if (isGameOver) ...[
                  const Positioned.fill(child: ConfettiOverlay()),
                  _VictoryDialog(session: session, state: state),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VictoryDialog extends StatelessWidget {
  final SessionController session;
  final LudoGameState state;

  const _VictoryDialog({required this.session, required this.state});

  @override
  Widget build(BuildContext context) {
    final winnerColor = state.winner ?? LudoColor.red;
    final winnerSeat = state.seatFor(winnerColor);

    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.58),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 28),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.brass, width: 1.8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 28,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.emoji_events_rounded,
                  size: 54, color: AppTheme.brass),
              const SizedBox(height: 8),
              Text(
                '${winnerSeat.name} Wins!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              ...state.rankings.asMap().entries.map((e) {
                final rank = e.key + 1;
                final color = e.value;
                final seat = state.seatFor(color);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(
                        '#$rank',
                        style: const TextStyle(
                          color: AppTheme.brass,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(width: 10),
                      CircleAvatar(
                        radius: 8,
                        backgroundColor: color.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          seat.name,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${state.capturesFor(color)} caps',
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final nav = Navigator.of(context);
                        await session.leaveSession();
                        nav.pop();
                      },
                      child: const Text('Home'),
                    ),
                  ),
                  if (!session.isNetworkGame) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          session.startOfflineGame(
                            seats: state.seats,
                            rules: state.rules,
                          );
                        },
                        child: const Text('Play Again'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
