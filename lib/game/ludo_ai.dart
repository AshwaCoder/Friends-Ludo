import 'dart:math';
import '../models/ludo_types.dart';
import 'ludo_engine.dart';

/// Strategic heuristic AI supporting Easy, Smart (Medium), and Master (Hard).
class LudoAi {
  LudoAi._();

  static int chooseToken(
    LudoGameState state,
    LudoColor color,
    int diceValue,
    AiDifficulty difficulty, {
    Random? random,
  }) {
    final rng = random ?? Random();
    final legal = LudoEngine.legalTokenIds(state, color, diceValue);
    if (legal.isEmpty) {
      throw StateError('No legal moves available for AI.');
    }
    if (legal.length == 1) return legal.first;

    if (difficulty == AiDifficulty.easy) {
      // Easy bot plays mostly randomly with slight preference for exiting yard.
      final yardIds = legal.where((id) {
        final tok = state.tokens[color]!.firstWhere((t) => t.id == id);
        return tok.isInYard;
      }).toList();
      if (yardIds.isNotEmpty && rng.nextDouble() < 0.6) {
        return yardIds[rng.nextInt(yardIds.length)];
      }
      return legal[rng.nextInt(legal.length)];
    }

    var bestId = legal.first;
    var bestScore = double.negativeInfinity;

    for (final id in legal) {
      final score = _scoreMove(state, color, id, diceValue, difficulty) +
          rng.nextDouble() * (difficulty == AiDifficulty.medium ? 4.0 : 0.8);
      if (score > bestScore) {
        bestScore = score;
        bestId = id;
      }
    }

    return bestId;
  }

  static double _scoreMove(
    LudoGameState state,
    LudoColor color,
    int tokenId,
    int diceValue,
    AiDifficulty difficulty,
  ) {
    final token = state.tokens[color]!.firstWhere((t) => t.id == tokenId);
    final fromStep = token.step;
    final toStep = token.isInYard ? 0 : fromStep + diceValue;
    var score = 0.0;

    // 1. Finishing a token home is top priority.
    if (toStep == 56) {
      score += 120.0;
    }

    // 2. Entering the safe home stretch is very valuable.
    if (fromStep <= 50 && toStep >= 51) {
      score += 65.0;
    }

    // 3. Bringing a new token out of yard increases flexibility.
    if (token.isInYard) {
      final activeOut = state.tokens[color]!
          .where((t) => !t.isInYard && !t.isFinished)
          .length;
      score += activeOut == 0 ? 95.0 : (55.0 - activeOut * 8.0);
    }

    // 4. Outer track capture, safe stars, danger avoidance, and blocking.
    if (toStep >= 0 && toStep <= 50) {
      final destIdx = (color.startTrackIndex + toStep) % 52;
      final isDestSafe = LudoEngine.isSafeTrackIndex(destIdx, state.rules);

      // Check capture potential
      if (!isDestSafe) {
        var captureCount = 0;
        var enemyProgress = 0;
        for (final seat in state.activeSeats) {
          if (seat.color == color) continue;
          for (final opp in state.tokens[seat.color] ?? const <LudoToken>[]) {
            if (opp.trackIndex == destIdx) {
              captureCount++;
              enemyProgress += opp.step;
            }
          }
        }
        if (captureCount > 0) {
          // Capturing a token close to its home hurts the opponent most!
          score += 95.0 * captureCount + enemyProgress * 0.9;
        }
      }

      // Bonus for safe star / start square
      if (isDestSafe) {
        score += 28.0;
      }

      // Danger penalty at destination (Master weights danger much more strongly)
      final destDanger = LudoEngine.dangerScoreAt(state, color, destIdx);
      final dangerWeight = difficulty == AiDifficulty.hard ? 22.0 : 12.0;
      score -= destDanger * dangerWeight;

      // Reward escaping existing danger
      if (fromStep >= 0 && fromStep <= 50) {
        final fromIdx = (color.startTrackIndex + fromStep) % 52;
        final fromDanger = LudoEngine.dangerScoreAt(state, color, fromIdx);
        score += fromDanger * (dangerWeight + 6.0);
      }

      // Reward forming a blockade when blockades are enabled
      if (state.rules.blockadesEnabled) {
        final alliesOnDest = state.tokens[color]!
            .where((t) => t.id != tokenId && t.trackIndex == destIdx)
            .length;
        if (alliesOnDest >= 1) {
          score += 32.0;
        }
      }
    }

    // 5. Mild progress bias so closer-to-home pieces keep racing smoothly.
    score += toStep * 0.45;

    // 6. Avoid breaking an existing ally blockade unless necessary.
    if (state.rules.blockadesEnabled && fromStep >= 0 && fromStep <= 50) {
      final fromIdx = (color.startTrackIndex + fromStep) % 52;
      final alliesLeft = state.tokens[color]!
          .where((t) => t.id != tokenId && t.trackIndex == fromIdx)
          .length;
      if (alliesLeft == 1) {
        score -= 10.0;
      }
    }

    return score;
  }
}
