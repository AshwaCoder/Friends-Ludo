import 'dart:async';
import 'dart:io';
import '../models/chat_message.dart';
import '../models/ludo_types.dart';
import '../models/net_messages.dart';
import 'lan_host_server.dart';

/// Unified WebSocket client used for BOTH:
/// 1. Joining a friend's LAN/Hotspot P2P room (no internet)
/// 2. Hosting or joining an Online room via the WebSocket relay server
class MultiplayerClient {
  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;

  String peerId;
  String? roomCode;
  LudoColor? assignedColor;
  bool _connected = false;

  void Function(LobbyState lobby)? onLobbyChanged;
  void Function(LudoGameState state)? onGameStateChanged;
  void Function(ChatMessage message)? onChatMessage;
  void Function(String peerId, String base64Adpcm, double level)? onVoiceFrame;
  void Function(String message)? onError;
  void Function(bool connected)? onConnectionChanged;

  MultiplayerClient({required this.peerId});

  bool get isConnected => _connected;

  /// Connects to a LAN host `ws://ip:port/ws` and joins [roomCode].
  Future<void> joinLan({
    required String hostIpOrUri,
    required int port,
    required String playerName,
    String? roomCode,
  }) async {
    await disconnect();
    final trimmed = hostIpOrUri.trim();
    final uri = trimmed.startsWith('ws://') || trimmed.startsWith('wss://')
        ? trimmed
        : 'ws://$trimmed:$port/ws';

    final ws = await WebSocket.connect(uri).timeout(const Duration(seconds: 7));
    _attach(ws);
    send(NetEnvelope(
      type: 'join',
      roomCode: roomCode?.trim().toUpperCase(),
      senderId: peerId,
      payload: {
        'name': playerName,
        if (roomCode != null && roomCode.trim().isNotEmpty)
          'roomCode': roomCode.trim().toUpperCase(),
      },
    ));
  }

  /// Connects to the Online relay server and creates a new room.
  Future<void> createOnlineRoom({
    required String serverUrl,
    required String playerName,
  }) async {
    await disconnect();
    final ws =
        await WebSocket.connect(serverUrl).timeout(const Duration(seconds: 10));
    _attach(ws);
    send(NetEnvelope(
      type: 'create_room',
      senderId: peerId,
      payload: {'name': playerName},
    ));
  }

  /// Connects to the Online relay server and joins an existing room by code.
  Future<void> joinOnlineRoom({
    required String serverUrl,
    required String roomCode,
    required String playerName,
  }) async {
    await disconnect();
    final ws =
        await WebSocket.connect(serverUrl).timeout(const Duration(seconds: 10));
    _attach(ws);
    send(NetEnvelope(
      type: 'join_room',
      roomCode: roomCode.trim().toUpperCase(),
      senderId: peerId,
      payload: {
        'name': playerName,
        'roomCode': roomCode.trim().toUpperCase(),
      },
    ));
  }

  void _attach(WebSocket ws) {
    _socket = ws;
    _connected = true;
    onConnectionChanged?.call(true);

    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      send(NetEnvelope(type: 'ping', roomCode: roomCode, senderId: peerId));
    });

    _sub = ws.listen(
      (dynamic raw) {
        if (raw is! String) return;
        final env = NetEnvelope.tryDecode(raw);
        if (env == null) return;
        _handleEnvelope(env);
      },
      onDone: () {
        _connected = false;
        _pingTimer?.cancel();
        onConnectionChanged?.call(false);
      },
      onError: (Object err) {
        _connected = false;
        _pingTimer?.cancel();
        onConnectionChanged?.call(false);
        onError?.call('Connection lost: $err');
      },
    );
  }

  void _handleEnvelope(NetEnvelope env) {
    switch (env.type) {
      case 'joined':
      case 'room_created':
        roomCode = env.roomCode ?? (env.payload['roomCode'] as String?);
        if (env.payload['yourPeerId'] is String) {
          peerId = env.payload['yourPeerId'] as String;
        }
        if (env.payload['yourColor'] is String) {
          assignedColor = LudoColor.fromName(env.payload['yourColor'] as String);
        }
        if (env.payload['lobby'] is Map) {
          onLobbyChanged?.call(
            LobbyState.fromJson(
              Map<String, dynamic>.from(env.payload['lobby'] as Map),
            ),
          );
        }
        if (env.payload['state'] is Map) {
          onGameStateChanged?.call(
            LudoGameState.fromJson(
              Map<String, dynamic>.from(env.payload['state'] as Map),
            ),
          );
        }
        break;
      case 'lobby':
        if (env.payload['lobby'] is Map) {
          final lobby = LobbyState.fromJson(
            Map<String, dynamic>.from(env.payload['lobby'] as Map),
          );
          roomCode = lobby.roomCode;
          for (final seat in lobby.seats) {
            if (seat.peerId == peerId) assignedColor = seat.color;
          }
          onLobbyChanged?.call(lobby);
        }
        break;
      case 'state':
        if (env.payload['state'] is Map) {
          onGameStateChanged?.call(
            LudoGameState.fromJson(
              Map<String, dynamic>.from(env.payload['state'] as Map),
            ),
          );
        }
        break;
      case 'chat':
        onChatMessage?.call(ChatMessage.fromJson(env.payload));
        break;
      case 'voice':
        final from = env.senderId ?? '';
        final data = env.payload['data'] as String? ?? '';
        final level = (env.payload['level'] as num?)?.toDouble() ?? 0.0;
        if (from.isNotEmpty && from != peerId && data.isNotEmpty) {
          onVoiceFrame?.call(from, data, level);
        }
        break;
      case 'error':
        onError?.call(env.payload['message'] as String? ?? 'Server error');
        break;
      case 'pong':
        break;
    }
  }

  void sendReady(bool isReady) {
    send(NetEnvelope(
      type: 'ready',
      roomCode: roomCode,
      senderId: peerId,
      payload: {'isReady': isReady},
    ));
  }

  void pickColor(LudoColor color) {
    send(NetEnvelope(
      type: 'pick_color',
      roomCode: roomCode,
      senderId: peerId,
      payload: {'color': color.name},
    ));
  }

  void requestRoll() {
    send(NetEnvelope(
      type: 'roll_request',
      roomCode: roomCode,
      senderId: peerId,
    ));
  }

  void requestMove(int tokenId) {
    send(NetEnvelope(
      type: 'move_request',
      roomCode: roomCode,
      senderId: peerId,
      payload: {'tokenId': tokenId},
    ));
  }

  void sendRules(LudoRules rules) {
    send(NetEnvelope(
      type: 'update_rules',
      roomCode: roomCode,
      senderId: peerId,
      payload: {'rules': rules.toJson()},
    ));
  }

  void toggleBot(LudoColor color) {
    send(NetEnvelope(
      type: 'toggle_bot',
      roomCode: roomCode,
      senderId: peerId,
      payload: {'color': color.name},
    ));
  }

  void requestStartGame() {
    send(NetEnvelope(
      type: 'start_game',
      roomCode: roomCode,
      senderId: peerId,
    ));
  }

  void sendChat(ChatMessage message) {
    send(NetEnvelope(
      type: 'chat',
      roomCode: roomCode,
      senderId: peerId,
      payload: message.toJson(),
    ));
  }

  void sendVoice(String base64Adpcm, double level) {
    send(NetEnvelope(
      type: 'voice',
      roomCode: roomCode,
      senderId: peerId,
      payload: {'data': base64Adpcm, 'level': level},
    ));
  }

  void send(NetEnvelope env) {
    try {
      if (_socket != null && _socket!.readyState == WebSocket.open) {
        _socket!.add(env.encode());
      }
    } catch (_) {}
  }

  Future<void> disconnect() async {
    _pingTimer?.cancel();
    _pingTimer = null;
    await _sub?.cancel();
    _sub = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
    _connected = false;
  }

  /// Parses QR payload `ludo://ip:port?room=CODE&host=NAME`.
  static ({String ip, int port, String? roomCode})? parseQrPayload(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('ludo://')) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) return null;
    return (
      ip: uri.host,
      port: uri.hasPort ? uri.port : LanHostServer.defaultPort,
      roomCode: uri.queryParameters['room'],
    );
  }
}
