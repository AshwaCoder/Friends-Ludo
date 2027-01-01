import 'dart:async';
import 'dart:io';
import 'dart:math';
import '../game/ludo_engine.dart';
import '../models/chat_message.dart';
import '../models/ludo_types.dart';
import '../models/net_messages.dart';

/// Host-authoritative WebSocket server that runs directly inside the host's device
/// for offline Wi-Fi / Mobile Hotspot P2P play (zero internet required).
class LanHostServer {
  static const int defaultPort = 45678;

  HttpServer? _server;
  final Map<String, WebSocket> _clients = {};
  final Map<String, String> _peerNames = {};
  final Map<String, LudoColor> _peerColors = {};
  final String hostId;
  final String hostName;

  String _roomCode = '';
  String _hostAddress = '';
  int _port = defaultPort;
  LobbyState? _lobby;
  LudoGameState? _gameState;

  void Function(LobbyState lobby)? onLobbyChanged;
  void Function(LudoGameState state)? onGameStateChanged;
  void Function(ChatMessage message)? onChatMessage;
  void Function(String peerId, String base64Adpcm, double level)? onVoiceFrame;
  void Function(String message)? onSystemLog;

  LanHostServer({required this.hostId, required this.hostName});

  bool get isRunning => _server != null;
  String get roomCode => _roomCode;
  String get hostAddress => _hostAddress;
  int get port => _port;
  String get joinUri => 'ws://$_hostAddress:$_port/ws';
  String get qrPayload =>
      'ludo://$_hostAddress:$_port?room=$_roomCode&host=${Uri.encodeComponent(hostName)}';
  LobbyState? get lobby => _lobby;
  LudoGameState? get gameState => _gameState;

  Future<String> start({int preferredPort = defaultPort}) async {
    await stop();
    _roomCode = _generateCode();
    _hostAddress = await detectLocalIp();

    try {
      _server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        preferredPort,
        shared: true,
      );
    } catch (_) {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: true);
    }
    _port = _server!.port;

    final seats = LudoColor.values.map((color) {
      if (color == LudoColor.red) {
        return PlayerSeat(
          color: color,
          name: hostName,
          kind: PlayerKind.human,
          peerId: hostId,
          isReady: true,
          isConnected: true,
        );
      }
      return PlayerSeat(
        color: color,
        name: '${color.label} Slot',
        kind: PlayerKind.empty,
      );
    }).toList();

    _peerNames[hostId] = hostName;
    _peerColors[hostId] = LudoColor.red;

    _lobby = LobbyState(
      roomCode: _roomCode,
      hostId: hostId,
      hostAddress: '$_hostAddress:$_port',
      seats: seats,
      rules: const LudoRules(),
    );

    _server!.listen(_handleHttpRequest, onError: (_) {});
    onLobbyChanged?.call(_lobby!);
    return joinUri;
  }

  Future<void> _handleHttpRequest(HttpRequest req) async {
    if (req.uri.path == '/health') {
      req.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write('{"ok":true,"room":"$_roomCode"}')
        ..close();
      return;
    }

    if (WebSocketTransformer.isUpgradeRequest(req)) {
      final ws = await WebSocketTransformer.upgrade(req);
      String? boundPeerId;

      ws.listen(
        (dynamic raw) {
          if (raw is! String) return;
          final env = NetEnvelope.tryDecode(raw);
          if (env == null) return;
          if (env.type == 'join') {
            boundPeerId = env.senderId ??
                'peer_${DateTime.now().microsecondsSinceEpoch}';
            _clients[boundPeerId!] = ws;
            _handleJoin(boundPeerId!, env.payload, ws);
            return;
          }
          final pid = boundPeerId ?? env.senderId;
          if (pid == null) return;
          _handlePeerMessage(pid, env);
        },
        onDone: () {
          if (boundPeerId != null) {
            _handleDisconnect(boundPeerId!);
          }
        },
        onError: (_) {
          if (boundPeerId != null) {
            _handleDisconnect(boundPeerId!);
          }
        },
      );
    } else {
      req.response
        ..statusCode = HttpStatus.ok
        ..write('Friends Ludo P2P Host (Room $_roomCode)')
        ..close();
    }
  }

  void _handleJoin(String peerId, Map<String, dynamic> payload, WebSocket ws) {
    final name = (payload['name'] as String?)?.trim();
    final safeName = (name == null || name.isEmpty) ? 'Friend' : name;
    final requestedRoom = (payload['roomCode'] as String?)?.trim().toUpperCase();

    if (requestedRoom != null &&
        requestedRoom.isNotEmpty &&
        requestedRoom != _roomCode) {
      ws.add(NetEnvelope(
        type: 'error',
        roomCode: _roomCode,
        payload: {'message': 'Room code mismatch. Expected $_roomCode.'},
      ).encode());
      ws.close();
      _clients.remove(peerId);
      return;
    }

    _peerNames[peerId] = safeName;

    // Check if peer already has a seat (reconnect case)
    final lobby = _lobby!;
    final existingIdx = lobby.seats.indexWhere((s) => s.peerId == peerId);
    if (existingIdx >= 0) {
      final updated = List<PlayerSeat>.from(lobby.seats);
      updated[existingIdx] =
          updated[existingIdx].copyWith(isConnected: true, name: safeName);
      _lobby = lobby.copyWith(seats: updated);
      _peerColors[peerId] = updated[existingIdx].color;
    } else if (!lobby.started) {
      final emptyIdx = lobby.seats.indexWhere((s) => !s.isActive);
      if (emptyIdx < 0) {
        ws.add(NetEnvelope(
          type: 'error',
          roomCode: _roomCode,
          payload: {'message': 'Room is full (4/4 players).'},
        ).encode());
        ws.close();
        _clients.remove(peerId);
        return;
      }
      final updated = List<PlayerSeat>.from(lobby.seats);
      updated[emptyIdx] = updated[emptyIdx].copyWith(
        name: safeName,
        kind: PlayerKind.human,
        peerId: peerId,
        isReady: false,
        isConnected: true,
      );
      _lobby = lobby.copyWith(seats: updated);
      _peerColors[peerId] = updated[emptyIdx].color;
    } else {
      ws.add(NetEnvelope(
        type: 'error',
        roomCode: _roomCode,
        payload: {'message': 'Game already in progress.'},
      ).encode());
      ws.close();
      _clients.remove(peerId);
      return;
    }

    ws.add(NetEnvelope(
      type: 'joined',
      roomCode: _roomCode,
      senderId: hostId,
      payload: {
        'yourPeerId': peerId,
        'yourColor': _peerColors[peerId]?.name,
        'lobby': _lobby!.toJson(),
        if (_gameState != null) 'state': _gameState!.toJson(),
      },
    ).encode());

    _broadcastLobby();
    final msg = ChatMessage(
      id: 'sys_${DateTime.now().microsecondsSinceEpoch}',
      senderId: 'system',
      senderName: 'System',
      text: '$safeName joined the table!',
      isSystem: true,
      timestamp: DateTime.now(),
    );
    _emitAndBroadcastChat(msg);
  }

  void _handlePeerMessage(String peerId, NetEnvelope env) {
    switch (env.type) {
      case 'ready':
        final ready = env.payload['isReady'] as bool? ?? false;
        _updateSeatByPeer(peerId, (s) => s.copyWith(isReady: ready));
        break;
      case 'pick_color':
        final desired = LudoColor.fromName(env.payload['color'] as String? ?? '');
        _swapPeerColor(peerId, desired);
        break;
      case 'roll_request':
        hostRollDice(actorPeerId: peerId);
        break;
      case 'move_request':
        final tokenId = env.payload['tokenId'] as int?;
        if (tokenId != null) {
          hostMoveToken(tokenId, actorPeerId: peerId);
        }
        break;
      case 'chat':
        final text = (env.payload['text'] as String?)?.trim() ?? '';
        if (text.isEmpty) return;
        final msg = ChatMessage(
          id: env.payload['id'] as String? ??
              'm_${DateTime.now().microsecondsSinceEpoch}',
          senderId: peerId,
          senderName: _peerNames[peerId] ?? 'Friend',
          senderColor: _peerColors[peerId],
          text: text,
          isEmote: env.payload['isEmote'] as bool? ?? false,
          timestamp: DateTime.now(),
        );
        _emitAndBroadcastChat(msg);
        break;
      case 'voice':
        final data = env.payload['data'] as String? ?? '';
        final level = (env.payload['level'] as num?)?.toDouble() ?? 0.0;
        if (data.isEmpty) return;
        // Host plays voice AND relays to all other connected peers!
        onVoiceFrame?.call(peerId, data, level);
        _broadcast(
          NetEnvelope(
            type: 'voice',
            roomCode: _roomCode,
            senderId: peerId,
            payload: {'data': data, 'level': level},
          ),
          excludePeerId: peerId,
        );
        break;
    }
  }

  void _handleDisconnect(String peerId) {
    _clients.remove(peerId);
    final name = _peerNames[peerId] ?? 'Friend';
    if (_lobby == null) return;
    if (!_lobby!.started) {
      final updated = _lobby!.seats.map((s) {
        if (s.peerId == peerId) {
          return PlayerSeat(
            color: s.color,
            name: '${s.color.label} Slot',
            kind: PlayerKind.empty,
          );
        }
        return s;
      }).toList();
      _lobby = _lobby!.copyWith(seats: updated);
      _broadcastLobby();
    } else {
      _updateSeatByPeer(peerId, (s) => s.copyWith(isConnected: false));
      if (_gameState != null) {
        final seats = _gameState!.seats.map((s) {
          return s.peerId == peerId ? s.copyWith(isConnected: false) : s;
        }).toList();
        _gameState = _gameState!.copyWith(seats: seats);
        _broadcastGameState();
      }
    }
    _emitAndBroadcastChat(ChatMessage(
      id: 'sys_${DateTime.now().microsecondsSinceEpoch}',
      senderId: 'system',
      senderName: 'System',
      text: '$name disconnected.',
      isSystem: true,
      timestamp: DateTime.now(),
    ));
  }

  void _updateSeatByPeer(
    String peerId,
    PlayerSeat Function(PlayerSeat) transform,
  ) {
    if (_lobby == null) return;
    final updated = _lobby!.seats
        .map((s) => s.peerId == peerId ? transform(s) : s)
        .toList();
    _lobby = _lobby!.copyWith(seats: updated);
    _broadcastLobby();
  }

  void pickPeerColor(String peerId, LudoColor desired) =>
      _swapPeerColor(peerId, desired);

  void _swapPeerColor(String peerId, LudoColor desired) {
    if (_lobby == null || _lobby!.started) return;
    final currentIdx = _lobby!.seats.indexWhere((s) => s.peerId == peerId);
    final targetIdx = _lobby!.seats.indexWhere((s) => s.color == desired);
    if (currentIdx < 0 || targetIdx < 0 || currentIdx == targetIdx) return;

    final targetSeat = _lobby!.seats[targetIdx];
    // Never displace another human player; allow moving into empty or AI bot seats.
    if (targetSeat.kind == PlayerKind.human) return;

    final updated = List<PlayerSeat>.from(_lobby!.seats);
    final moving = updated[currentIdx];
    final oldColor = moving.color;
    updated[targetIdx] = moving.copyWith(color: desired);
    if (targetSeat.kind == PlayerKind.ai) {
      updated[currentIdx] = targetSeat.copyWith(
        color: oldColor,
        name: '${oldColor.label} Bot',
      );
    } else {
      updated[currentIdx] = PlayerSeat(
        color: oldColor,
        name: '${oldColor.label} Slot',
        kind: PlayerKind.empty,
      );
    }
    _peerColors[peerId] = desired;
    _lobby = _lobby!.copyWith(seats: updated);
    _broadcastLobby();
  }

  void updateRules(LudoRules rules) {
    if (_lobby == null) return;
    _lobby = _lobby!.copyWith(rules: rules);
    _broadcastLobby();
  }

  void toggleBotAtSeat(LudoColor color, {AiDifficulty difficulty = AiDifficulty.medium}) {
    if (_lobby == null || _lobby!.started) return;
    final updated = _lobby!.seats.map((s) {
      if (s.color != color) return s;
      if (s.kind == PlayerKind.human) return s; // don't kick humans via bot toggle
      if (s.kind == PlayerKind.empty) {
        return PlayerSeat(
          color: color,
          name: '${color.label} Bot',
          kind: PlayerKind.ai,
          aiDifficulty: difficulty,
          isReady: true,
        );
      }
      return PlayerSeat(
        color: color,
        name: '${color.label} Slot',
        kind: PlayerKind.empty,
      );
    }).toList();
    _lobby = _lobby!.copyWith(seats: updated);
    _broadcastLobby();
  }

  bool startGame() {
    if (_lobby == null) return false;
    final activeCount = _lobby!.seats.where((s) => s.isActive).length;
    if (activeCount < 2) return false;
    _lobby = _lobby!.copyWith(started: true);
    _gameState = LudoEngine.createNewGame(
      seats: _lobby!.seats,
      rules: _lobby!.rules,
    );
    _broadcastLobby();
    _broadcastGameState();
    return true;
  }

  void hostRollDice({String? actorPeerId, int? forcedValue}) {
    final state = _gameState;
    if (state == null || state.phase != TurnPhase.waitingForRoll) return;
    final seat = state.seatFor(state.currentTurn);
    if (seat.kind == PlayerKind.human &&
        actorPeerId != null &&
        seat.peerId != actorPeerId) {
      return;
    }
    final (next, _) = LudoEngine.rollDice(state, forcedValue: forcedValue);
    _gameState = next;
    _broadcastGameState();
  }

  void hostMoveToken(int tokenId, {String? actorPeerId}) {
    final state = _gameState;
    if (state == null || state.phase != TurnPhase.waitingForMove) return;
    final seat = state.seatFor(state.currentTurn);
    if (seat.kind == PlayerKind.human &&
        actorPeerId != null &&
        seat.peerId != actorPeerId) {
      return;
    }
    try {
      final (next, _) = LudoEngine.moveToken(state, tokenId);
      _gameState = next;
      _broadcastGameState();
    } catch (_) {}
  }

  void sendHostChat(ChatMessage msg) {
    _emitAndBroadcastChat(msg);
  }

  void relayHostVoice(String base64Adpcm, double level) {
    _broadcast(
      NetEnvelope(
        type: 'voice',
        roomCode: _roomCode,
        senderId: hostId,
        payload: {'data': base64Adpcm, 'level': level},
      ),
    );
  }

  void _emitAndBroadcastChat(ChatMessage msg) {
    onChatMessage?.call(msg);
    _broadcast(NetEnvelope(
      type: 'chat',
      roomCode: _roomCode,
      senderId: msg.senderId,
      payload: msg.toJson(),
    ));
  }

  void _broadcastLobby() {
    if (_lobby == null) return;
    onLobbyChanged?.call(_lobby!);
    _broadcast(NetEnvelope(
      type: 'lobby',
      roomCode: _roomCode,
      senderId: hostId,
      payload: {'lobby': _lobby!.toJson()},
    ));
  }

  void _broadcastGameState() {
    if (_gameState == null) return;
    onGameStateChanged?.call(_gameState!);
    _broadcast(NetEnvelope(
      type: 'state',
      roomCode: _roomCode,
      senderId: hostId,
      payload: {'state': _gameState!.toJson()},
    ));
  }

  void _broadcast(NetEnvelope env, {String? excludePeerId}) {
    final encoded = env.encode();
    final dead = <String>[];
    _clients.forEach((peerId, ws) {
      if (peerId == excludePeerId) return;
      try {
        if (ws.readyState == WebSocket.open) {
          ws.add(encoded);
        } else {
          dead.add(peerId);
        }
      } catch (_) {
        dead.add(peerId);
      }
    });
    for (final id in dead) {
      _clients.remove(id);
    }
  }

  Future<void> stop() async {
    for (final ws in _clients.values) {
      try {
        await ws.close();
      } catch (_) {}
    }
    _clients.clear();
    _peerNames.clear();
    _peerColors.clear();
    _lobby = null;
    _gameState = null;
    await _server?.close(force: true);
    _server = null;
  }

  static String _generateCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random();
    return List.generate(4, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  /// Detects the best Wi-Fi / Hotspot LAN IPv4 address on this device.
  static Future<String> detectLocalIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      String? hotspotCandidate;
      String? lanCandidate;
      for (final iface in interfaces) {
        final name = iface.name.toLowerCase();
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (ip.startsWith('127.')) continue;
          if (ip.startsWith('192.168.43.') ||
              ip.startsWith('192.168.49.') ||
              name.contains('ap') ||
              name.contains('wlan')) {
            hotspotCandidate ??= ip;
          } else if (ip.startsWith('192.168.') ||
              ip.startsWith('10.') ||
              ip.startsWith('172.')) {
            lanCandidate ??= ip;
          }
        }
      }
      return hotspotCandidate ?? lanCandidate ?? '127.0.0.1';
    } catch (_) {
      return '127.0.0.1';
    }
  }
}
