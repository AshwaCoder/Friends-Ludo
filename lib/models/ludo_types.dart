import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Clockwise turn order matching classic 15x15 Ludo board.
enum LudoColor {
  red,
  green,
  yellow,
  blue;

  String get label {
    switch (this) {
      case LudoColor.red:
        return 'Red';
      case LudoColor.green:
        return 'Green';
      case LudoColor.yellow:
        return 'Yellow';
      case LudoColor.blue:
        return 'Blue';
    }
  }

  Color get primary {
    switch (this) {
      case LudoColor.red:
        return AppTheme.redPrimary;
      case LudoColor.green:
        return AppTheme.greenPrimary;
      case LudoColor.yellow:
        return AppTheme.yellowPrimary;
      case LudoColor.blue:
        return AppTheme.bluePrimary;
    }
  }

  Color get light {
    switch (this) {
      case LudoColor.red:
        return AppTheme.redLight;
      case LudoColor.green:
        return AppTheme.greenLight;
      case LudoColor.yellow:
        return AppTheme.yellowLight;
      case LudoColor.blue:
        return AppTheme.blueLight;
    }
  }

  Color get deep {
    switch (this) {
      case LudoColor.red:
        return AppTheme.redDeep;
      case LudoColor.green:
        return AppTheme.greenDeep;
      case LudoColor.yellow:
        return AppTheme.yellowDeep;
      case LudoColor.blue:
        return AppTheme.blueDeep;
    }
  }

  /// Distinct high-contrast token shade separated from the board square color.
  Color get tokenColor {
    switch (this) {
      case LudoColor.red:
        return AppTheme.redToken;
      case LudoColor.green:
        return AppTheme.greenToken;
      case LudoColor.yellow:
        return AppTheme.yellowToken;
      case LudoColor.blue:
        return AppTheme.blueToken;
    }
  }

  Color get tokenLight {
    switch (this) {
      case LudoColor.red:
        return AppTheme.redTokenLight;
      case LudoColor.green:
        return AppTheme.greenTokenLight;
      case LudoColor.yellow:
        return AppTheme.yellowTokenLight;
      case LudoColor.blue:
        return AppTheme.blueTokenLight;
    }
  }

  Color get tokenDeep {
    switch (this) {
      case LudoColor.red:
        return AppTheme.redTokenDeep;
      case LudoColor.green:
        return AppTheme.greenTokenDeep;
      case LudoColor.yellow:
        return AppTheme.yellowTokenDeep;
      case LudoColor.blue:
        return AppTheme.blueTokenDeep;
    }
  }

  int get startTrackIndex {
    switch (this) {
      case LudoColor.red:
        return 0;
      case LudoColor.green:
        return 13;
      case LudoColor.yellow:
        return 26;
      case LudoColor.blue:
        return 39;
    }
  }

  static LudoColor fromName(String name) {
    return LudoColor.values.firstWhere(
      (c) => c.name == name,
      orElse: () => LudoColor.red,
    );
  }
}

/// Selectable silhouette shapes so tokens stand out clearly on the flat board.
enum TokenShape {
  pawn,
  diamond,
  shield,
  star,
  hexagon,
  crown;

  String get label {
    switch (this) {
      case TokenShape.pawn:
        return 'Pawn';
      case TokenShape.diamond:
        return 'Diamond';
      case TokenShape.shield:
        return 'Shield';
      case TokenShape.star:
        return 'Star';
      case TokenShape.hexagon:
        return 'Hexagon';
      case TokenShape.crown:
        return 'Crown';
    }
  }

  static TokenShape fromName(String name) {
    return TokenShape.values.firstWhere(
      (s) => s.name == name,
      orElse: () => TokenShape.pawn,
    );
  }
}

enum PlayerKind {
  human,
  ai,
  empty;

  static PlayerKind fromName(String name) {
    return PlayerKind.values.firstWhere(
      (k) => k.name == name,
      orElse: () => PlayerKind.empty,
    );
  }
}

enum AiDifficulty {
  easy,
  medium,
  hard;

  String get label {
    switch (this) {
      case AiDifficulty.easy:
        return 'Easy';
      case AiDifficulty.medium:
        return 'Smart';
      case AiDifficulty.hard:
        return 'Master';
    }
  }

  static AiDifficulty fromName(String name) {
    return AiDifficulty.values.firstWhere(
      (d) => d.name == name,
      orElse: () => AiDifficulty.medium,
    );
  }
}

enum GameMode {
  offline,
  lanP2p,
  online;

  String get label {
    switch (this) {
      case GameMode.offline:
        return 'Offline';
      case GameMode.lanP2p:
        return 'P2P Nearby';
      case GameMode.online:
        return 'Online';
    }
  }
}

enum TurnPhase {
  waitingForRoll,
  waitingForMove,
  gameOver;

  static TurnPhase fromName(String name) {
    return TurnPhase.values.firstWhere(
      (p) => p.name == name,
      orElse: () => TurnPhase.waitingForRoll,
    );
  }
}

class LudoRules {
  final bool safeStarsEnabled;
  final bool tripleSixForfeit;
  final bool captureBonusRoll;
  final bool finishBonusRoll;
  final bool blockadesEnabled;
  final bool quickStart;

  const LudoRules({
    this.safeStarsEnabled = true,
    this.tripleSixForfeit = true,
    this.captureBonusRoll = true,
    this.finishBonusRoll = true,
    this.blockadesEnabled = false,
    this.quickStart = false,
  });

  LudoRules copyWith({
    bool? safeStarsEnabled,
    bool? tripleSixForfeit,
    bool? captureBonusRoll,
    bool? finishBonusRoll,
    bool? blockadesEnabled,
    bool? quickStart,
  }) {
    return LudoRules(
      safeStarsEnabled: safeStarsEnabled ?? this.safeStarsEnabled,
      tripleSixForfeit: tripleSixForfeit ?? this.tripleSixForfeit,
      captureBonusRoll: captureBonusRoll ?? this.captureBonusRoll,
      finishBonusRoll: finishBonusRoll ?? this.finishBonusRoll,
      blockadesEnabled: blockadesEnabled ?? this.blockadesEnabled,
      quickStart: quickStart ?? this.quickStart,
    );
  }

  Map<String, dynamic> toJson() => {
        'safeStarsEnabled': safeStarsEnabled,
        'tripleSixForfeit': tripleSixForfeit,
        'captureBonusRoll': captureBonusRoll,
        'finishBonusRoll': finishBonusRoll,
        'blockadesEnabled': blockadesEnabled,
        'quickStart': quickStart,
      };

  factory LudoRules.fromJson(Map<String, dynamic> json) => LudoRules(
        safeStarsEnabled: json['safeStarsEnabled'] as bool? ?? true,
        tripleSixForfeit: json['tripleSixForfeit'] as bool? ?? true,
        captureBonusRoll: json['captureBonusRoll'] as bool? ?? true,
        finishBonusRoll: json['finishBonusRoll'] as bool? ?? true,
        blockadesEnabled: json['blockadesEnabled'] as bool? ?? false,
        quickStart: json['quickStart'] as bool? ?? false,
      );
}

class PlayerSeat {
  final LudoColor color;
  final String name;
  final PlayerKind kind;
  final AiDifficulty aiDifficulty;
  final String? peerId;
  final bool isReady;
  final bool isConnected;
  final bool isForfeited;
  /// UTC epoch milliseconds when a dropped player's 1-minute rejoin window expires.
  final int? disconnectDeadlineMs;

  const PlayerSeat({
    required this.color,
    required this.name,
    required this.kind,
    this.aiDifficulty = AiDifficulty.medium,
    this.peerId,
    this.isReady = false,
    this.isConnected = true,
    this.isForfeited = false,
    this.disconnectDeadlineMs,
  });

  bool get isActive => kind != PlayerKind.empty;
  bool get isPlaying => isActive && !isForfeited;

  int? remainingRejoinSeconds([int? nowMs]) {
    final deadline = disconnectDeadlineMs;
    if (isConnected || isForfeited || deadline == null) return null;
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final diffMs = deadline - now;
    if (diffMs <= 0) return 0;
    return (diffMs / 1000).ceil();
  }

  PlayerSeat copyWith({
    LudoColor? color,
    String? name,
    PlayerKind? kind,
    AiDifficulty? aiDifficulty,
    String? peerId,
    bool clearPeerId = false,
    bool? isReady,
    bool? isConnected,
    bool? isForfeited,
    int? disconnectDeadlineMs,
    bool clearDisconnectDeadline = false,
  }) {
    return PlayerSeat(
      color: color ?? this.color,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      aiDifficulty: aiDifficulty ?? this.aiDifficulty,
      peerId: clearPeerId ? null : (peerId ?? this.peerId),
      isReady: isReady ?? this.isReady,
      isConnected: isConnected ?? this.isConnected,
      isForfeited: isForfeited ?? this.isForfeited,
      disconnectDeadlineMs: clearDisconnectDeadline
          ? null
          : (disconnectDeadlineMs ?? this.disconnectDeadlineMs),
    );
  }

  Map<String, dynamic> toJson() => {
        'color': color.name,
        'name': name,
        'kind': kind.name,
        'aiDifficulty': aiDifficulty.name,
        'peerId': peerId,
        'isReady': isReady,
        'isConnected': isConnected,
        'isForfeited': isForfeited,
        'disconnectDeadlineMs': disconnectDeadlineMs,
      };

  factory PlayerSeat.fromJson(Map<String, dynamic> json) => PlayerSeat(
        color: LudoColor.fromName(json['color'] as String? ?? 'red'),
        name: json['name'] as String? ?? 'Player',
        kind: PlayerKind.fromName(json['kind'] as String? ?? 'empty'),
        aiDifficulty:
            AiDifficulty.fromName(json['aiDifficulty'] as String? ?? 'medium'),
        peerId: json['peerId'] as String?,
        isReady: json['isReady'] as bool? ?? false,
        isConnected: json['isConnected'] as bool? ?? true,
        isForfeited: json['isForfeited'] as bool? ?? false,
        disconnectDeadlineMs: (json['disconnectDeadlineMs'] as num?)?.toInt(),
      );
}

class LudoToken {
  final LudoColor color;
  final int id; // 0..3
  /// -1 = in yard, 0..50 = outer track progress, 51..55 = home stretch, 56 = finished home.
  final int step;

  const LudoToken({
    required this.color,
    required this.id,
    this.step = -1,
  });

  bool get isInYard => step == -1;
  bool get isOnOuterTrack => step >= 0 && step <= 50;
  bool get isInHomeStretch => step >= 51 && step <= 55;
  bool get isFinished => step == 56;

  /// Outer track square index (0..51) if on the shared track, else null.
  int? get trackIndex =>
      isOnOuterTrack ? (color.startTrackIndex + step) % 52 : null;

  LudoToken copyWith({int? step}) => LudoToken(
        color: color,
        id: id,
        step: step ?? this.step,
      );

  Map<String, dynamic> toJson() => {
        'color': color.name,
        'id': id,
        'step': step,
      };

  factory LudoToken.fromJson(Map<String, dynamic> json) => LudoToken(
        color: LudoColor.fromName(json['color'] as String? ?? 'red'),
        id: json['id'] as int? ?? 0,
        step: json['step'] as int? ?? -1,
      );
}

class MoveOutcome {
  final LudoColor color;
  final int tokenId;
  final int fromStep;
  final int toStep;
  final int diceValue;
  final bool exitedYard;
  final bool landedOnSafe;
  final bool reachedHome;
  final List<LudoToken> capturedTokens;
  final bool grantsBonusRoll;
  final LudoColor? finishedRankColor;

  const MoveOutcome({
    required this.color,
    required this.tokenId,
    required this.fromStep,
    required this.toStep,
    required this.diceValue,
    required this.exitedYard,
    required this.landedOnSafe,
    required this.reachedHome,
    required this.capturedTokens,
    required this.grantsBonusRoll,
    this.finishedRankColor,
  });

  bool get isCapture => capturedTokens.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'color': color.name,
        'tokenId': tokenId,
        'fromStep': fromStep,
        'toStep': toStep,
        'diceValue': diceValue,
        'exitedYard': exitedYard,
        'landedOnSafe': landedOnSafe,
        'reachedHome': reachedHome,
        'capturedTokens': capturedTokens.map((t) => t.toJson()).toList(),
        'grantsBonusRoll': grantsBonusRoll,
        'finishedRankColor': finishedRankColor?.name,
      };
}

class RollOutcome {
  final LudoColor color;
  final int value;
  final int consecutiveSixes;
  final bool forfeitedByTripleSix;
  final List<int> legalTokenIds;
  final bool autoSkipped;

  const RollOutcome({
    required this.color,
    required this.value,
    required this.consecutiveSixes,
    required this.forfeitedByTripleSix,
    required this.legalTokenIds,
    required this.autoSkipped,
  });
}

class LudoGameState {
  final List<PlayerSeat> seats;
  final Map<LudoColor, List<LudoToken>> tokens;
  final LudoColor currentTurn;
  final TurnPhase phase;
  final int? lastDiceValue;
  final int consecutiveSixes;
  final List<LudoColor> rankings;
  final LudoRules rules;
  final int turnNumber;
  final int capturesByRed;
  final int capturesByGreen;
  final int capturesByYellow;
  final int capturesByBlue;
  final Map<LudoColor, int> sixesRolled;
  final String? lastEventMessage;
  final int version;
  final int entryFee;
  final int prizePot;

  const LudoGameState({
    required this.seats,
    required this.tokens,
    required this.currentTurn,
    required this.phase,
    required this.lastDiceValue,
    required this.consecutiveSixes,
    required this.rankings,
    required this.rules,
    this.turnNumber = 1,
    this.capturesByRed = 0,
    this.capturesByGreen = 0,
    this.capturesByYellow = 0,
    this.capturesByBlue = 0,
    this.sixesRolled = const {},
    this.lastEventMessage,
    this.version = 0,
    this.entryFee = 0,
    this.prizePot = 0,
  });

  List<PlayerSeat> get activeSeats => seats.where((s) => s.isActive).toList();

  PlayerSeat seatFor(LudoColor color) =>
      seats.firstWhere((s) => s.color == color, orElse: () => seats.first);

  int capturesFor(LudoColor color) {
    switch (color) {
      case LudoColor.red:
        return capturesByRed;
      case LudoColor.green:
        return capturesByGreen;
      case LudoColor.yellow:
        return capturesByYellow;
      case LudoColor.blue:
        return capturesByBlue;
    }
  }

  int finishedCount(LudoColor color) =>
      (tokens[color] ?? const []).where((t) => t.isFinished).length;

  int sixesFor(LudoColor color) => sixesRolled[color] ?? 0;

  bool isPlayerFinished(LudoColor color) => finishedCount(color) == 4;

  LudoColor? get winner => rankings.isNotEmpty ? rankings.first : null;

  LudoGameState copyWith({
    List<PlayerSeat>? seats,
    Map<LudoColor, List<LudoToken>>? tokens,
    LudoColor? currentTurn,
    TurnPhase? phase,
    int? lastDiceValue,
    bool clearDice = false,
    int? consecutiveSixes,
    List<LudoColor>? rankings,
    LudoRules? rules,
    int? turnNumber,
    int? capturesByRed,
    int? capturesByGreen,
    int? capturesByYellow,
    int? capturesByBlue,
    Map<LudoColor, int>? sixesRolled,
    String? lastEventMessage,
    bool clearEvent = false,
    int? version,
    int? entryFee,
    int? prizePot,
  }) {
    return LudoGameState(
      seats: seats ?? this.seats,
      tokens: tokens ?? this.tokens,
      currentTurn: currentTurn ?? this.currentTurn,
      phase: phase ?? this.phase,
      lastDiceValue: clearDice ? null : (lastDiceValue ?? this.lastDiceValue),
      consecutiveSixes: consecutiveSixes ?? this.consecutiveSixes,
      rankings: rankings ?? this.rankings,
      rules: rules ?? this.rules,
      turnNumber: turnNumber ?? this.turnNumber,
      capturesByRed: capturesByRed ?? this.capturesByRed,
      capturesByGreen: capturesByGreen ?? this.capturesByGreen,
      capturesByYellow: capturesByYellow ?? this.capturesByYellow,
      capturesByBlue: capturesByBlue ?? this.capturesByBlue,
      sixesRolled: sixesRolled ?? this.sixesRolled,
      lastEventMessage:
          clearEvent ? null : (lastEventMessage ?? this.lastEventMessage),
      version: version ?? (this.version + 1),
      entryFee: entryFee ?? this.entryFee,
      prizePot: prizePot ?? this.prizePot,
    );
  }

  Map<String, dynamic> toJson() => {
        'seats': seats.map((s) => s.toJson()).toList(),
        'tokens': {
          for (final entry in tokens.entries)
            entry.key.name: entry.value.map((t) => t.toJson()).toList(),
        },
        'currentTurn': currentTurn.name,
        'phase': phase.name,
        'lastDiceValue': lastDiceValue,
        'consecutiveSixes': consecutiveSixes,
        'rankings': rankings.map((c) => c.name).toList(),
        'rules': rules.toJson(),
        'turnNumber': turnNumber,
        'capturesByRed': capturesByRed,
        'capturesByGreen': capturesByGreen,
        'capturesByYellow': capturesByYellow,
        'capturesByBlue': capturesByBlue,
        'sixesRolled': {
          for (final entry in sixesRolled.entries) entry.key.name: entry.value,
        },
        'lastEventMessage': lastEventMessage,
        'version': version,
        'entryFee': entryFee,
        'prizePot': prizePot,
      };

  factory LudoGameState.fromJson(Map<String, dynamic> json) {
    final seatsRaw = (json['seats'] as List<dynamic>? ?? [])
        .map((e) => PlayerSeat.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final tokensMap = <LudoColor, List<LudoToken>>{};
    final tokensRaw = json['tokens'] as Map<String, dynamic>? ?? {};
    for (final color in LudoColor.values) {
      final list = (tokensRaw[color.name] as List<dynamic>? ?? [])
          .map((e) => LudoToken.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      tokensMap[color] = list.isEmpty
          ? List.generate(4, (i) => LudoToken(color: color, id: i))
          : list;
    }
    final sixesRaw = json['sixesRolled'] as Map<String, dynamic>? ?? {};
    final sixesMap = <LudoColor, int>{
      for (final entry in sixesRaw.entries)
        LudoColor.fromName(entry.key): (entry.value as num).toInt(),
    };

    return LudoGameState(
      seats: seatsRaw,
      tokens: tokensMap,
      currentTurn: LudoColor.fromName(json['currentTurn'] as String? ?? 'red'),
      phase: TurnPhase.fromName(json['phase'] as String? ?? 'waitingForRoll'),
      lastDiceValue: json['lastDiceValue'] as int?,
      consecutiveSixes: json['consecutiveSixes'] as int? ?? 0,
      rankings: (json['rankings'] as List<dynamic>? ?? [])
          .map((e) => LudoColor.fromName(e as String))
          .toList(),
      rules: LudoRules.fromJson(
        Map<String, dynamic>.from(json['rules'] as Map? ?? {}),
      ),
      turnNumber: json['turnNumber'] as int? ?? 1,
      capturesByRed: json['capturesByRed'] as int? ?? 0,
      capturesByGreen: json['capturesByGreen'] as int? ?? 0,
      capturesByYellow: json['capturesByYellow'] as int? ?? 0,
      capturesByBlue: json['capturesByBlue'] as int? ?? 0,
      sixesRolled: sixesMap,
      lastEventMessage: json['lastEventMessage'] as String?,
      version: json['version'] as int? ?? 0,
      entryFee: (json['entryFee'] as num?)?.toInt() ?? 0,
      prizePot: (json['prizePot'] as num?)?.toInt() ?? 0,
    );
  }
}
