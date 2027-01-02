import 'dart:math';
import '../models/ludo_board_coords.dart';
import '../models/ludo_types.dart';

class LudoEngine {
  LudoEngine._();

  /// Creates a fresh game state for the provided 4 seats (active or empty).
  static LudoGameState createNewGame({
    required List<PlayerSeat> seats,
    LudoRules rules = const LudoRules(),
    int entryFee = 0,
    int prizePot = 0,
  }) {
    final normalizedSeats = List<PlayerSeat>.generate(4, (i) {
      final color = LudoColor.values[i];
      return seats.firstWhere(
        (s) => s.color == color,
        orElse: () => PlayerSeat(
          color: color,
          name: color.label,
          kind: PlayerKind.empty,
        ),
      );
    });

    final active = normalizedSeats.where((s) => s.isActive).toList();
    assert(active.length >= 2, 'At least 2 active players are required.');

    final tokens = <LudoColor, List<LudoToken>>{};
    for (final seat in normalizedSeats) {
      tokens[seat.color] = List.generate(
        4,
        (i) => LudoToken(
          color: seat.color,
          id: i,
          // In Quick Start, token 0 begins on the start square (step 0).
          step: (rules.quickStart && seat.isActive && i == 0) ? 0 : -1,
        ),
      );
    }

    return LudoGameState(
      seats: normalizedSeats,
      tokens: tokens,
      currentTurn: active.first.color,
      phase: TurnPhase.waitingForRoll,
      lastDiceValue: null,
      consecutiveSixes: 0,
      rankings: const [],
      rules: rules,
      turnNumber: 1,
      sixesRolled: {for (final c in LudoColor.values) c: 0},
      lastEventMessage: '${active.first.name} rolls first!',
      version: 1,
      entryFee: entryFee,
      prizePot: prizePot,
    );
  }

  /// Default 4-seat configuration for quick offline games.
  static List<PlayerSeat> defaultOfflineSeats({
    int playerCount = 4,
    int humanCount = 1,
    AiDifficulty aiDifficulty = AiDifficulty.medium,
  }) {
    // For 2 players, place seats diagonally (Red & Yellow) like classic Ludo.
    final activeColors = playerCount == 2
        ? [LudoColor.red, LudoColor.yellow]
        : playerCount == 3
            ? [LudoColor.red, LudoColor.green, LudoColor.yellow]
            : LudoColor.values;

    var assignedHumans = 0;
    return LudoColor.values.map((color) {
      if (!activeColors.contains(color)) {
        return PlayerSeat(
          color: color,
          name: color.label,
          kind: PlayerKind.empty,
        );
      }
      final isHuman = assignedHumans < humanCount;
      if (isHuman) assignedHumans++;
      return PlayerSeat(
        color: color,
        name: isHuman
            ? (humanCount == 1 ? 'You' : 'Player $assignedHumans')
            : '${color.label} Bot',
        kind: isHuman ? PlayerKind.human : PlayerKind.ai,
        aiDifficulty: aiDifficulty,
        isReady: true,
      );
    }).toList();
  }

  static bool isSafeTrackIndex(int index, LudoRules rules) {
    if (!rules.safeStarsEnabled) return false;
    return LudoBoardCoords.safeTrackIndices.contains(index);
  }

  /// Returns whether an opponent blockade exists on [trackIndex].
  static bool hasOpponentBlockade(
    LudoGameState state,
    LudoColor mover,
    int trackIndex,
  ) {
    if (!state.rules.blockadesEnabled) return false;
    for (final seat in state.activeSeats) {
      if (seat.color == mover) continue;
      final count = (state.tokens[seat.color] ?? const [])
          .where((t) => t.trackIndex == trackIndex)
          .length;
      if (count >= 2) return true;
    }
    return false;
  }

  /// Returns token IDs (0..3) of [color] that can legally move for [diceValue].
  static List<int> legalTokenIds(
    LudoGameState state,
    LudoColor color,
    int diceValue,
  ) {
    if (diceValue < 1 || diceValue > 6) return const [];
    final tokens = state.tokens[color] ?? const [];
    final result = <int>[];

    for (final token in tokens) {
      if (token.isFinished) continue;

      if (token.isInYard) {
        if (diceValue != 6) continue;
        final destTrack = color.startTrackIndex;
        if (hasOpponentBlockade(state, color, destTrack)) continue;
        result.add(token.id);
        continue;
      }

      final targetStep = token.step + diceValue;
      if (targetStep > 56) continue;

      // Check intermediate and destination outer track squares for opponent blockades.
      if (state.rules.blockadesEnabled) {
        var blocked = false;
        for (var s = token.step + 1; s <= min(targetStep, 50); s++) {
          final idx = (color.startTrackIndex + s) % 52;
          if (hasOpponentBlockade(state, color, idx)) {
            blocked = true;
            break;
          }
        }
        if (blocked) continue;
      }

      result.add(token.id);
    }

    return result;
  }

  /// Rolls the dice (or uses [forcedValue] for deterministic tests/network sync).
  static (LudoGameState, RollOutcome) rollDice(
    LudoGameState state, {
    int? forcedValue,
    Random? random,
  }) {
    if (state.phase != TurnPhase.waitingForRoll) {
      throw StateError('Cannot roll dice during phase ${state.phase}.');
    }

    final value = forcedValue ?? ((random ?? Random()).nextInt(6) + 1);
    final color = state.currentTurn;
    final nextSixes = value == 6 ? state.consecutiveSixes + 1 : 0;

    final updatedSixCounts = Map<LudoColor, int>.from(state.sixesRolled);
    if (value == 6) {
      updatedSixCounts[color] = (updatedSixCounts[color] ?? 0) + 1;
    }

    final seatName = state.seatFor(color).name;

    // Triple-6 forfeit rule
    if (state.rules.tripleSixForfeit && nextSixes >= 3) {
      final nextTurn = _nextActiveColor(state, color);
      final nextState = state.copyWith(
        lastDiceValue: value,
        consecutiveSixes: 0,
        currentTurn: nextTurn,
        phase: TurnPhase.waitingForRoll,
        turnNumber: state.turnNumber + 1,
        sixesRolled: updatedSixCounts,
        lastEventMessage: '$seatName rolled three 6s! Turn forfeited.',
      );
      return (
        nextState,
        RollOutcome(
          color: color,
          value: value,
          consecutiveSixes: nextSixes,
          forfeitedByTripleSix: true,
          legalTokenIds: const [],
          autoSkipped: true,
        ),
      );
    }

    final legal = legalTokenIds(state, color, value);
    if (legal.isEmpty) {
      final nextTurn = _nextActiveColor(state, color);
      final nextState = state.copyWith(
        lastDiceValue: value,
        consecutiveSixes: 0,
        currentTurn: nextTurn,
        phase: TurnPhase.waitingForRoll,
        turnNumber: state.turnNumber + 1,
        sixesRolled: updatedSixCounts,
        lastEventMessage: '$seatName rolled $value — no legal moves.',
      );
      return (
        nextState,
        RollOutcome(
          color: color,
          value: value,
          consecutiveSixes: nextSixes,
          forfeitedByTripleSix: false,
          legalTokenIds: const [],
          autoSkipped: true,
        ),
      );
    }

    final nextState = state.copyWith(
      lastDiceValue: value,
      consecutiveSixes: nextSixes,
      phase: TurnPhase.waitingForMove,
      sixesRolled: updatedSixCounts,
      lastEventMessage: '$seatName rolled $value!',
    );

    return (
      nextState,
      RollOutcome(
        color: color,
        value: value,
        consecutiveSixes: nextSixes,
        forfeitedByTripleSix: false,
        legalTokenIds: legal,
        autoSkipped: false,
      ),
    );
  }

  /// Moves [tokenId] for the current player using `state.lastDiceValue`.
  static (LudoGameState, MoveOutcome) moveToken(
    LudoGameState state,
    int tokenId,
  ) {
    if (state.phase != TurnPhase.waitingForMove ||
        state.lastDiceValue == null) {
      throw StateError('No pending dice roll to move.');
    }

    final color = state.currentTurn;
    final dice = state.lastDiceValue!;
    final legal = legalTokenIds(state, color, dice);
    if (!legal.contains(tokenId)) {
      throw ArgumentError('Token $tokenId cannot legally move with $dice.');
    }

    final updatedTokens = <LudoColor, List<LudoToken>>{
      for (final e in state.tokens.entries) e.key: List<LudoToken>.from(e.value),
    };

    final moverList = updatedTokens[color]!;
    final idx = moverList.indexWhere((t) => t.id == tokenId);
    final moving = moverList[idx];
    final fromStep = moving.step;
    final exitedYard = moving.isInYard;
    final toStep = exitedYard ? 0 : fromStep + dice;
    moverList[idx] = moving.copyWith(step: toStep);

    final captured = <LudoToken>[];
    var landedOnSafe = false;
    final reachedHome = toStep == 56;

    if (toStep >= 0 && toStep <= 50) {
      final destTrack = (color.startTrackIndex + toStep) % 52;
      landedOnSafe = isSafeTrackIndex(destTrack, state.rules);

      if (!landedOnSafe) {
        for (final seat in state.activeSeats) {
          if (seat.color == color) continue;
          final oppList = updatedTokens[seat.color]!;
          for (var i = 0; i < oppList.length; i++) {
            final opp = oppList[i];
            if (opp.trackIndex == destTrack) {
              captured.add(opp);
              oppList[i] = opp.copyWith(step: -1);
            }
          }
        }
      }
    }

    final capCount = captured.length;
    var capRed = state.capturesByRed;
    var capGreen = state.capturesByGreen;
    var capYellow = state.capturesByYellow;
    var capBlue = state.capturesByBlue;
    switch (color) {
      case LudoColor.red:
        capRed += capCount;
        break;
      case LudoColor.green:
        capGreen += capCount;
        break;
      case LudoColor.yellow:
        capYellow += capCount;
        break;
      case LudoColor.blue:
        capBlue += capCount;
        break;
    }

    // Check rankings
    final rankings = List<LudoColor>.from(state.rankings);
    LudoColor? newlyFinished;
    final allHome = moverList.every((t) => t.isFinished);
    if (allHome && !rankings.contains(color)) {
      rankings.add(color);
      newlyFinished = color;
    }

    final activeColors = state.seats
        .where((s) => s.isPlaying)
        .map((s) => s.color)
        .toList();
    final remaining =
        activeColors.where((c) => !rankings.contains(c)).toList();

    var phase = TurnPhase.waitingForRoll;
    if (remaining.length <= 1) {
      for (final c in remaining) {
        if (!rankings.contains(c)) rankings.add(c);
      }
      phase = TurnPhase.gameOver;
    }

    // Determine bonus roll
    final rolledSix = dice == 6;
    final grantsBonusRoll = phase != TurnPhase.gameOver &&
        !allHome &&
        (rolledSix ||
            (captured.isNotEmpty && state.rules.captureBonusRoll) ||
            (reachedHome && state.rules.finishBonusRoll));

    final seatName = state.seatFor(color).name;
    String eventMsg;
    if (phase == TurnPhase.gameOver) {
      eventMsg = '${state.seatFor(rankings.first).name} wins the game!';
    } else if (newlyFinished != null) {
      eventMsg = '$seatName finished in #${rankings.length} place!';
    } else if (captured.isNotEmpty) {
      eventMsg = '$seatName captured ${captured.length} token(s)! Bonus roll!';
    } else if (reachedHome) {
      eventMsg = grantsBonusRoll
          ? '$seatName brought a token home! Bonus roll!'
          : '$seatName brought a token home!';
    } else if (exitedYard) {
      eventMsg = '$seatName entered the board! Roll again!';
    } else if (grantsBonusRoll) {
      eventMsg = '$seatName gets a bonus roll!';
    } else {
      eventMsg = '$seatName moved.';
    }

    final tempState = state.copyWith(
      tokens: updatedTokens,
      rankings: rankings,
    );

    final nextTurn = phase == TurnPhase.gameOver
        ? color
        : (grantsBonusRoll ? color : _nextActiveColor(tempState, color));

    final nextState = tempState.copyWith(
      currentTurn: nextTurn,
      phase: phase,
      clearDice: false,
      consecutiveSixes: (grantsBonusRoll && rolledSix)
          ? state.consecutiveSixes
          : 0,
      turnNumber: grantsBonusRoll ? state.turnNumber : state.turnNumber + 1,
      capturesByRed: capRed,
      capturesByGreen: capGreen,
      capturesByYellow: capYellow,
      capturesByBlue: capBlue,
      lastEventMessage: eventMsg,
    );

    return (
      nextState,
      MoveOutcome(
        color: color,
        tokenId: tokenId,
        fromStep: fromStep,
        toStep: toStep,
        diceValue: dice,
        exitedYard: exitedYard,
        landedOnSafe: landedOnSafe,
        reachedHome: reachedHome,
        capturedTokens: captured,
        grantsBonusRoll: grantsBonusRoll,
        finishedRankColor: newlyFinished,
      ),
    );
  }

  /// Forfeits [color], marking them LOST, clearing unfinished tokens from the board,
  /// advancing the turn if needed, and ending the game if <= 1 playing seat remains.
  static LudoGameState forfeitPlayer(
    LudoGameState state,
    LudoColor color, {
    String? reason,
  }) {
    final targetSeat = state.seatFor(color);
    if (!targetSeat.isActive || targetSeat.isForfeited) return state;

    final updatedSeats = state.seats.map((s) {
      if (s.color == color) {
        return s.copyWith(
          isConnected: false,
          isForfeited: true,
          clearDisconnectDeadline: true,
        );
      }
      return s;
    }).toList();

    final updatedTokens = <LudoColor, List<LudoToken>>{
      for (final e in state.tokens.entries) e.key: List<LudoToken>.from(e.value),
    };
    final list = updatedTokens[color] ?? const <LudoToken>[];
    updatedTokens[color] = list
        .map((t) => t.isFinished ? t : t.copyWith(step: -1))
        .toList();

    // Remove from current rankings temporarily so forfeited players are placed at the end (LOST).
    final finishedNonForfeited = state.rankings
        .where((c) => c != color && !state.seatFor(c).isForfeited)
        .toList();
    final forfeitedList = updatedSeats
        .where((s) => s.isForfeited)
        .map((s) => s.color)
        .toList();

    final stillPlayingUnfinished = updatedSeats
        .where((s) => s.isPlaying && !finishedNonForfeited.contains(s.color))
        .map((s) => s.color)
        .toList();

    var phase = state.phase;
    var rankings = <LudoColor>[...finishedNonForfeited];

    if (stillPlayingUnfinished.length <= 1 && state.phase != TurnPhase.gameOver) {
      for (final c in stillPlayingUnfinished) {
        if (!rankings.contains(c)) rankings.add(c);
      }
      for (final c in forfeitedList) {
        if (!rankings.contains(c)) rankings.add(c);
      }
      phase = TurnPhase.gameOver;
    } else if (state.phase == TurnPhase.gameOver) {
      rankings = <LudoColor>[...finishedNonForfeited, ...forfeitedList];
    } else {
      for (final c in forfeitedList) {
        if (!rankings.contains(c)) rankings.add(c);
      }
    }

    final tempState = state.copyWith(
      seats: updatedSeats,
      tokens: updatedTokens,
      rankings: rankings,
      phase: phase,
    );

    final eventMsg = reason ??
        (phase == TurnPhase.gameOver && rankings.isNotEmpty
            ? '${targetSeat.name} forfeited (LOST). ${tempState.seatFor(rankings.first).name} wins!'
            : '${targetSeat.name} did not rejoin — forfeited (LOST).');

    if (phase == TurnPhase.gameOver) {
      return tempState.copyWith(
        clearDice: true,
        consecutiveSixes: 0,
        lastEventMessage: eventMsg,
      );
    }

    if (state.currentTurn == color) {
      final nextTurn = _nextActiveColor(tempState, color);
      return tempState.copyWith(
        currentTurn: nextTurn,
        phase: TurnPhase.waitingForRoll,
        clearDice: true,
        consecutiveSixes: 0,
        turnNumber: state.turnNumber + 1,
        lastEventMessage: eventMsg,
      );
    }

    return tempState.copyWith(lastEventMessage: eventMsg);
  }

  /// Next active non-forfeited player clockwise who has not finished yet.
  static LudoColor _nextActiveColor(LudoGameState state, LudoColor from) {
    final startIdx = LudoColor.values.indexOf(from);
    for (var offset = 1; offset <= 4; offset++) {
      final candidate = LudoColor.values[(startIdx + offset) % 4];
      final seat = state.seatFor(candidate);
      if (seat.isPlaying && !state.rankings.contains(candidate)) {
        return candidate;
      }
    }
    return from;
  }

  /// Counts how many opponent tokens can capture a piece on [trackIndex] in 1 roll.
  static int dangerScoreAt(
    LudoGameState state,
    LudoColor color,
    int trackIndex,
  ) {
    if (isSafeTrackIndex(trackIndex, state.rules)) return 0;
    var threats = 0;
    for (final seat in state.activeSeats) {
      if (seat.color == color) continue;
      for (final opp in state.tokens[seat.color] ?? const []) {
        final oppIdx = opp.trackIndex;
        if (oppIdx == null) continue;
        final dist = (trackIndex - oppIdx + 52) % 52;
        if (dist >= 1 && dist <= 6 && opp.step + dist <= 50) {
          threats++;
        }
      }
    }
    return threats;
  }
}
