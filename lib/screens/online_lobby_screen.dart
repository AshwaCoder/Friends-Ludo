import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/coin_rules.dart';
import '../models/ludo_types.dart';
import '../services/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/lobby_color_picker.dart';
import 'game_screen.dart';

class OnlineLobbyScreen extends StatefulWidget {
  final SessionController session;

  const OnlineLobbyScreen({super.key, required this.session});

  @override
  State<OnlineLobbyScreen> createState() => _OnlineLobbyScreenState();
}

class _OnlineLobbyScreenState extends State<OnlineLobbyScreen> {
  late final TextEditingController _serverCtrl;
  final TextEditingController _codeCtrl = TextEditingController();
  Timer? _rejoinTicker;
  bool _showServerConfig = false;
  bool _navigatedToGame = false;

  @override
  void initState() {
    super.initState();
    _serverCtrl = TextEditingController(text: widget.session.onlineServerUrl);
    if (widget.session.canRejoinLastOnlineRoom &&
        widget.session.lastOnlineRoomCode != null) {
      _codeCtrl.text = widget.session.lastOnlineRoomCode!;
    }
    _rejoinTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.session.lastOnlineRoomCode != null) {
        setState(() {});
      }
    });
    widget.session.addListener(_onSessionChange);
  }

  @override
  void dispose() {
    _rejoinTicker?.cancel();
    widget.session.removeListener(_onSessionChange);
    _serverCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _onSessionChange() {
    if (!mounted || _navigatedToGame) return;
    if (widget.session.gameState != null) {
      _navigatedToGame = true;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => GameScreen(session: widget.session),
        ),
      );
    }
  }

  Future<void> _createRoom() async {
    await widget.session.createOnlineRoom(
      customServerUrl: _serverCtrl.text.trim(),
    );
  }

  Future<void> _joinRoom() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid room code.')),
      );
      return;
    }
    await widget.session.joinOnlineRoom(
      code: code,
      customServerUrl: _serverCtrl.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final lobby = widget.session.lobby;
        final isInLobby = lobby != null && widget.session.mode == GameMode.online;

        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop && !_navigatedToGame) {
              widget.session.leaveSession();
            }
          },
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Play Online'),
              actions: [
                IconButton(
                  tooltip: 'Relay Server URL',
                  onPressed: () =>
                      setState(() => _showServerConfig = !_showServerConfig),
                  icon: const Icon(Icons.dns_rounded, color: AppTheme.brass),
                ),
              ],
            ),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
              children: [
                if (_showServerConfig) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Use Custom Relay Server',
                            style: TextStyle(
                              color: AppTheme.ivory,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: const Text(
                            'Off = Instant Online (works immediately, zero setup)',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                          value: widget.session.onlineUseCustomServer,
                          onChanged: (v) =>
                              widget.session.setOnlineUseCustomServer(v),
                        ),
                        if (widget.session.onlineUseCustomServer) ...[
                          const SizedBox(height: 6),
                          TextField(
                            controller: _serverCtrl,
                            decoration: const InputDecoration(
                              labelText: 'WebSocket Relay URL',
                              hintText: 'wss://your-relay.onrender.com',
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Deploy the included server/ folder for a private relay server.',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 11.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                // Active online mode indicator chip
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: (isInLobby && !widget.session.isConnected
                            ? AppTheme.warning
                            : AppTheme.success)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (isInLobby && !widget.session.isConnected
                              ? AppTheme.warning
                              : AppTheme.success)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isInLobby && !widget.session.isConnected
                            ? Icons.sync_rounded
                            : Icons.bolt_rounded,
                        size: 16,
                        color: isInLobby && !widget.session.isConnected
                            ? AppTheme.warning
                            : AppTheme.success,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isInLobby
                              ? (widget.session.isConnected
                                  ? 'Connected • Ready for friends to join'
                                  : 'Reconnecting to relay...')
                              : (widget.session.onlineUseCustomServer
                                  ? 'Custom Relay: ${_serverCtrl.text.trim()}'
                                  : 'Instant Online Ready • No server setup required'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isInLobby) ...[
                  if (widget.session.canRejoinLastOnlineRoom) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppTheme.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppTheme.warning.withValues(alpha: 0.65),
                          width: 1.4,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.replay_rounded,
                              color: AppTheme.warning, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Rejoin ${widget.session.lastOnlineRoomCode}',
                                  style: const TextStyle(
                                    color: AppTheme.ivory,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '${widget.session.lastOnlineRejoinSecondsLeft}s left before forfeit (LOST)',
                                  style: const TextStyle(
                                    color: AppTheme.warning,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: widget.session.isConnecting
                                ? null
                                : () {
                                    _codeCtrl.text =
                                        widget.session.lastOnlineRoomCode ?? '';
                                    _joinRoom();
                                  },
                            child: const Text('Rejoin'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Create Private Room',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Generate a room code to invite friends from anywhere with live voice & text chat.',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          onPressed:
                              widget.session.isConnecting ? null : _createRoom,
                          icon: const Icon(Icons.add_circle_outline_rounded),
                          label: Text(widget.session.isConnecting
                              ? 'Connecting...'
                              : 'Create Online Room'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Join with Room Code',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _codeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 8,
                          decoration: const InputDecoration(
                            hintText: 'e.g. E7P9M2',
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed:
                              widget.session.isConnecting ? null : _joinRoom,
                          icon: const Icon(Icons.login_rounded),
                          label: Text(widget.session.isConnecting
                              ? 'Joining...'
                              : 'Join Room'),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.brass.withValues(alpha: 0.45)),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'ROOM CODE',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 11,
                            letterSpacing: 1.4,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          lobby.roomCode,
                          style: const TextStyle(
                            color: AppTheme.brass,
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'If the host leaves, hosting transfers automatically. Any dropped player has 1 min to rejoin with this code.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: lobby.roomCode),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Room code copied!')),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 17),
                              label: const Text('Copy Code'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(
                                    text:
                                        'Join my Friends Ludo game! Room Code: ${lobby.roomCode}',
                                  ),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Invite message copied!')),
                                );
                              },
                              icon: const Icon(Icons.share_rounded, size: 17),
                              label: const Text('Copy Invite'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  LobbyColorPicker(
                    seats: lobby.seats,
                    myColor: widget.session.myColor,
                    localPeerId: widget.session.localPeerId,
                    playerName: widget.session.playerName,
                    onPickColor: widget.session.pickLobbyColor,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Players at Table',
                    style: TextStyle(
                      color: AppTheme.brass,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...lobby.seats.map((seat) {
                    final isMe = seat.peerId == widget.session.localPeerId ||
                        (widget.session.myColor == seat.color &&
                            seat.kind == PlayerKind.human);
                    final isHostSeat = seat.peerId != null &&
                        seat.peerId == lobby.hostId;
                    final isBotSeat = seat.kind == PlayerKind.ai;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isMe
                              ? AppTheme.brass
                              : (seat.isActive
                                  ? seat.color.primary.withValues(alpha: 0.55)
                                  : AppTheme.borderSubtle),
                          width: isMe ? 1.8 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 13,
                            backgroundColor: seat.isActive
                                ? seat.color.primary
                                : seat.color.primary.withValues(alpha: 0.25),
                            child: isBotSeat
                                ? const Icon(Icons.smart_toy_rounded,
                                    size: 14, color: Colors.white)
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    seat.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: seat.isActive
                                          ? AppTheme.textPrimary
                                          : AppTheme.textSecondary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (isMe)
                                  const LobbySeatBadge(
                                    label: 'YOU',
                                    color: AppTheme.brass,
                                  ),
                                if (isHostSeat)
                                  const LobbySeatBadge(
                                    label: 'HOST',
                                    color: AppTheme.greenPrimary,
                                  ),
                                if (isBotSeat)
                                  const LobbySeatBadge(
                                    label: 'BOT',
                                    color: AppTheme.textSecondary,
                                  ),
                              ],
                            ),
                          ),
                          if (seat.kind != PlayerKind.human && !isMe) ...[
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                              ),
                              onPressed: () =>
                                  widget.session.pickLobbyColor(seat.color),
                              child: const Text(
                                'Pick',
                                style: TextStyle(color: AppTheme.ivory),
                              ),
                            ),
                          ],
                          if (widget.session.isHost &&
                              seat.kind != PlayerKind.human)
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                              ),
                              onPressed: () =>
                                  widget.session.toggleBot(seat.color),
                              child: Text(
                                seat.kind == PlayerKind.ai
                                    ? 'Remove Bot'
                                    : '+ Bot',
                                style: const TextStyle(color: AppTheme.brass),
                              ),
                            )
                          else if (seat.isActive)
                            Icon(
                              seat.isReady
                                  ? Icons.check_circle_rounded
                                  : Icons.hourglass_bottom_rounded,
                              color: seat.isReady
                                  ? AppTheme.success
                                  : AppTheme.textSecondary,
                              size: 20,
                            ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  Builder(builder: (context) {
                    final activeCount =
                        lobby.seats.where((s) => s.isActive).length;
                    final potCount = activeCount < 2 ? 2 : activeCount;
                    final prize = CoinRules.winnerPrizeFor(
                      entryFee: lobby.entryFee,
                      playerCount: potCount,
                    );
                    final canAfford = widget.session
                        .canAffordOnlineEntryFee(lobby.entryFee);
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppTheme.brass.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.monetization_on_rounded,
                                  size: 18, color: AppTheme.yellowPrimary),
                              const SizedBox(width: 6),
                              const Text(
                                'Table Stake',
                                style: TextStyle(
                                  color: AppTheme.ivory,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'Balance: ${widget.session.coins}',
                                style: TextStyle(
                                  color: canAfford
                                      ? AppTheme.brass
                                      : AppTheme.danger,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          if (widget.session.isHost &&
                              !widget.session.onlineUseCustomServer) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: CoinRules.onlineStakeOptions.map((fee) {
                                final selected = lobby.entryFee == fee;
                                return ChoiceChip(
                                  selected: selected,
                                  showCheckmark: false,
                                  selectedColor: AppTheme.brass,
                                  backgroundColor: AppTheme.bgMid,
                                  side: BorderSide(
                                    color: selected
                                        ? AppTheme.brass
                                        : AppTheme.borderSubtle,
                                  ),
                                  label: Text(
                                    fee == 0 ? 'Free' : '$fee',
                                    style: TextStyle(
                                      color: selected
                                          ? AppTheme.bgDark
                                          : AppTheme.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  onSelected: (_) =>
                                      widget.session.updateLobbyEntryFee(fee),
                                );
                              }).toList(),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            lobby.entryFee <= 0
                                ? 'Free game — no coins staked.'
                                : '$potCount × ${lobby.entryFee} = ${potCount * lobby.entryFee} → Winner keeps $prize coins!',
                            style: const TextStyle(
                              color: AppTheme.brass,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (!canAfford) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Need ${lobby.entryFee} coins to join. Win Offline vs CPU (+100/+200/+300) or switch stake to Free!',
                              style: const TextStyle(
                                color: AppTheme.danger,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 14),
                  if (widget.session.isHost)
                    ElevatedButton.icon(
                      onPressed: lobby.seats.where((s) => s.isActive).length >=
                                  2 &&
                              widget.session
                                  .canAffordOnlineEntryFee(lobby.entryFee)
                          ? () => widget.session.startNetworkGame()
                          : null,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        lobby.entryFee > 0
                            ? 'Start Game (${lobby.entryFee} Coins)'
                            : 'Start Online Game',
                      ),
                    )
                  else
                    const Center(
                      child: Text(
                        'Waiting for host to start...',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    ),
                ],
                if (widget.session.errorMessage != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.danger.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.danger.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      widget.session.errorMessage!,
                      style: const TextStyle(color: AppTheme.ivory, fontSize: 13),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
