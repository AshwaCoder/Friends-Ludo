import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/ludo_types.dart';
import '../services/lan_host_server.dart';
import '../services/multiplayer_client.dart';
import '../services/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/lobby_color_picker.dart';
import 'game_screen.dart';

class P2pLobbyScreen extends StatefulWidget {
  final SessionController session;

  const P2pLobbyScreen({super.key, required this.session});

  @override
  State<P2pLobbyScreen> createState() => _P2pLobbyScreenState();
}

class _P2pLobbyScreenState extends State<P2pLobbyScreen> {
  bool _isHostTab = true;
  final TextEditingController _ipCtrl = TextEditingController();
  final TextEditingController _portCtrl =
      TextEditingController(text: '${LanHostServer.defaultPort}');
  final TextEditingController _codeCtrl = TextEditingController();
  bool _navigatedToGame = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChange);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChange);
    _ipCtrl.dispose();
    _portCtrl.dispose();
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

  Future<void> _hostRoom() async {
    await widget.session.hostLanRoom();
  }

  Future<void> _joinRoom() async {
    final raw = _ipCtrl.text.trim();
    if (raw.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the host IP or paste invite link.')),
      );
      return;
    }

    final parsed = MultiplayerClient.parseQrPayload(raw);
    final ip = parsed?.ip ?? raw;
    final port = parsed?.port ??
        (int.tryParse(_portCtrl.text.trim()) ?? LanHostServer.defaultPort);
    final code = parsed?.roomCode ?? _codeCtrl.text.trim();

    await widget.session.joinLanRoom(
      ipOrUri: ip,
      port: port,
      roomCode: code.isEmpty ? null : code,
    );
  }

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied $label!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final lobby = widget.session.lobby;
        final isInLobby = lobby != null && widget.session.mode == GameMode.lanP2p;

        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop && !_navigatedToGame) {
              widget.session.leaveSession();
            }
          },
          child: Scaffold(
            appBar: AppBar(title: const Text('P2P Nearby (No Internet)')),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
              children: [
                if (!isInLobby) ...[
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          selected: _isHostTab,
                          showCheckmark: false,
                          selectedColor: AppTheme.brass,
                          backgroundColor: AppTheme.surface,
                          label: Center(
                            child: Text(
                              'Host Room',
                              style: TextStyle(
                                color: _isHostTab
                                    ? AppTheme.bgDark
                                    : AppTheme.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          onSelected: (_) => setState(() => _isHostTab = true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ChoiceChip(
                          selected: !_isHostTab,
                          showCheckmark: false,
                          selectedColor: AppTheme.brass,
                          backgroundColor: AppTheme.surface,
                          label: Center(
                            child: Text(
                              'Join Room',
                              style: TextStyle(
                                color: !_isHostTab
                                    ? AppTheme.bgDark
                                    : AppTheme.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          onSelected: (_) => setState(() => _isHostTab = false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (_isHostTab)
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
                          const Icon(Icons.wifi_tethering_rounded,
                              size: 46, color: AppTheme.greenPrimary),
                          const SizedBox(height: 10),
                          const Text(
                            'Turn on Hotspot or connect to the same Wi-Fi, then start hosting. Friends join with zero mobile data — no coins involved!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 13.5,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 18),
                          ElevatedButton.icon(
                            onPressed: widget.session.isConnecting ? null : _hostRoom,
                            icon: const Icon(Icons.router_rounded),
                            label: Text(widget.session.isConnecting
                                ? 'Starting Host...'
                                : 'Create P2P Room'),
                          ),
                        ],
                      ),
                    )
                  else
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
                          TextField(
                            controller: _ipCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Host IP or Invite Link',
                              hintText: '192.168.43.1 or ludo://...',
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _portCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Port',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _codeCtrl,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  decoration: const InputDecoration(
                                    labelText: 'Room Code',
                                    hintText: 'ABCD',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          ElevatedButton.icon(
                            onPressed:
                                widget.session.isConnecting ? null : _joinRoom,
                            icon: const Icon(Icons.login_rounded),
                            label: Text(widget.session.isConnecting
                                ? 'Connecting...'
                                : 'Join P2P Room'),
                          ),
                        ],
                      ),
                    ),
                ] else ...[
                  // Active P2P Lobby
                  if (widget.session.isHost && widget.session.lanQrPayload != null)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.borderSubtle),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: QrImageView(
                              data: widget.session.lanQrPayload!,
                              size: 160,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Room Code: ${lobby.roomCode}',
                            style: const TextStyle(
                              color: AppTheme.brass,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${widget.session.lanJoinIp}:${widget.session.lanJoinPort}',
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _copy(
                              widget.session.lanQrPayload!,
                              'P2P invite link',
                            ),
                            icon: const Icon(Icons.copy_rounded, size: 17),
                            label: const Text('Copy Invite Link'),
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
                  if (widget.session.isHost)
                    ElevatedButton.icon(
                      onPressed: lobby.seats.where((s) => s.isActive).length >= 2
                          ? () => widget.session.startNetworkGame()
                          : null,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Start P2P Game'),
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
