import 'dart:async';
import 'package:flutter/material.dart';
import '../models/ludo_board_coords.dart';
import '../models/ludo_types.dart';
import '../services/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_drawer.dart';
import '../widgets/confetti_overlay.dart';
import '../widgets/dice_widget.dart';
import '../widgets/emoji_pop_overlay.dart';
import '../widgets/ludo_board.dart';
import '../widgets/player_panel.dart';
import '../widgets/voice_bar.dart';
import 'stats_rules_sheets.dart';

class GameScreen extends StatefulWidget {
  final SessionController session;

  const GameScreen({super.key, required this.session});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  Timer? _countdownTicker;

  SessionController get session => widget.session;

  @override
  void initState() {
    super.initState();
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final state = session.gameState;
      if (state == null) return;
      final hasPendingRejoin = state.seats.any(
        (s) => !s.isConnected && !s.isForfeited && s.disconnectDeadlineMs != null,
      );
      if (hasPendingRejoin) setState(() {});
    });
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    super.dispose();
  }

  Future<bool> _confirmLeave(BuildContext context) async {
    final code = session.roomCode;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Leave Game?'),
        content: Text(
          session.mode == GameMode.online && code != null
              ? 'The game continues for everyone else. You have 1 minute to rejoin with room code $code — otherwise your play is forfeited (LOST).'
              : (session.isNetworkGame
                  ? 'You will disconnect from this room and voice chat.'
                  : 'Your offline game is auto-saved so you can resume anytime.'),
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

  Widget _buildCornerWithDice({
    required LudoGameState state,
    required LudoColor color,
    required bool isGameOver,
    required bool alignRight,
  }) {
    final seat = state.seatFor(color);
    if (!seat.isActive) {
      return const SizedBox(height: 54);
    }

    final isTurn = state.currentTurn == color && !isGameOver && !seat.isForfeited;
    final resolvedLocal = session.resolveLocalUserColor(state);
    final isLocalSeat = resolvedLocal == color && seat.kind == PlayerKind.human;
    final canRollHere = isTurn && session.canRollDice;
    final isRollingHere = isTurn && session.isRollingDice;
    final diceValue = session.diceValueFor(color);

    final panel = Expanded(
      child: PlayerPanel(
        seat: seat,
        finishedCount: state.finishedCount(color),
        isCurrentTurn: isTurn,
        isLocalPlayer: isLocalSeat,
        isSpeaking: session.isColorSpeaking(color),
        bubble: session.activeBubbles[color],
        alignRight: alignRight,
      ),
    );

    final dice = AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: seat.isForfeited ? 0.2 : (isTurn ? 1.0 : 0.42),
      child: DiceWidget(
        value: diceValue,
        accentColor: color.primary,
        isRolling: isRollingHere,
        isEnabled: canRollHere,
        size: isTurn ? 46 : 38,
        onTap: canRollHere ? () => session.rollDice() : null,
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: alignRight
          ? [dice, const SizedBox(width: 6), panel]
          : [panel, const SizedBox(width: 6), dice],
    );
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

        final bottomLeftColor = session.perspectiveColor;
        final corners = LudoBoardCoords.cornerColorsFor(bottomLeftColor);
        final currentSeat = state.seatFor(state.currentTurn);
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
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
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
                              if (session.mode == GameMode.online &&
                                  state.prizePot > 0)
                                Container(
                                  margin: const EdgeInsets.only(right: 4),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color:
                                        AppTheme.brass.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: AppTheme.brass
                                          .withValues(alpha: 0.55),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.monetization_on_rounded,
                                          size: 13,
                                          color: AppTheme.yellowPrimary),
                                      const SizedBox(width: 3),
                                      Text(
                                        'Pot ${state.prizePot}',
                                        style: const TextStyle(
                                          color: AppTheme.ivory,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else if (session.mode == GameMode.offline &&
                                  session.activeOfflineCpuReward > 0)
                                Container(
                                  margin: const EdgeInsets.only(right: 4),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color:
                                        AppTheme.brass.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: AppTheme.brass
                                          .withValues(alpha: 0.55),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.monetization_on_rounded,
                                          size: 13,
                                          color: AppTheme.yellowPrimary),
                                      const SizedBox(width: 3),
                                      Text(
                                        '+${session.activeOfflineCpuReward}',
                                        style: const TextStyle(
                                          color: AppTheme.ivory,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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
                          // Top corner players WITH their own dice
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: _buildCornerWithDice(
                                  state: state,
                                  color: corners.topLeft,
                                  isGameOver: isGameOver,
                                  alignRight: false,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildCornerWithDice(
                                  state: state,
                                  color: corners.topRight,
                                  isGameOver: isGameOver,
                                  alignRight: true,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Rotated Ludo Board (user ALWAYS at bottom-left!)
                          Expanded(
                            child: Center(
                              child: LudoBoard(
                                state: state,
                                selectableTokenIds: session.selectableTokenIds,
                                animatingColor: session.animatingColor,
                                animatingTokenId: session.animatingTokenId,
                                animatingStep: session.animatingStep,
                                animatingFromStep: session.animatingFromStep,
                                animatingProgress: session.animatingProgress,
                                tokenShape: session.tokenShape,
                                bottomLeftColor: bottomLeftColor,
                                onTokenTap: (id) => session.moveToken(id),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Bottom corner players (user ALWAYS at bottom-left!) WITH their own dice
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _buildCornerWithDice(
                                  state: state,
                                  color: corners.bottomLeft,
                                  isGameOver: isGameOver,
                                  alignRight: false,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildCornerWithDice(
                                  state: state,
                                  color: corners.bottomRight,
                                  isGameOver: isGameOver,
                                  alignRight: true,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Compact live turn & event banner
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: session.canRollDice
                                    ? state.currentTurn.primary
                                        .withValues(alpha: 0.7)
                                    : AppTheme.borderSubtle,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: state.currentTurn.primary,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    session.canRollDice
                                        ? '${currentSeat.name} — Tap your dice!'
                                        : (state.phase ==
                                                    TurnPhase.waitingForMove &&
                                                session.isMyTurn
                                            ? 'Tap a glowing token!'
                                            : (state.lastEventMessage ??
                                                '${currentSeat.name}\'s turn')),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppTheme.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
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
                // Floating excitement (6) & sad (captured) emoji bursts
                EmojiPopOverlay(
                  pops: session.emojiPops,
                  bottomLeftColor: bottomLeftColor,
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
    final winnerColor = state.winner ?? LudoColor.blue;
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
              if (session.mode != GameMode.lanP2p &&
                  session.lastCoinDelta != null &&
                  session.lastCoinDelta != 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: (session.lastCoinDelta! > 0
                            ? AppTheme.yellowPrimary
                            : AppTheme.danger)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (session.lastCoinDelta! > 0
                              ? AppTheme.yellowPrimary
                              : AppTheme.danger)
                          .withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.monetization_on_rounded,
                        size: 18,
                        color: session.lastCoinDelta! > 0
                            ? AppTheme.yellowPrimary
                            : AppTheme.danger,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        session.mode == GameMode.online
                            ? (session.lastCoinDelta! > 0
                                ? 'Won ${session.lastCoinPayout} Coins! (+${session.lastCoinDelta} net)'
                                : '${session.lastCoinDelta} Coins')
                            : '+${session.lastCoinPayout} Coins vs CPU!',
                        style: TextStyle(
                          color: session.lastCoinDelta! > 0
                              ? AppTheme.ivory
                              : AppTheme.danger,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ...state.rankings.asMap().entries.map((e) {
                final rank = e.key + 1;
                final color = e.value;
                final seat = state.seatFor(color);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      if (seat.isForfeited)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.danger.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: AppTheme.danger.withValues(alpha: 0.7),
                            ),
                          ),
                          child: const Text(
                            'LOST',
                            style: TextStyle(
                              color: AppTheme.danger,
                              fontWeight: FontWeight.w900,
                              fontSize: 10.5,
                              letterSpacing: 0.4,
                            ),
                          ),
                        )
                      else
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
                        backgroundColor: seat.isForfeited
                            ? AppTheme.danger.withValues(alpha: 0.65)
                            : color.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          seat.name,
                          style: TextStyle(
                            color: seat.isForfeited
                                ? AppTheme.textSecondary
                                : AppTheme.textPrimary,
                            decoration: seat.isForfeited
                                ? TextDecoration.lineThrough
                                : null,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        seat.isForfeited
                            ? 'Forfeited'
                            : '${state.capturesFor(color)} caps',
                        style: TextStyle(
                          color: seat.isForfeited
                              ? AppTheme.danger
                              : AppTheme.textSecondary,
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
                            userColor: session.perspectiveColor,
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
