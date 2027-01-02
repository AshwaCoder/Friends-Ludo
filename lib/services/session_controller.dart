import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../audio/sound_service.dart';
import '../audio/voice_service.dart';
import '../game/ludo_ai.dart';
import '../game/ludo_engine.dart';
import '../models/chat_message.dart';
import '../models/coin_rules.dart';
import '../models/emoji_pop.dart';
import '../models/ludo_types.dart';
import '../models/net_messages.dart';
import '../models/player_stats.dart';
import 'lan_host_server.dart';
import 'multiplayer_client.dart';
import 'serverless_online_session.dart';
import 'storage_service.dart';

class SessionController extends ChangeNotifier {
  final StorageService storage = StorageService();
  final SoundService sound = SoundService();
  final VoiceService voice = VoiceService();

  late String localPeerId;
  String playerName = 'Player';
  String onlineServerUrl = StorageService.defaultRelayUrl;
  bool onlineUseCustomServer = false;
  TokenShape tokenShape = TokenShape.pawn;
  LudoColor preferredColor = LudoColor.blue;
  PlayerStats stats = const PlayerStats();
  LudoGameState? savedOfflineGame;

  // Ludo Coins (Online betting & Offline CPU rewards; NEVER used in P2P)
  int coins = CoinRules.startingCoins;
  String? lastPaidGameKey;
  int? lastCoinPayout;
  int? lastCoinDelta;

  /// Remembers an active online room left within the last 60s for 1-tap rejoin.
  String? lastOnlineRoomCode;
  int? lastOnlineRoomLeftAtMs;

  GameMode mode = GameMode.offline;
  bool isHost = true;
  LudoColor? myColor;

  LanHostServer? _lanHost;
  MultiplayerClient? _client;
  ServerlessOnlineSession? _onlineSession;

  LobbyState? lobby;
  LudoGameState? gameState;
  String? errorMessage;
  bool isConnecting = false;
  bool isConnected = false;

  // Animation state
  bool isRollingDice = false;
  int rollingDiceValue = 1;
  final Map<LudoColor, int> lastDiceByColor = {
    for (final c in LudoColor.values) c: 1,
  };
  bool isAnimatingMove = false;
  LudoColor? animatingColor;
  int? animatingTokenId;
  int? animatingStep;
  int? animatingFromStep;
  double animatingProgress = 0.0;
  bool gameWinHandled = false;

  // Floating emoji reaction bursts (excitement on 6, sad on capture)
  final List<EmojiPopEvent> emojiPops = [];
  final Map<String, Timer> _emojiTimers = {};

  // Chat & floating speech bubbles
  final List<ChatMessage> chatMessages = [];
  final Map<LudoColor, ChatMessage> activeBubbles = {};
  final Map<LudoColor, Timer> _bubbleTimers = {};
  int unreadChatCount = 0;
  bool chatOpen = false;

  Timer? _aiTimer;
  Timer? _diceAnimTimer;
  final Random _rng = Random();

  SessionController() {
    localPeerId =
        'p_${DateTime.now().microsecondsSinceEpoch}_${_rng.nextInt(9999)}';
    voice.onEncodedFrame = _handleOutgoingVoice;
  }

  bool get isNetworkGame => mode != GameMode.offline;

  /// Resolves the exact seat belonging to the local user across Offline, P2P, and Online.
  LudoColor? resolveLocalUserColor(LudoGameState? state) {
    if (myColor != null) {
      if (state == null || state.seatFor(myColor!).isActive) {
        return myColor;
      }
    }
    if (state != null) {
      // 1. Exact peerId match (reliable across Offline saves, P2P, and Online)
      for (final seat in state.activeSeats) {
        if (seat.peerId != null &&
            (seat.peerId == localPeerId || seat.peerId == _client?.peerId)) {
          return seat.color;
        }
      }
      // 2. Name match fallback (handles legacy saved offline games!)
      final targetName = playerName.trim().toLowerCase();
      if (targetName.isNotEmpty) {
        for (final seat in state.activeSeats) {
          if (seat.kind == PlayerKind.human &&
              seat.name.trim().toLowerCase() == targetName) {
            return seat.color;
          }
        }
      }
      // 3. First active human seat fallback
      for (final seat in state.activeSeats) {
        if (seat.kind == PlayerKind.human) return seat.color;
      }
      if (state.activeSeats.isNotEmpty) return state.activeSeats.first.color;
    }
    return null;
  }

  /// Color placed at the bottom-left corner of the board (always the local user).
  LudoColor get perspectiveColor {
    return resolveLocalUserColor(gameState) ?? preferredColor;
  }

  int diceValueFor(LudoColor color) {
    final s = gameState;
    if (s != null && s.currentTurn == color) {
      if (isRollingDice) return rollingDiceValue;
      if (s.lastDiceValue != null) return s.lastDiceValue!;
    }
    return lastDiceByColor[color] ?? 1;
  }

  String? get roomCode =>
      _onlineSession?.roomCode ??
      _lanHost?.roomCode ??
      lobby?.roomCode ??
      _client?.roomCode;
  String? get lanJoinIp => _lanHost?.hostAddress;
  int? get lanJoinPort => _lanHost?.port;
  String? get lanQrPayload => _lanHost?.qrPayload;

  int get lastOnlineRejoinSecondsLeft {
    final code = lastOnlineRoomCode;
    final leftAt = lastOnlineRoomLeftAtMs;
    if (code == null || leftAt == null) return 0;
    final elapsedMs = DateTime.now().millisecondsSinceEpoch - leftAt;
    final remainingMs = 60000 - elapsedMs;
    if (remainingMs <= 0) return 0;
    return (remainingMs / 1000).ceil();
  }

  bool get canRejoinLastOnlineRoom =>
      lastOnlineRoomCode != null && lastOnlineRejoinSecondsLeft > 0;

  bool get isMyTurn {
    final s = gameState;
    if (s == null || s.phase == TurnPhase.gameOver) return false;
    final seat = s.seatFor(s.currentTurn);
    if (seat.kind == PlayerKind.ai || seat.isForfeited) return false;
    if (!isNetworkGame) return true;
    return s.currentTurn == myColor || (isHost && seat.peerId == localPeerId);
  }

  bool get canRollDice {
    final s = gameState;
    if (s == null || isRollingDice || isAnimatingMove) return false;
    return s.phase == TurnPhase.waitingForRoll && isMyTurn;
  }

  List<int> get selectableTokenIds {
    final s = gameState;
    if (s == null || isRollingDice || isAnimatingMove) return const [];
    if (s.phase != TurnPhase.waitingForMove || s.lastDiceValue == null) {
      return const [];
    }
    if (!isMyTurn) return const [];
    return LudoEngine.legalTokenIds(s, s.currentTurn, s.lastDiceValue!);
  }

  Future<void> initialize() async {
    final savedPeer = await storage.loadLocalPeerId();
    if (savedPeer != null && savedPeer.isNotEmpty) {
      localPeerId = savedPeer;
    } else {
      await storage.saveLocalPeerId(localPeerId);
    }
    playerName = await storage.loadPlayerName();
    sound.enabled = await storage.loadSoundEnabled();
    onlineServerUrl = await storage.loadServerUrl();
    onlineUseCustomServer = await storage.loadUseCustomServer();
    tokenShape = await storage.loadTokenShape();
    preferredColor = await storage.loadPreferredColor();
    stats = await storage.loadStats();
    coins = await storage.loadCoins(defaultBalance: CoinRules.startingCoins);
    lastPaidGameKey = await storage.loadLastPaidGameKey();
    savedOfflineGame = await storage.loadSavedOfflineGame();
    await voice.init();
    notifyListeners();
  }

  Future<void> updatePlayerName(String name) async {
    playerName = name.trim().isEmpty ? 'Player' : name.trim();
    await storage.savePlayerName(playerName);
    notifyListeners();
  }

  Future<void> toggleSound() async {
    sound.enabled = !sound.enabled;
    await storage.saveSoundEnabled(sound.enabled);
    if (sound.enabled) unawaited(sound.play(GameSound.tap));
    notifyListeners();
  }

  Future<void> updateServerUrl(String url) async {
    onlineServerUrl = url.trim().isEmpty
        ? StorageService.defaultRelayUrl
        : url.trim();
    await storage.saveServerUrl(onlineServerUrl);
    notifyListeners();
  }

  Future<void> setOnlineUseCustomServer(bool useCustom) async {
    onlineUseCustomServer = useCustom;
    await storage.saveUseCustomServer(useCustom);
    notifyListeners();
  }

  Future<void> setTokenShape(TokenShape shape) async {
    tokenShape = shape;
    await storage.saveTokenShape(shape);
    if (sound.enabled) unawaited(sound.play(GameSound.tap));
    notifyListeners();
  }

  Future<void> setPreferredColor(LudoColor color) async {
    preferredColor = color;
    await storage.savePreferredColor(color);
    notifyListeners();
  }

  /// Wakes up the online connection immediately when returning from background (e.g. WhatsApp).
  void onAppResumed() {
    if (_onlineSession != null && !isConnected) {
      unawaited(_onlineSession!.ensureConnected());
    }
  }

  // ───────────────────────── OFFLINE MODE ─────────────────────────

  void _persistOfflineGame(LudoGameState? state) {
    if (state == null || state.phase == TurnPhase.gameOver) {
      savedOfflineGame = null;
      unawaited(storage.saveOfflineGame(null));
      return;
    }
    savedOfflineGame = state;
    unawaited(storage.saveOfflineGame(state));
  }

  void startOfflineGame({
    required List<PlayerSeat> seats,
    required LudoRules rules,
    LudoColor? userColor,
  }) {
    _resetSessionState();
    mode = GameMode.offline;
    isHost = true;

    // Explicitly bind the local user's seat with localPeerId so it ALWAYS maps
    // to the chosen color and stays fixed at the bottom-left corner.
    final resolvedUserColor = userColor ??
        seats
            .firstWhere(
              (s) =>
                  s.kind == PlayerKind.human &&
                  s.name.trim().toLowerCase() ==
                      playerName.trim().toLowerCase(),
              orElse: () => seats.firstWhere(
                (s) => s.kind == PlayerKind.human,
                orElse: () => seats.first,
              ),
            )
            .color;

    final boundSeats = seats.map((s) {
      if (s.color == resolvedUserColor && s.kind == PlayerKind.human) {
        return s.copyWith(peerId: localPeerId);
      }
      return s.peerId == localPeerId ? s.copyWith(clearPeerId: true) : s;
    }).toList();

    myColor = resolvedUserColor;
    preferredColor = resolvedUserColor;
    unawaited(storage.savePreferredColor(resolvedUserColor));

    gameState = LudoEngine.createNewGame(seats: boundSeats, rules: rules);
    _persistOfflineGame(gameState);
    unawaited(sound.play(GameSound.turnBell));
    notifyListeners();
    _scheduleAiIfNeeded();
  }

  Future<void> resumeOfflineGame() async {
    final target = savedOfflineGame ?? await storage.loadSavedOfflineGame();
    if (target == null || target.phase == TurnPhase.gameOver) return;
    _resetSessionState();
    mode = GameMode.offline;
    isHost = true;
    savedOfflineGame = target;
    gameState = target;
    myColor = resolveLocalUserColor(target);
    if (target.lastDiceValue != null) {
      rollingDiceValue = target.lastDiceValue!;
      lastDiceByColor[target.currentTurn] = target.lastDiceValue!;
    }
    notifyListeners();
    _scheduleAiIfNeeded();
  }

  // ───────────────────────── LAN / HOTSPOT P2P ─────────────────────────

  Future<bool> hostLanRoom() async {
    _resetSessionState();
    mode = GameMode.lanP2p;
    isHost = true;
    isConnecting = true;
    errorMessage = null;
    notifyListeners();

    try {
      final host = LanHostServer(hostId: localPeerId, hostName: playerName);
      host.onLobbyChanged = (l) {
        lobby = l;
        for (final seat in l.seats) {
          if (seat.peerId == localPeerId) myColor = seat.color;
        }
        notifyListeners();
      };
      host.onGameStateChanged = _applyRemoteGameState;
      host.onChatMessage = _receiveChat;
      host.onVoiceFrame = (peerId, data, level) {
        unawaited(voice.playRemoteFrame(
          peerId: peerId,
          base64Adpcm: data,
          level: level,
        ));
      };
      await host.start();
      _lanHost = host;
      if (preferredColor != LudoColor.red) {
        host.pickPeerColor(localPeerId, preferredColor);
      }
      myColor = preferredColor;
      isConnected = true;
      isConnecting = false;
      notifyListeners();
      return true;
    } catch (e) {
      errorMessage = 'Could not start P2P host: $e';
      isConnecting = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> joinLanRoom({
    required String ipOrUri,
    required int port,
    String? roomCode,
  }) async {
    _resetSessionState();
    mode = GameMode.lanP2p;
    isHost = false;
    isConnecting = true;
    errorMessage = null;
    notifyListeners();

    try {
      final client = _createBoundClient();
      await client.joinLan(
        hostIpOrUri: ipOrUri,
        port: port,
        playerName: playerName,
        roomCode: roomCode,
      );
      _client = client;
      isConnecting = false;
      notifyListeners();
      return true;
    } catch (e) {
      errorMessage = 'Could not connect to P2P room: $e';
      isConnecting = false;
      isConnected = false;
      notifyListeners();
      return false;
    }
  }

  // ───────────────────────── ONLINE MULTIPLAYER ─────────────────────────

  Future<bool> createOnlineRoom({String? customServerUrl}) async {
    _resetSessionState();
    mode = GameMode.online;
    isHost = true;
    isConnecting = true;
    errorMessage = null;
    notifyListeners();

    if (!onlineUseCustomServer) {
      try {
        final session = _createBoundOnlineSession();
        await session.createRoom();
        _onlineSession = session;
        if (preferredColor != LudoColor.red) {
          session.pickColor(preferredColor);
        }
        myColor = preferredColor;
        isConnecting = false;
        isConnected = true;
        notifyListeners();
        return true;
      } catch (e) {
        errorMessage =
            'Could not connect to Instant Online. Check your internet connection, or switch to P2P Nearby!';
        isConnecting = false;
        isConnected = false;
        notifyListeners();
        return false;
      }
    }

    final url = (customServerUrl ?? onlineServerUrl).trim();
    await updateServerUrl(url);
    try {
      final client = _createBoundClient();
      await client.createOnlineRoom(serverUrl: url, playerName: playerName);
      _client = client;
      if (preferredColor != LudoColor.red) {
        client.pickColor(preferredColor);
      }
      isConnecting = false;
      notifyListeners();
      return true;
    } catch (e) {
      errorMessage =
          'Could not reach custom relay server ($url). Switch to Instant Online in server settings, or check the URL.';
      isConnecting = false;
      isConnected = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> joinOnlineRoom({
    required String code,
    String? customServerUrl,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    _resetSessionState();
    mode = GameMode.online;
    isHost = false;
    isConnecting = true;
    errorMessage = null;
    notifyListeners();

    if (!onlineUseCustomServer) {
      try {
        final session = _createBoundOnlineSession();
        await session.joinRoom(cleanCode);
        _onlineSession = session;
        myColor = session.myColor;
        lastOnlineRoomCode = null;
        lastOnlineRoomLeftAtMs = null;
        isConnecting = false;
        isConnected = true;
        notifyListeners();
        return true;
      } catch (e) {
        final raw = e.toString().replaceFirst('Bad state: ', '');
        errorMessage = raw;
        isConnecting = false;
        isConnected = false;
        notifyListeners();
        return false;
      }
    }

    final url = (customServerUrl ?? onlineServerUrl).trim();
    await updateServerUrl(url);
    try {
      final client = _createBoundClient();
      await client.joinOnlineRoom(
        serverUrl: url,
        roomCode: cleanCode,
        playerName: playerName,
      );
      _client = client;
      isConnecting = false;
      notifyListeners();
      return true;
    } catch (e) {
      errorMessage =
          'Could not join room $cleanCode on custom relay. Switch to Instant Online in server settings, or verify the URL & room code.';
      isConnecting = false;
      isConnected = false;
      notifyListeners();
      return false;
    }
  }

  ServerlessOnlineSession _createBoundOnlineSession() {
    final session = ServerlessOnlineSession(
      peerId: localPeerId,
      playerName: playerName,
    );
    session.onConnectionChanged = (connected) {
      isConnected = connected;
      notifyListeners();
    };
    session.onError = (msg) {
      errorMessage = msg;
      notifyListeners();
    };
    session.onLobbyChanged = (l) {
      lobby = l;
      isHost = l.hostId == session.peerId;
      for (final seat in l.seats) {
        if (seat.peerId == session.peerId) myColor = seat.color;
      }
      notifyListeners();
    };
    session.onGameStateChanged = _applyRemoteGameState;
    session.onChatMessage = _receiveChat;
    session.onVoiceFrame = (peerId, data, level) {
      unawaited(voice.playRemoteFrame(
        peerId: peerId,
        base64Adpcm: data,
        level: level,
      ));
    };
    return session;
  }

  MultiplayerClient _createBoundClient() {
    final client = MultiplayerClient(peerId: localPeerId);
    client.onConnectionChanged = (connected) {
      isConnected = connected;
      notifyListeners();
    };
    client.onError = (msg) {
      errorMessage = msg;
      notifyListeners();
    };
    client.onLobbyChanged = (l) {
      lobby = l;
      isHost = l.hostId == client.peerId;
      for (final seat in l.seats) {
        if (seat.peerId == client.peerId) myColor = seat.color;
      }
      notifyListeners();
    };
    client.onGameStateChanged = _applyRemoteGameState;
    client.onChatMessage = _receiveChat;
    client.onVoiceFrame = (peerId, data, level) {
      unawaited(voice.playRemoteFrame(
        peerId: peerId,
        base64Adpcm: data,
        level: level,
      ));
    };
    return client;
  }

  // ───────────────────────── LOBBY ACTIONS ─────────────────────────

  void toggleBot(LudoColor color) {
    if (_onlineSession != null) {
      _onlineSession!.toggleBot(color);
    } else if (_lanHost != null) {
      _lanHost!.toggleBotAtSeat(color);
    } else if (_client != null && isHost) {
      _client!.toggleBot(color);
    }
  }

  void updateLobbyRules(LudoRules rules) {
    if (_onlineSession != null) {
      _onlineSession!.updateRules(rules);
    } else if (_lanHost != null) {
      _lanHost!.updateRules(rules);
    } else if (_client != null && isHost) {
      _client!.sendRules(rules);
    }
  }

  void updateLobbyEntryFee(int entryFee) {
    if (mode != GameMode.online) return; // Never use coins in P2P!
    if (_onlineSession != null) {
      _onlineSession!.updateEntryFee(entryFee);
    }
  }

  bool canAffordOnlineEntryFee(int entryFee) =>
      entryFee <= 0 || coins >= entryFee;

  void setMyReady(bool ready) {
    if (_onlineSession != null) {
      _onlineSession!.sendReady(ready);
    } else {
      _client?.sendReady(ready);
    }
  }

  void pickLobbyColor(LudoColor color) {
    PlayerSeat? target;
    final seats = lobby?.seats;
    if (seats != null) {
      for (final s in seats) {
        if (s.color == color) {
          target = s;
          break;
        }
      }
    }
    if (target != null &&
        target.kind == PlayerKind.human &&
        target.peerId != localPeerId &&
        target.peerId != _client?.peerId) {
      return;
    }
    preferredColor = color;
    unawaited(storage.savePreferredColor(color));
    if (_onlineSession != null) {
      _onlineSession!.pickColor(color);
    } else if (_lanHost != null && isHost) {
      _lanHost!.pickPeerColor(localPeerId, color);
    } else if (_client != null) {
      _client!.pickColor(color);
    }
    notifyListeners();
  }

  bool startNetworkGame() {
    if (_onlineSession != null) {
      return _onlineSession!.startGame();
    }
    if (_lanHost != null) {
      return _lanHost!.startGame();
    }
    if (_client != null && isHost) {
      _client!.requestStartGame();
      return true;
    }
    return false;
  }

  // ───────────────────────── GAMEPLAY ACTIONS ─────────────────────────

  Future<void> rollDice({int? forcedValue}) async {
    final s = gameState;
    if (s == null || isRollingDice || isAnimatingMove) return;
    if (s.phase != TurnPhase.waitingForRoll) return;
    if (!isMyTurn) return;

    await _playDiceTumbleAnimation();

    if (mode == GameMode.offline) {
      final (next, outcome) = LudoEngine.rollDice(s, forcedValue: forcedValue);
      gameState = next;
      rollingDiceValue = outcome.value;
      lastDiceByColor[outcome.color] = outcome.value;
      _persistOfflineGame(gameState);
      if (outcome.forfeitedByTripleSix) {
        _triggerEmojiPop(outcome.color, '😱', tag: 'TRIPLE 6!', isSad: true);
        unawaited(sound.play(GameSound.capture, volume: 0.55));
      } else if (outcome.value == 6) {
        _triggerSixEmoji(outcome.color);
      }
      if (outcome.autoSkipped && !outcome.forfeitedByTripleSix) {
        unawaited(sound.play(GameSound.turnBell, volume: 0.45));
      } else if (outcome.legalTokenIds.length == 1 &&
          s.seatFor(s.currentTurn).kind == PlayerKind.human) {
        // Convenient auto-move when only 1 legal move exists
        notifyListeners();
        await Future.delayed(const Duration(milliseconds: 280));
        await moveToken(outcome.legalTokenIds.first);
        return;
      }
      notifyListeners();
      _scheduleAiIfNeeded();
    } else if (_onlineSession != null) {
      _onlineSession!.requestRoll(forcedValue: forcedValue);
    } else if (_lanHost != null) {
      _lanHost!.hostRollDice(actorPeerId: localPeerId, forcedValue: forcedValue);
    } else if (_client != null) {
      _client!.requestRoll();
    }
  }

  Future<void> moveToken(int tokenId) async {
    final s = gameState;
    if (s == null || isRollingDice || isAnimatingMove) return;
    if (s.phase != TurnPhase.waitingForMove) return;
    if (!isMyTurn) return;

    if (mode == GameMode.offline) {
      final color = s.currentTurn;
      final token = s.tokens[color]!.firstWhere((t) => t.id == tokenId);
      final fromStep = token.step;
      final dice = s.lastDiceValue!;
      final toStep = token.isInYard ? 0 : fromStep + dice;

      final (next, outcome) = LudoEngine.moveToken(s, tokenId);
      await _animateMove(color, tokenId, fromStep, toStep);
      gameState = next;
      _playOutcomeSound(outcome);
      if (outcome.isCapture) {
        for (final cap in outcome.capturedTokens) {
          _triggerCaptureEmoji(cap.color);
        }
      }
      _persistOfflineGame(gameState);
      _maybeRecordGameStats(next);
      notifyListeners();
      _scheduleAiIfNeeded();
    } else if (_onlineSession != null) {
      _onlineSession!.requestMove(tokenId);
    } else if (_lanHost != null) {
      _lanHost!.hostMoveToken(tokenId, actorPeerId: localPeerId);
    } else if (_client != null) {
      _client!.requestMove(tokenId);
    }
  }

  Future<void> _applyRemoteGameState(LudoGameState incoming) async {
    final prev = gameState;
    if (incoming.lastDiceValue != null) {
      lastDiceByColor[incoming.currentTurn] = incoming.lastDiceValue!;
    }

    if (prev != null &&
        prev.lastDiceValue != incoming.lastDiceValue &&
        incoming.lastDiceValue != null &&
        incoming.phase == TurnPhase.waitingForMove) {
      unawaited(sound.play(GameSound.diceRoll));
      rollingDiceValue = incoming.lastDiceValue!;
      if (incoming.lastDiceValue == 6) {
        _triggerSixEmoji(incoming.currentTurn);
      }
    } else if (prev != null && prev.version != incoming.version) {
      // Detect which token moved and animate it cell-by-cell on the previous board!
      LudoColor? movedColor;
      int? movedTokenId;
      int? fromStep;
      int? toStep;
      final capturedColors = <LudoColor>{};

      for (final c in LudoColor.values) {
        final prevList = prev.tokens[c] ?? const <LudoToken>[];
        final newList = incoming.tokens[c] ?? const <LudoToken>[];
        for (var i = 0; i < min(prevList.length, newList.length); i++) {
          if (newList[i].step > prevList[i].step) {
            movedColor = c;
            movedTokenId = newList[i].id;
            fromStep = prevList[i].step;
            toStep = newList[i].step;
          } else if (newList[i].step == -1 && prevList[i].step >= 0) {
            capturedColors.add(c);
          }
        }
      }

      if (movedColor != null &&
          movedTokenId != null &&
          fromStep != null &&
          toStep != null) {
        await _animateMove(movedColor, movedTokenId, fromStep, toStep);
        for (final capColor in capturedColors) {
          _triggerCaptureEmoji(capColor);
        }
        if (incoming.phase == TurnPhase.gameOver &&
            prev.phase != TurnPhase.gameOver) {
          unawaited(sound.play(GameSound.victory));
        } else if (toStep == 56) {
          unawaited(sound.play(GameSound.tokenHome));
        } else if (capturedColors.isNotEmpty) {
          unawaited(sound.play(GameSound.capture));
        }
      } else if (incoming.phase == TurnPhase.gameOver &&
          prev.phase != TurnPhase.gameOver) {
        unawaited(sound.play(GameSound.victory));
      } else if (incoming.lastDiceValue == 6 &&
          prev.turnNumber != incoming.turnNumber &&
          prev.consecutiveSixes >= 2) {
        // Triple-6 forfeit detected remotely
        _triggerEmojiPop(prev.currentTurn, '😱', tag: 'TRIPLE 6!', isSad: true);
      }
    }

    gameState = incoming;
    for (final seat in incoming.activeSeats) {
      if (seat.peerId != null &&
          (seat.peerId == localPeerId || seat.peerId == _client?.peerId)) {
        myColor = seat.color;
        break;
      }
    }
    if (incoming.lastDiceValue != null) {
      rollingDiceValue = incoming.lastDiceValue!;
    }
    _maybeChargeOnlineEntryFee(incoming);
    _maybeRecordGameStats(incoming);
    notifyListeners();
    _scheduleAiIfNeeded();
  }

  Future<void> _playDiceTumbleAnimation() async {
    isRollingDice = true;
    unawaited(sound.play(GameSound.diceRoll));
    notifyListeners();

    final completer = Completer<void>();
    var ticks = 0;
    _diceAnimTimer?.cancel();
    _diceAnimTimer = Timer.periodic(const Duration(milliseconds: 58), (t) {
      ticks++;
      rollingDiceValue = _rng.nextInt(6) + 1;
      notifyListeners();
      if (ticks >= 7) {
        t.cancel();
        isRollingDice = false;
        if (!completer.isCompleted) completer.complete();
      }
    });
    await completer.future;
  }

  /// Hops a token ONE cell at a time with a smooth arc glide, landing beat, and wooden step sound.
  Future<void> _animateMove(
    LudoColor color,
    int tokenId,
    int fromStep,
    int toStep,
  ) async {
    isAnimatingMove = true;
    animatingColor = color;
    animatingTokenId = tokenId;

    if (fromStep == -1) {
      // Single arc hop out of the yard onto the start square
      await _animateSingleHop(-1, 0, durationMs: 260);
      unawaited(sound.play(GameSound.tokenOut));
      await Future.delayed(const Duration(milliseconds: 70));
    } else {
      for (var step = fromStep + 1; step <= toStep; step++) {
        await _animateSingleHop(step - 1, step, durationMs: 185);
        unawaited(sound.play(GameSound.tokenStep, volume: 0.72));
        // Brief readable beat inside each square so player clearly sees every cell!
        await Future.delayed(const Duration(milliseconds: 45));
      }
    }

    isAnimatingMove = false;
    animatingColor = null;
    animatingTokenId = null;
    animatingStep = null;
    animatingFromStep = null;
    animatingProgress = 0.0;
  }

  Future<void> _animateSingleHop(
    int fromStep,
    int toStep, {
    required int durationMs,
  }) async {
    animatingFromStep = fromStep;
    animatingStep = toStep;
    const frames = 8;
    final frameMs = max(16, durationMs ~/ frames);
    for (var i = 1; i <= frames; i++) {
      animatingProgress = i / frames;
      notifyListeners();
      await Future.delayed(Duration(milliseconds: frameMs));
    }
    animatingProgress = 1.0;
    notifyListeners();
  }

  void _playOutcomeSound(MoveOutcome outcome) {
    if (gameState?.phase == TurnPhase.gameOver) {
      unawaited(sound.play(GameSound.victory));
    } else if (outcome.reachedHome) {
      unawaited(sound.play(GameSound.tokenHome));
    } else if (outcome.isCapture) {
      unawaited(sound.play(GameSound.capture));
    } else if (outcome.landedOnSafe && !outcome.exitedYard) {
      unawaited(sound.play(GameSound.safeStar));
    }
  }

  void _scheduleAiIfNeeded() {
    _aiTimer?.cancel();
    final s = gameState;
    if (s == null || s.phase == TurnPhase.gameOver) return;
    if (isNetworkGame && !isHost) return;
    final seat = s.seatFor(s.currentTurn);
    if (seat.kind != PlayerKind.ai) return;

    _aiTimer = Timer(const Duration(milliseconds: 620), () async {
      final current = gameState;
      if (current == null || current.phase == TurnPhase.gameOver) return;
      final activeSeat = current.seatFor(current.currentTurn);
      if (activeSeat.kind != PlayerKind.ai) return;

      if (current.phase == TurnPhase.waitingForRoll) {
        if (mode == GameMode.offline) {
          await _playDiceTumbleAnimation();
          final (next, outcome) = LudoEngine.rollDice(current);
          gameState = next;
          rollingDiceValue = outcome.value;
          lastDiceByColor[outcome.color] = outcome.value;
          _persistOfflineGame(gameState);
          if (outcome.forfeitedByTripleSix) {
            _triggerEmojiPop(outcome.color, '😱', tag: 'TRIPLE 6!', isSad: true);
          } else if (outcome.value == 6) {
            _triggerSixEmoji(outcome.color);
          }
          notifyListeners();
          _scheduleAiIfNeeded();
        } else if (_onlineSession != null && isHost) {
          _onlineSession!.hostRollDice();
        } else if (_lanHost != null) {
          _lanHost!.hostRollDice();
        } else if (_client != null && isHost) {
          _client!.requestRoll();
        }
      } else if (current.phase == TurnPhase.waitingForMove &&
          current.lastDiceValue != null) {
        final chosenId = LudoAi.chooseToken(
          current,
          current.currentTurn,
          current.lastDiceValue!,
          activeSeat.aiDifficulty,
        );
        if (mode == GameMode.offline) {
          final token =
              current.tokens[current.currentTurn]!.firstWhere((t) => t.id == chosenId);
          final toStep = token.isInYard ? 0 : token.step + current.lastDiceValue!;
          final (next, outcome) = LudoEngine.moveToken(current, chosenId);
          await _animateMove(current.currentTurn, chosenId, token.step, toStep);
          gameState = next;
          _playOutcomeSound(outcome);
          if (outcome.isCapture) {
            for (final cap in outcome.capturedTokens) {
              _triggerCaptureEmoji(cap.color);
            }
          }
          _persistOfflineGame(gameState);
          _maybeRecordGameStats(next);
          notifyListeners();
          _scheduleAiIfNeeded();
        } else if (_onlineSession != null && isHost) {
          _onlineSession!.hostMoveToken(chosenId);
        } else if (_lanHost != null) {
          _lanHost!.hostMoveToken(chosenId);
        } else if (_client != null && isHost) {
          _client!.requestMove(chosenId);
        }
      }
    });
  }

  void _triggerSixEmoji(LudoColor color) {
    _triggerEmojiPop(
      color,
      EmojiPopEvent.randomSixEmoji(_rng),
      tag: 'SIX!',
      isSad: false,
    );
  }

  void _triggerCaptureEmoji(LudoColor victimColor) {
    _triggerEmojiPop(
      victimColor,
      EmojiPopEvent.randomSadEmoji(_rng),
      tag: 'CAPTURED!',
      isSad: true,
    );
  }

  void _triggerEmojiPop(
    LudoColor color,
    String emoji, {
    String? tag,
    required bool isSad,
  }) {
    final id = 'ep_${color.name}_${DateTime.now().microsecondsSinceEpoch}';
    final pop = EmojiPopEvent(
      id: id,
      color: color,
      emoji: emoji,
      tag: tag,
      isSad: isSad,
      createdAt: DateTime.now(),
    );
    // Replace any existing pop on the same corner so emojis stay crisp & readable
    final staleIds = emojiPops
        .where((e) => e.color == color)
        .map((e) => e.id)
        .toList();
    for (final sid in staleIds) {
      _emojiTimers.remove(sid)?.cancel();
      emojiPops.removeWhere((e) => e.id == sid);
    }
    emojiPops.add(pop);
    _emojiTimers[id] = Timer(const Duration(milliseconds: 1700), () {
      emojiPops.removeWhere((e) => e.id == id);
      _emojiTimers.remove(id);
      notifyListeners();
    });
    notifyListeners();
  }

  int get activeOfflineCpuReward {
    if (mode != GameMode.offline || gameState == null) return 0;
    return CoinRules.offlineRewardForSeats(gameState!.seats);
  }

  void _maybeChargeOnlineEntryFee(LudoGameState state) {
    if (mode != GameMode.online || state.entryFee <= 0) return;
    if (state.phase == TurnPhase.gameOver) return;
    final code = roomCode ?? '';
    if (code.isEmpty) return;
    final key = '${code}_${state.entryFee}';
    if (lastPaidGameKey == key) return;
    coins = (coins - state.entryFee).clamp(0, 1 << 30);
    lastPaidGameKey = key;
    unawaited(storage.saveCoins(coins));
    unawaited(storage.saveLastPaidGameKey(key));
  }

  void _maybeRecordGameStats(LudoGameState state) {
    if (gameWinHandled || state.phase != TurnPhase.gameOver) return;
    gameWinHandled = true;
    final winner = state.winner;
    final trackedColor = perspectiveColor;
    final won = winner == trackedColor && !state.seatFor(trackedColor).isForfeited;
    stats = stats.recordGame(
      won: won,
      captures: state.capturesFor(trackedColor),
      sixes: state.sixesFor(trackedColor),
    );
    unawaited(storage.saveStats(stats));

    if (mode == GameMode.lanP2p) {
      // P2P games NEVER involve coins.
      lastCoinPayout = null;
      lastCoinDelta = null;
    } else if (mode == GameMode.offline) {
      final cpuReward = CoinRules.offlineRewardForSeats(state.seats);
      if (cpuReward > 0 && won) {
        coins += cpuReward;
        lastCoinPayout = cpuReward;
        lastCoinDelta = cpuReward;
        unawaited(storage.saveCoins(coins));
      } else {
        lastCoinPayout = 0;
        lastCoinDelta = 0;
      }
      savedOfflineGame = null;
      unawaited(storage.saveOfflineGame(null));
    } else if (mode == GameMode.online) {
      if (state.entryFee > 0 && state.prizePot > 0) {
        if (won) {
          coins += state.prizePot;
          lastCoinPayout = state.prizePot;
          lastCoinDelta = state.prizePot - state.entryFee;
          unawaited(storage.saveCoins(coins));
        } else {
          lastCoinPayout = 0;
          lastCoinDelta = -state.entryFee;
        }
        lastPaidGameKey = null;
        unawaited(storage.saveLastPaidGameKey(null));
      } else {
        lastCoinPayout = null;
        lastCoinDelta = null;
      }
    }
  }

  // ───────────────────────── CHAT & VOICE ─────────────────────────

  void setChatOpen(bool open) {
    chatOpen = open;
    if (open) unreadChatCount = 0;
    notifyListeners();
  }

  void sendChatMessage(String text, {bool isEmote = false}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final senderColor = myColor ??
        (gameState?.currentTurn ?? LudoColor.red);
    final senderName = mode == GameMode.offline
        ? (gameState?.seatFor(senderColor).name ?? playerName)
        : playerName;

    final msg = ChatMessage(
      id: 'm_${DateTime.now().microsecondsSinceEpoch}',
      senderId: localPeerId,
      senderName: senderName,
      senderColor: senderColor,
      text: trimmed,
      isEmote: isEmote,
      timestamp: DateTime.now(),
    );

    if (_onlineSession != null) {
      _onlineSession!.sendChat(msg);
    } else if (_lanHost != null) {
      _lanHost!.sendHostChat(msg);
    } else if (_client != null) {
      _client!.sendChat(msg);
    } else {
      _receiveChat(msg);
    }
  }

  void _receiveChat(ChatMessage msg) {
    chatMessages.add(msg);
    if (chatMessages.length > 100) {
      chatMessages.removeAt(0);
    }
    if (!chatOpen && !msg.isSystem) {
      unreadChatCount++;
    }
    if (!msg.isSystem) {
      unawaited(sound.play(GameSound.chatPop, volume: 0.5));
    }
    if (msg.senderColor != null && !msg.isSystem) {
      final c = msg.senderColor!;
      activeBubbles[c] = msg;
      _bubbleTimers[c]?.cancel();
      _bubbleTimers[c] = Timer(const Duration(milliseconds: 3600), () {
        if (activeBubbles[c]?.id == msg.id) {
          activeBubbles.remove(c);
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  void _handleOutgoingVoice(String base64Adpcm, double level) {
    if (_onlineSession != null) {
      _onlineSession!.sendVoice(base64Adpcm, level);
    } else if (_lanHost != null) {
      _lanHost!.relayHostVoice(base64Adpcm, level);
    } else if (_client != null) {
      _client!.sendVoice(base64Adpcm, level);
    }
  }

  bool isColorSpeaking(LudoColor color) {
    final s = gameState;
    if (s == null) return false;
    final seat = s.seatFor(color);
    if (seat.peerId == null) return false;
    if (seat.peerId == localPeerId || seat.peerId == _client?.peerId) {
      return voice.isTransmitting;
    }
    return voice.isPeerSpeaking(seat.peerId!);
  }

  Future<void> leaveSession() async {
    _aiTimer?.cancel();
    _diceAnimTimer?.cancel();
    if (mode == GameMode.offline && gameState != null) {
      if (gameState!.phase == TurnPhase.gameOver) {
        savedOfflineGame = null;
        await storage.saveOfflineGame(null);
      } else {
        savedOfflineGame = gameState;
        await storage.saveOfflineGame(gameState);
      }
    } else if (mode == GameMode.online &&
        gameState != null &&
        gameState!.phase != TurnPhase.gameOver &&
        roomCode != null) {
      lastOnlineRoomCode = roomCode;
      lastOnlineRoomLeftAtMs = DateTime.now().millisecondsSinceEpoch;
    } else if (gameState?.phase == TurnPhase.gameOver) {
      lastOnlineRoomCode = null;
      lastOnlineRoomLeftAtMs = null;
    }
    await voice.stopSession();
    await _onlineSession?.dispose();
    _onlineSession = null;
    await _lanHost?.stop();
    _lanHost = null;
    await _client?.disconnect();
    _client = null;
    _resetSessionState();
    notifyListeners();
  }

  void _resetSessionState() {
    _aiTimer?.cancel();
    _diceAnimTimer?.cancel();
    for (final t in _bubbleTimers.values) {
      t.cancel();
    }
    _bubbleTimers.clear();
    activeBubbles.clear();
    for (final t in _emojiTimers.values) {
      t.cancel();
    }
    _emojiTimers.clear();
    emojiPops.clear();
    chatMessages.clear();
    unreadChatCount = 0;
    lobby = null;
    gameState = null;
    myColor = null;
    lastCoinPayout = null;
    lastCoinDelta = null;
    errorMessage = null;
    isRollingDice = false;
    rollingDiceValue = 1;
    for (final c in LudoColor.values) {
      lastDiceByColor[c] = 1;
    }
    isAnimatingMove = false;
    animatingColor = null;
    animatingTokenId = null;
    animatingStep = null;
    animatingFromStep = null;
    animatingProgress = 0.0;
    gameWinHandled = false;
    isConnected = false;
    isConnecting = false;
  }

  @override
  void dispose() {
    _aiTimer?.cancel();
    _diceAnimTimer?.cancel();
    for (final t in _bubbleTimers.values) {
      t.cancel();
    }
    for (final t in _emojiTimers.values) {
      t.cancel();
    }
    voice.dispose();
    sound.dispose();
    _onlineSession?.dispose();
    _lanHost?.stop();
    _client?.disconnect();
    super.dispose();
  }
}
