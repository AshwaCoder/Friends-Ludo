import 'dart:async';
import 'dart:convert';
import 'dart:math';
import '../game/ludo_engine.dart';
import '../models/chat_message.dart';
import '../models/coin_rules.dart';
import '../models/ludo_types.dart';
import '../models/net_messages.dart';
import 'mqtt_relay.dart';

/// Zero-server instant Online multiplayer using MQTT 3.1.1 over TLS WebSockets.
///
/// Reliability & resilience guarantees:
/// - Room code's 1st letter pins the exact broker (`E`=EMQX, `H`=HiveMQ, `M`=Mosquitto).
/// - Waits for broker SUBACK before accepting or sending join handshakes.
/// - Publishes retained room `info` metadata so Guests immediately detect valid rooms.
/// - **Host migration:** if the host leaves explicitly OR drops silently (no heartbeat for 12s),
///   the next connected human player automatically takes over hosting without destroying the room!
/// - **1-minute rejoin grace window:** any dropped player (including a former host!) can rejoin
///   using the same room code within 60 seconds. If they don't rejoin in time, they are forfeited
///   and labelled `LOST`.
class ServerlessOnlineSession {
  static const String _topicPrefix = 'friendsludo/v1/rooms';
  static const Duration rejoinGraceDuration = Duration(seconds: 60);
  static const Duration heartbeatInterval = Duration(seconds: 4);
  static const Duration guestSilentTimeout = Duration(seconds: 14);
  static const Duration hostSilentTimeout = Duration(seconds: 12);

  final MqttWsTransport _transport = MqttWsTransport();
  final String peerId;
  final String playerName;

  bool isHost = false;
  String? roomCode;
  LudoColor? myColor;
  LobbyState? lobby;
  LudoGameState? gameState;

  final Map<String, String> _peerNames = {};
  final Map<String, LudoColor> _peerColors = {};
  final Map<String, int> _lastSeenMs = {};
  Timer? _heartbeatTimer;
  Timer? _presenceTimer;
  Completer<void>? _joinCompleter;
  bool _sawRoomInfo = false;
  bool _promotingToHost = false;

  void Function(LobbyState lobby)? onLobbyChanged;
  void Function(LudoGameState state)? onGameStateChanged;
  void Function(ChatMessage message)? onChatMessage;
  void Function(String peerId, String base64Adpcm, double level)? onVoiceFrame;
  void Function(String message)? onError;
  void Function(bool connected)? onConnectionChanged;

  ServerlessOnlineSession({
    required this.peerId,
    required this.playerName,
  }) {
    _transport.onMessage = _handleTopicMessage;
    _transport.onConnectionChanged = (c) => onConnectionChanged?.call(c);
    _transport.onReconnected = _handleReconnected;
    _transport.onError = (e) => onError?.call(e);
  }

  String get _infoTopic => '$_topicPrefix/$roomCode/info';
  String get _hostTopic => '$_topicPrefix/$roomCode/to_host';
  String get _roomTopic => '$_topicPrefix/$roomCode/broadcast';
  String get _voiceTopic => '$_topicPrefix/$roomCode/voice';

  bool get isConnected => _transport.isConnected;
  String? get activeBroker => _transport.activeBroker;

  static String _shortClientId(String rolePrefix) {
    final rng = Random();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final rand =
        List.generate(10, (_) => chars[rng.nextInt(chars.length)]).join();
    return 'fl${rolePrefix}_$rand';
  }

  static String _generateSuffix(int len) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random();
    return List.generate(len, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  Future<void> ensureConnected() => _transport.ensureConnected();

  void _touchPeer(String id) {
    _lastSeenMs[id] = DateTime.now().millisecondsSinceEpoch;
  }

  void _startPresenceTimers() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) => _sendHeartbeat());

    _presenceTimer?.cancel();
    _presenceTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _checkPresenceAndDeadlines(),
    );
  }

  void _stopPresenceTimers() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _presenceTimer?.cancel();
    _presenceTimer = null;
  }

  void _sendHeartbeat() {
    if (roomCode == null || !isConnected) return;
    _touchPeer(peerId);
    _publishRoom(NetEnvelope(
      type: 'heartbeat',
      roomCode: roomCode,
      senderId: peerId,
      payload: {
        'role': isHost ? 'host' : 'guest',
        'name': playerName,
      },
    ));
  }

  void _checkPresenceAndDeadlines() {
    final currentLobby = lobby;
    if (currentLobby == null || roomCode == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    if (isHost) {
      // 1. Mark silent connected human guests as disconnected with a 60s rejoin deadline
      if (currentLobby.started && gameState != null) {
        var lobbyChanged = false;
        var stateChanged = false;
        var updatedLobbySeats = List<PlayerSeat>.from(currentLobby.seats);
        var updatedState = gameState!;

        for (var i = 0; i < updatedState.seats.length; i++) {
          final seat = updatedState.seats[i];
          if (seat.kind != PlayerKind.human ||
              seat.peerId == null ||
              seat.peerId == peerId ||
              seat.isForfeited) {
            continue;
          }
          final pid = seat.peerId!;
          final lastSeen = _lastSeenMs[pid] ?? nowMs;
          final silentMs = nowMs - lastSeen;

          if (seat.isConnected && silentMs > guestSilentTimeout.inMilliseconds) {
            final deadline = nowMs + rejoinGraceDuration.inMilliseconds;
            final newSeat = seat.copyWith(
              isConnected: false,
              disconnectDeadlineMs: deadline,
            );
            final gSeats = List<PlayerSeat>.from(updatedState.seats);
            gSeats[i] = newSeat;
            updatedState = updatedState.copyWith(seats: gSeats);
            stateChanged = true;

            final lIdx = updatedLobbySeats.indexWhere((s) => s.color == seat.color);
            if (lIdx >= 0) {
              updatedLobbySeats[lIdx] = updatedLobbySeats[lIdx].copyWith(
                isConnected: false,
                disconnectDeadlineMs: deadline,
              );
              lobbyChanged = true;
            }
            _emitSystemChat(
              '${seat.name} disconnected. 60s to rejoin with code $roomCode!',
            );
          } else if (!seat.isConnected &&
              seat.disconnectDeadlineMs != null &&
              nowMs >= seat.disconnectDeadlineMs! &&
              updatedState.phase != TurnPhase.gameOver) {
            updatedState = LudoEngine.forfeitPlayer(
              updatedState,
              seat.color,
              reason: '${seat.name} did not rejoin within 1 min — LOST!',
            );
            stateChanged = true;

            final lIdx = updatedLobbySeats.indexWhere((s) => s.color == seat.color);
            if (lIdx >= 0) {
              updatedLobbySeats[lIdx] = updatedLobbySeats[lIdx].copyWith(
                isConnected: false,
                isForfeited: true,
                clearDisconnectDeadline: true,
              );
              lobbyChanged = true;
            }
            _emitSystemChat(
              '${seat.name} did not rejoin within 1 min — forfeited (LOST).',
            );
          }
        }

        if (lobbyChanged) {
          lobby = currentLobby.copyWith(seats: updatedLobbySeats);
          _broadcastLobby();
        }
        if (stateChanged) {
          gameState = updatedState;
          _broadcastState();
        }
      }
      return;
    }

    // Guest side: detect silent host drop and deterministically migrate host!
    if (!_promotingToHost && isConnected) {
      final hostId = currentLobby.hostId;
      final lastHostSeen = _lastSeenMs[hostId];
      if (lastHostSeen != null &&
          nowMs - lastHostSeen > hostSilentTimeout.inMilliseconds) {
        final candidateId = _electNextHost(currentLobby, oldHostId: hostId);
        if (candidateId == peerId) {
          unawaited(_promoteSelfToHost(oldHostId: hostId));
        }
      }
    }
  }

  /// Deterministically chooses the next connected human player (seat order Red→Green→Yellow→Blue)
  /// to take over hosting when the current host leaves or drops.
  String? _electNextHost(LobbyState currentLobby, {required String oldHostId}) {
    final seats = gameState?.seats ?? currentLobby.seats;
    for (final seat in seats) {
      if (seat.kind == PlayerKind.human &&
          !seat.isForfeited &&
          seat.isConnected &&
          seat.peerId != null &&
          seat.peerId != oldHostId) {
        return seat.peerId;
      }
    }
    return null;
  }

  Future<void> _promoteSelfToHost({
    required String oldHostId,
    String? oldHostName,
  }) async {
    if (isHost || _promotingToHost || lobby == null || roomCode == null) return;
    _promotingToHost = true;
    try {
      await _transport.subscribeAndWait([_hostTopic]);
      isHost = true;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final deadline = nowMs + rejoinGraceDuration.inMilliseconds;
      final resolvedOldName = oldHostName ??
          _peerNames[oldHostId] ??
          lobby!.seats
              .where((s) => s.peerId == oldHostId)
              .map((s) => s.name)
              .firstOrNullSafe ??
          'Host';

      final started = lobby!.started;
      final updatedLobbySeats = lobby!.seats.map((s) {
        if (s.peerId == oldHostId) {
          if (!started) {
            return PlayerSeat(
              color: s.color,
              name: '${s.color.label} Slot',
              kind: PlayerKind.empty,
            );
          }
          return s.isForfeited
              ? s
              : s.copyWith(
                  isConnected: false,
                  disconnectDeadlineMs: s.disconnectDeadlineMs ?? deadline,
                );
        }
        return s;
      }).toList();

      lobby = lobby!.copyWith(
        hostId: peerId,
        seats: updatedLobbySeats,
      );

      if (gameState != null && started) {
        final updatedGameSeats = gameState!.seats.map((s) {
          if (s.peerId == oldHostId && !s.isForfeited) {
            return s.copyWith(
              isConnected: false,
              disconnectDeadlineMs: s.disconnectDeadlineMs ?? deadline,
            );
          }
          return s;
        }).toList();
        gameState = gameState!.copyWith(seats: updatedGameSeats);
      }

      _touchPeer(peerId);
      _publishRetainedInfo();
      _publishRoom(NetEnvelope(
        type: 'host_transfer',
        roomCode: roomCode,
        senderId: peerId,
        payload: {
          'newHostId': peerId,
          'oldHostId': oldHostId,
          'lobby': lobby!.toJson(),
          if (gameState != null) 'state': gameState!.toJson(),
        },
      ));
      _broadcastLobby();
      if (gameState != null) _broadcastState();
      _emitSystemChat(
        started
            ? '$resolvedOldName left — $playerName is now host! ($resolvedOldName has 60s to rejoin.)'
            : '$resolvedOldName left — $playerName is now host!',
      );
    } finally {
      _promotingToHost = false;
    }
  }

  void _handleReconnected() {
    _touchPeer(peerId);
    if (isHost && roomCode != null) {
      _publishRetainedInfo();
      if (lobby != null) {
        _publishRoom(NetEnvelope(
          type: 'lobby',
          roomCode: roomCode,
          senderId: peerId,
          payload: {'lobby': lobby!.toJson()},
        ));
      }
      if (gameState != null) {
        _publishRoom(NetEnvelope(
          type: 'state',
          roomCode: roomCode,
          senderId: peerId,
          payload: {'state': gameState!.toJson()},
        ));
      }
      _sendHeartbeat();
    } else if (!isHost && roomCode != null) {
      // Always re-announce presence on reconnect so host clears any disconnect timer
      _sendJoinRequest();
    }
  }

  Future<String> createRoom() async {
    await dispose();
    isHost = true;
    myColor = LudoColor.red;

    // Connect first so the room code embeds the exact broker tag (`E`/`H`/`M`).
    await _transport.connect(clientId: _shortClientId('h'));
    final tag = MqttWsTransport.brokerTagFor(_transport.activeBroker);
    roomCode = '$tag${_generateSuffix(5)}';

    await _transport.subscribeAndWait([_hostTopic, _roomTopic, _voiceTopic]);

    final seats = LudoColor.values.map((color) {
      if (color == LudoColor.red) {
        return PlayerSeat(
          color: color,
          name: playerName,
          kind: PlayerKind.human,
          peerId: peerId,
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

    _peerNames[peerId] = playerName;
    _peerColors[peerId] = LudoColor.red;
    _touchPeer(peerId);

    lobby = LobbyState(
      roomCode: roomCode!,
      hostId: peerId,
      seats: seats,
      rules: const LudoRules(),
      entryFee: CoinRules.defaultOnlineStake,
    );
    _publishRetainedInfo();
    _startPresenceTimers();
    _sendHeartbeat();
    onLobbyChanged?.call(lobby!);
    return roomCode!;
  }

  void _publishRetainedInfo() {
    if (!isHost || roomCode == null || !isConnected) return;
    _transport.publish(
      _infoTopic,
      jsonEncode({
        'roomCode': roomCode,
        'hostId': peerId,
        'hostName': playerName,
        'started': lobby?.started ?? false,
        'updatedAt': DateTime.now().toIso8601String(),
      }),
      retain: true,
    );
  }

  void _clearRetainedInfo() {
    if (!isHost || roomCode == null || !isConnected) return;
    _transport.publish(_infoTopic, '', retain: true);
  }

  void _sendJoinRequest() {
    if (roomCode == null || !isConnected) return;
    _publishHost(NetEnvelope(
      type: 'join',
      roomCode: roomCode,
      senderId: peerId,
      payload: {'name': playerName, 'roomCode': roomCode},
    ));
  }

  Future<void> joinRoom(String code) async {
    await dispose();
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.length < 4) {
      throw ArgumentError('Please enter a valid room code.');
    }

    isHost = false;
    roomCode = cleanCode;
    _sawRoomInfo = false;
    _joinCompleter = Completer<void>();

    // Connect to the exact broker encoded in the room code (falls back for legacy codes).
    final brokers = MqttWsTransport.brokersForRoomCode(cleanCode);
    await _transport.connect(
      clientId: _shortClientId('g'),
      brokers: brokers,
    );

    await _transport.subscribeAndWait([_infoTopic, _roomTopic, _voiceTopic]);
    _sendJoinRequest();

    // Retry join every 1.6s in case Host is briefly migrating or switching apps
    final retryTimer = Timer.periodic(const Duration(milliseconds: 1600), (_) {
      if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
        if (isConnected) {
          _sendJoinRequest();
        } else {
          _transport.ensureConnected();
        }
      }
    });

    try {
      await _joinCompleter!.future.timeout(const Duration(seconds: 14));
      _startPresenceTimers();
      _sendHeartbeat();
    } on TimeoutException {
      final foundRoom = _sawRoomInfo;
      await dispose();
      throw StateError(
        foundRoom
            ? 'Found room $cleanCode, but the host did not respond yet. Ask the host to switch back to Friends Ludo.'
            : 'Room $cleanCode was not found. Double-check the code or ask the host to create a room.',
      );
    } finally {
      retryTimer.cancel();
      _joinCompleter = null;
    }
  }

  void _handleTopicMessage(String topic, String raw, bool retained) {
    if (topic == _infoTopic) {
      if (!isHost && raw.trim().isNotEmpty) {
        try {
          final info = jsonDecode(raw) as Map<String, dynamic>;
          if (info['roomCode'] == roomCode) {
            _sawRoomInfo = true;
            final infoHostId = info['hostId'] as String?;
            if (infoHostId != null) _touchPeer(infoHostId);
          }
        } catch (_) {}
      }
      return;
    }

    final env = NetEnvelope.tryDecode(raw);
    if (env == null) return;
    if (env.senderId != null && env.senderId!.isNotEmpty) {
      _touchPeer(env.senderId!);
    }

    if (topic == _voiceTopic) {
      if (env.senderId != null && env.senderId != peerId) {
        final data = env.payload['data'] as String? ?? '';
        final level = (env.payload['level'] as num?)?.toDouble() ?? 0.0;
        if (data.isNotEmpty) {
          onVoiceFrame?.call(env.senderId!, data, level);
        }
      }
      return;
    }

    if (isHost && topic == _hostTopic) {
      _handleHostInbox(env);
      return;
    }

    if (topic == _roomTopic) {
      _handleBroadcast(env);
    }
  }

  void _handleHostInbox(NetEnvelope env) {
    final from = env.senderId;
    if (from == null || from.isEmpty || from == peerId) return;

    switch (env.type) {
      case 'join':
        _hostHandleJoin(from, env.payload);
        break;
      case 'ready':
        _updateSeatByPeer(
          from,
          (s) => s.copyWith(isReady: env.payload['isReady'] as bool? ?? false),
        );
        break;
      case 'pick_color':
        _hostSwapColor(
          from,
          LudoColor.fromName(env.payload['color'] as String? ?? ''),
        );
        break;
      case 'roll_request':
        hostRollDice(actorPeerId: from);
        break;
      case 'move_request':
        final tokenId = env.payload['tokenId'] as int?;
        if (tokenId != null) hostMoveToken(tokenId, actorPeerId: from);
        break;
      case 'leave':
        _hostHandleLeave(from);
        break;
    }
  }

  void _hostHandleJoin(String from, Map<String, dynamic> payload) {
    final currentLobby = lobby;
    if (currentLobby == null) return;

    final rawName = (payload['name'] as String?)?.trim();
    final safeName = (rawName == null || rawName.isEmpty) ? 'Friend' : rawName;
    _peerNames[from] = safeName;
    _touchPeer(from);

    // 1. Exact peerId match (handles normal reconnects AND former host rejoining!)
    var existingIdx = currentLobby.seats.indexWhere((s) => s.peerId == from);

    // 2. Fallback: match disconnected human seat by exact name (if peerId changed)
    if (existingIdx < 0 && currentLobby.started) {
      final lower = safeName.toLowerCase();
      existingIdx = currentLobby.seats.indexWhere(
        (s) =>
            s.kind == PlayerKind.human &&
            !s.isConnected &&
            !s.isForfeited &&
            s.name.trim().toLowerCase() == lower,
      );
    }

    var wasRejoin = false;
    if (existingIdx >= 0) {
      final existing = currentLobby.seats[existingIdx];
      if (existing.isForfeited) {
        _publishRoom(NetEnvelope(
          type: 'error',
          roomCode: roomCode,
          senderId: peerId,
          payload: {
            'targetPeerId': from,
            'message':
                'Your 1-minute rejoin window expired. You forfeited this game (LOST).',
          },
        ));
        return;
      }

      wasRejoin = !existing.isConnected && currentLobby.started;
      final updated = List<PlayerSeat>.from(currentLobby.seats);
      updated[existingIdx] = existing.copyWith(
        isConnected: true,
        clearDisconnectDeadline: true,
        name: safeName,
        peerId: from,
      );
      lobby = currentLobby.copyWith(seats: updated);
      _peerColors[from] = updated[existingIdx].color;

      if (gameState != null) {
        final gSeats = gameState!.seats.map((s) {
          if (s.color == updated[existingIdx].color) {
            return s.copyWith(
              isConnected: true,
              clearDisconnectDeadline: true,
              name: safeName,
              peerId: from,
            );
          }
          return s;
        }).toList();
        gameState = gameState!.copyWith(
          seats: gSeats,
          lastEventMessage: wasRejoin
              ? '$safeName rejoined the game!'
              : gameState!.lastEventMessage,
        );
      }
    } else if (!currentLobby.started) {
      final emptyIdx = currentLobby.seats.indexWhere((s) => !s.isActive);
      if (emptyIdx < 0) {
        _publishRoom(NetEnvelope(
          type: 'error',
          roomCode: roomCode,
          senderId: peerId,
          payload: {'targetPeerId': from, 'message': 'Room is full (4/4).'},
        ));
        return;
      }
      final updated = List<PlayerSeat>.from(currentLobby.seats);
      updated[emptyIdx] = updated[emptyIdx].copyWith(
        name: safeName,
        kind: PlayerKind.human,
        peerId: from,
        isReady: false,
        isConnected: true,
        isForfeited: false,
        clearDisconnectDeadline: true,
      );
      lobby = currentLobby.copyWith(seats: updated);
      _peerColors[from] = updated[emptyIdx].color;
    } else {
      _publishRoom(NetEnvelope(
        type: 'error',
        roomCode: roomCode,
        senderId: peerId,
        payload: {'targetPeerId': from, 'message': 'Game already started.'},
      ));
      return;
    }

    _publishRoom(NetEnvelope(
      type: 'joined',
      roomCode: roomCode,
      senderId: peerId,
      payload: {
        'targetPeerId': from,
        'yourColor': _peerColors[from]?.name,
        'lobby': lobby!.toJson(),
        if (gameState != null) 'state': gameState!.toJson(),
      },
    ));
    _broadcastLobby();
    if (gameState != null) _broadcastState();
    _emitSystemChat(
      wasRejoin ? '$safeName rejoined the game!' : '$safeName joined the room!',
    );
  }

  void _hostHandleLeave(String from) {
    final currentLobby = lobby;
    if (currentLobby == null) return;
    final name = _peerNames[from] ??
        currentLobby.seats
            .where((s) => s.peerId == from)
            .map((s) => s.name)
            .firstOrNullSafe ??
        'Friend';

    if (!currentLobby.started) {
      final updated = currentLobby.seats.map((s) {
        if (s.peerId == from) {
          return PlayerSeat(
            color: s.color,
            name: '${s.color.label} Slot',
            kind: PlayerKind.empty,
          );
        }
        return s;
      }).toList();
      lobby = currentLobby.copyWith(seats: updated);
      _broadcastLobby();
      _emitSystemChat('$name left the room.');
    } else {
      final deadline =
          DateTime.now().millisecondsSinceEpoch + rejoinGraceDuration.inMilliseconds;
      final updatedLobbySeats = currentLobby.seats.map((s) {
        if (s.peerId == from && !s.isForfeited) {
          return s.copyWith(
            isConnected: false,
            disconnectDeadlineMs: s.disconnectDeadlineMs ?? deadline,
          );
        }
        return s;
      }).toList();
      lobby = currentLobby.copyWith(seats: updatedLobbySeats);
      _broadcastLobby();

      if (gameState != null) {
        final seats = gameState!.seats.map((s) {
          if (s.peerId == from && !s.isForfeited) {
            return s.copyWith(
              isConnected: false,
              disconnectDeadlineMs: s.disconnectDeadlineMs ?? deadline,
            );
          }
          return s;
        }).toList();
        gameState = gameState!.copyWith(
          seats: seats,
          lastEventMessage: '$name left — 60s to rejoin!',
        );
        _broadcastState();
      }
      _emitSystemChat('$name left! 60 seconds to rejoin with code $roomCode.');
    }
  }

  void _hostSwapColor(String from, LudoColor desired) {
    final currentLobby = lobby;
    if (currentLobby == null || currentLobby.started) return;
    final currentIdx = currentLobby.seats.indexWhere((s) => s.peerId == from);
    final targetIdx = currentLobby.seats.indexWhere((s) => s.color == desired);
    if (currentIdx < 0 || targetIdx < 0 || currentIdx == targetIdx) return;

    final targetSeat = currentLobby.seats[targetIdx];
    if (targetSeat.kind == PlayerKind.human) return;

    final updated = List<PlayerSeat>.from(currentLobby.seats);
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
    _peerColors[from] = desired;
    lobby = currentLobby.copyWith(seats: updated);
    _broadcastLobby();
  }

  void _updateSeatByPeer(
    String from,
    PlayerSeat Function(PlayerSeat) transform,
  ) {
    if (lobby == null) return;
    final updated = lobby!.seats
        .map((s) => s.peerId == from ? transform(s) : s)
        .toList();
    lobby = lobby!.copyWith(seats: updated);
    _broadcastLobby();
  }

  void _handleBroadcast(NetEnvelope env) {
    switch (env.type) {
      case 'heartbeat':
        final from = env.senderId;
        if (from != null && from != peerId) {
          _touchPeer(from);
          final name = env.payload['name'] as String?;
          if (name != null && name.isNotEmpty) _peerNames[from] = name;
        }
        break;
      case 'host_transfer':
        final newHostId = env.payload['newHostId'] as String?;
        final oldHostId = env.payload['oldHostId'] as String?;
        if (env.payload['lobby'] is Map) {
          lobby = LobbyState.fromJson(
            Map<String, dynamic>.from(env.payload['lobby'] as Map),
          );
          for (final s in lobby!.seats) {
            if (s.peerId == peerId) myColor = s.color;
          }
          onLobbyChanged?.call(lobby!);
        }
        if (env.payload['state'] is Map) {
          gameState = LudoGameState.fromJson(
            Map<String, dynamic>.from(env.payload['state'] as Map),
          );
          onGameStateChanged?.call(gameState!);
        }
        if (newHostId == peerId && !isHost) {
          unawaited(_promoteSelfToHost(
            oldHostId: oldHostId ?? '',
          ));
        } else if (newHostId != null && newHostId != peerId) {
          isHost = false;
          _touchPeer(newHostId);
        }
        break;
      case 'joined':
        final target = env.payload['targetPeerId'] as String?;
        if (target == peerId) {
          if (env.payload['yourColor'] is String) {
            myColor = LudoColor.fromName(env.payload['yourColor'] as String);
          }
          if (env.payload['lobby'] is Map) {
            lobby = LobbyState.fromJson(
              Map<String, dynamic>.from(env.payload['lobby'] as Map),
            );
            _touchPeer(lobby!.hostId);
            onLobbyChanged?.call(lobby!);
          }
          if (env.payload['state'] is Map) {
            gameState = LudoGameState.fromJson(
              Map<String, dynamic>.from(env.payload['state'] as Map),
            );
            onGameStateChanged?.call(gameState!);
          }
          if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
            _joinCompleter!.complete();
          }
        }
        break;
      case 'lobby':
        if (isHost) return;
        if (env.payload['lobby'] is Map) {
          final incoming = LobbyState.fromJson(
            Map<String, dynamic>.from(env.payload['lobby'] as Map),
          );
          lobby = incoming;
          _touchPeer(incoming.hostId);
          for (final s in incoming.seats) {
            if (s.peerId == peerId) myColor = s.color;
          }
          onLobbyChanged?.call(incoming);
        }
        break;
      case 'state':
        if (isHost) return;
        if (env.payload['state'] is Map) {
          final incoming = LudoGameState.fromJson(
            Map<String, dynamic>.from(env.payload['state'] as Map),
          );
          gameState = incoming;
          onGameStateChanged?.call(incoming);
        }
        break;
      case 'chat':
        onChatMessage?.call(ChatMessage.fromJson(env.payload));
        break;
      case 'error':
        final target = env.payload['targetPeerId'] as String?;
        if (target == null || target == peerId) {
          final msg = env.payload['message'] as String? ?? 'Room error';
          if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
            _joinCompleter!.completeError(StateError(msg));
          } else {
            onError?.call(msg);
          }
        }
        break;
    }
  }

  void _emitSystemChat(String text) {
    final msg = ChatMessage(
      id: 'sys_${DateTime.now().microsecondsSinceEpoch}',
      senderId: 'system',
      senderName: 'System',
      text: text,
      isSystem: true,
      timestamp: DateTime.now(),
    );
    _publishRoom(NetEnvelope(
      type: 'chat',
      roomCode: roomCode,
      senderId: 'system',
      payload: msg.toJson(),
    ));
  }

  void toggleBot(LudoColor color, {AiDifficulty difficulty = AiDifficulty.medium}) {
    if (!isHost || lobby == null || lobby!.started) return;
    final updated = lobby!.seats.map((s) {
      if (s.color != color || s.kind == PlayerKind.human) return s;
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
    lobby = lobby!.copyWith(seats: updated);
    _broadcastLobby();
  }

  void updateRules(LudoRules rules) {
    if (!isHost || lobby == null || lobby!.started) return;
    lobby = lobby!.copyWith(rules: rules);
    _broadcastLobby();
  }

  void updateEntryFee(int entryFee) {
    if (!isHost || lobby == null || lobby!.started) return;
    final sanitized = entryFee < 0 ? 0 : entryFee;
    lobby = lobby!.copyWith(entryFee: sanitized);
    _broadcastLobby();
  }

  void sendReady(bool ready) {
    if (isHost) {
      _updateSeatByPeer(peerId, (s) => s.copyWith(isReady: ready));
    } else {
      _publishHost(NetEnvelope(
        type: 'ready',
        roomCode: roomCode,
        senderId: peerId,
        payload: {'isReady': ready},
      ));
    }
  }

  void pickColor(LudoColor color) {
    if (isHost) {
      _hostSwapColor(peerId, color);
    } else {
      _publishHost(NetEnvelope(
        type: 'pick_color',
        roomCode: roomCode,
        senderId: peerId,
        payload: {'color': color.name},
      ));
    }
  }

  bool startGame() {
    if (!isHost || lobby == null) return false;
    final activeCount = lobby!.seats.where((s) => s.isActive).length;
    if (activeCount < 2) return false;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final s in lobby!.seats) {
      if (s.peerId != null) _lastSeenMs[s.peerId!] = nowMs;
    }
    final fee = lobby!.entryFee;
    final pot = CoinRules.winnerPrizeFor(
      entryFee: fee,
      playerCount: activeCount,
    );
    lobby = lobby!.copyWith(started: true);
    gameState = LudoEngine.createNewGame(
      seats: lobby!.seats,
      rules: lobby!.rules,
      entryFee: fee,
      prizePot: pot,
    );
    _publishRetainedInfo();
    _broadcastLobby();
    _broadcastState();
    return true;
  }

  void requestRoll({int? forcedValue}) {
    if (isHost) {
      hostRollDice(actorPeerId: peerId, forcedValue: forcedValue);
    } else {
      _publishHost(NetEnvelope(
        type: 'roll_request',
        roomCode: roomCode,
        senderId: peerId,
      ));
    }
  }

  void requestMove(int tokenId) {
    if (isHost) {
      hostMoveToken(tokenId, actorPeerId: peerId);
    } else {
      _publishHost(NetEnvelope(
        type: 'move_request',
        roomCode: roomCode,
        senderId: peerId,
        payload: {'tokenId': tokenId},
      ));
    }
  }

  void hostRollDice({String? actorPeerId, int? forcedValue}) {
    final s = gameState;
    if (!isHost || s == null || s.phase != TurnPhase.waitingForRoll) return;
    final seat = s.seatFor(s.currentTurn);
    if (seat.isForfeited) return;
    if (seat.kind == PlayerKind.human &&
        actorPeerId != null &&
        seat.peerId != actorPeerId) {
      return;
    }
    final (next, _) = LudoEngine.rollDice(s, forcedValue: forcedValue);
    gameState = next;
    _broadcastState();
  }

  void hostMoveToken(int tokenId, {String? actorPeerId}) {
    final s = gameState;
    if (!isHost || s == null || s.phase != TurnPhase.waitingForMove) return;
    final seat = s.seatFor(s.currentTurn);
    if (seat.isForfeited) return;
    if (seat.kind == PlayerKind.human &&
        actorPeerId != null &&
        seat.peerId != actorPeerId) {
      return;
    }
    try {
      final (next, _) = LudoEngine.moveToken(s, tokenId);
      gameState = next;
      _broadcastState();
    } catch (_) {}
  }

  void sendChat(ChatMessage message) {
    _publishRoom(NetEnvelope(
      type: 'chat',
      roomCode: roomCode,
      senderId: peerId,
      payload: message.toJson(),
    ));
  }

  void sendVoice(String base64Adpcm, double level) {
    if (roomCode == null || !isConnected) return;
    _transport.publish(
      _voiceTopic,
      NetEnvelope(
        type: 'voice',
        roomCode: roomCode,
        senderId: peerId,
        payload: {'data': base64Adpcm, 'level': level},
      ).encode(),
    );
  }

  void _broadcastLobby() {
    if (lobby == null) return;
    onLobbyChanged?.call(lobby!);
    _publishRoom(NetEnvelope(
      type: 'lobby',
      roomCode: roomCode,
      senderId: peerId,
      payload: {'lobby': lobby!.toJson()},
    ));
  }

  void _broadcastState() {
    if (gameState == null) return;
    onGameStateChanged?.call(gameState!);
    _publishRoom(NetEnvelope(
      type: 'state',
      roomCode: roomCode,
      senderId: peerId,
      payload: {'state': gameState!.toJson()},
    ));
  }

  void _publishRoom(NetEnvelope env) {
    if (roomCode == null || !isConnected) return;
    _transport.publish(_roomTopic, env.encode());
  }

  void _publishHost(NetEnvelope env) {
    if (roomCode == null || !isConnected) return;
    _transport.publish(_hostTopic, env.encode());
  }

  Future<void> dispose() async {
    _stopPresenceTimers();
    if (roomCode != null && isConnected && lobby != null) {
      if (isHost) {
        final nextHostId = _electNextHost(lobby!, oldHostId: peerId);
        if (nextHostId != null) {
          // Hand off hosting cleanly so the room NEVER dies when the host leaves!
          final deadline = DateTime.now().millisecondsSinceEpoch +
              rejoinGraceDuration.inMilliseconds;
          final started = lobby!.started;
          final updatedLobbySeats = lobby!.seats.map((s) {
            if (s.peerId == peerId) {
              if (!started) {
                return PlayerSeat(
                  color: s.color,
                  name: '${s.color.label} Slot',
                  kind: PlayerKind.empty,
                );
              }
              return s.isForfeited
                  ? s
                  : s.copyWith(
                      isConnected: false,
                      disconnectDeadlineMs: s.disconnectDeadlineMs ?? deadline,
                    );
            }
            return s;
          }).toList();
          final handoffLobby = lobby!.copyWith(
            hostId: nextHostId,
            seats: updatedLobbySeats,
          );
          LudoGameState? handoffState = gameState;
          if (handoffState != null && started) {
            final gSeats = handoffState.seats.map((s) {
              if (s.peerId == peerId && !s.isForfeited) {
                return s.copyWith(
                  isConnected: false,
                  disconnectDeadlineMs: s.disconnectDeadlineMs ?? deadline,
                );
              }
              return s;
            }).toList();
            handoffState = handoffState.copyWith(
              seats: gSeats,
              lastEventMessage: '$playerName left — 60s to rejoin!',
            );
          }

          _publishRoom(NetEnvelope(
            type: 'host_transfer',
            roomCode: roomCode,
            senderId: peerId,
            payload: {
              'newHostId': nextHostId,
              'oldHostId': peerId,
              'lobby': handoffLobby.toJson(),
              if (handoffState != null) 'state': handoffState.toJson(),
            },
          ));
          _emitSystemChat(
            started
                ? '$playerName left — room transferred! 60s to rejoin with code $roomCode.'
                : '$playerName left — hosting transferred.',
          );
          // Give the broker a brief beat to flush the handoff frame before closing WS.
          await Future<void>.delayed(const Duration(milliseconds: 120));
        } else {
          // No other connected human players left — clean up room metadata.
          _clearRetainedInfo();
        }
      } else {
        _publishHost(NetEnvelope(
          type: 'leave',
          roomCode: roomCode,
          senderId: peerId,
        ));
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
    }

    await _transport.disconnect();
    lobby = null;
    gameState = null;
    _sawRoomInfo = false;
    _promotingToHost = false;
    _peerNames.clear();
    _peerColors.clear();
    _lastSeenMs.clear();
  }
}

extension _SafeFirstOrNull<T> on Iterable<T> {
  T? get firstOrNullSafe {
    final it = iterator;
    return it.moveNext() ? it.current : null;
  }
}
