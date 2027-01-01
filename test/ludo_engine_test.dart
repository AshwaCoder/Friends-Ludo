import 'package:flutter_test/flutter_test.dart';
import 'package:friends_ludo/game/ludo_engine.dart';
import 'package:friends_ludo/models/ludo_board_coords.dart';
import 'package:friends_ludo/models/ludo_types.dart';

void main() {
  group('LudoBoardCoords', () {
    test('outer track has 52 unique cells', () {
      expect(LudoBoardCoords.outerTrack.length, 52);
      final keys = LudoBoardCoords.outerTrack
          .map((p) => '${p.row.toInt()},${p.col.toInt()}')
          .toSet();
      expect(keys.length, 52);
    });

    test('each color has 5 home stretch cells leading to center', () {
      for (final color in LudoColor.values) {
        expect(LudoBoardCoords.homeStretch[color]!.length, 5);
      }
    });
  });

  group('LudoEngine rules', () {
    test('rolling non-6 with all tokens in yard auto-skips turn', () {
      final seats = LudoEngine.defaultOfflineSeats(playerCount: 2, humanCount: 2);
      final state = LudoEngine.createNewGame(seats: seats);
      expect(state.currentTurn, LudoColor.red);

      final (next, roll) = LudoEngine.rollDice(state, forcedValue: 4);
      expect(roll.autoSkipped, isTrue);
      expect(roll.legalTokenIds, isEmpty);
      expect(next.currentTurn, LudoColor.yellow);
      expect(next.phase, TurnPhase.waitingForRoll);
    });

    test('rolling 6 lets player exit yard and grants bonus roll', () {
      final seats = LudoEngine.defaultOfflineSeats(playerCount: 2, humanCount: 2);
      final state = LudoEngine.createNewGame(seats: seats);
      final (afterRoll, roll) = LudoEngine.rollDice(state, forcedValue: 6);
      expect(roll.legalTokenIds, [0, 1, 2, 3]);
      expect(afterRoll.phase, TurnPhase.waitingForMove);

      final (afterMove, move) = LudoEngine.moveToken(afterRoll, 0);
      expect(move.exitedYard, isTrue);
      expect(move.toStep, 0);
      expect(move.grantsBonusRoll, isTrue);
      expect(afterMove.currentTurn, LudoColor.red);
      expect(afterMove.phase, TurnPhase.waitingForRoll);
    });

    test('triple six forfeits the 3rd turn', () {
      final seats = LudoEngine.defaultOfflineSeats(playerCount: 2, humanCount: 2);
      var state = LudoEngine.createNewGame(
        seats: seats,
        rules: const LudoRules(tripleSixForfeit: true),
      );
      (state, _) = LudoEngine.rollDice(state, forcedValue: 6);
      (state, _) = LudoEngine.moveToken(state, 0);
      (state, _) = LudoEngine.rollDice(state, forcedValue: 6);
      (state, _) = LudoEngine.moveToken(state, 0);
      final (afterThird, roll3) = LudoEngine.rollDice(state, forcedValue: 6);
      expect(roll3.forfeitedByTripleSix, isTrue);
      expect(afterThird.currentTurn, LudoColor.yellow);
      expect(afterThird.consecutiveSixes, 0);
    });

    test('capturing opponent on non-safe square sends them to yard and grants bonus roll', () {
      final seats = LudoEngine.defaultOfflineSeats(playerCount: 2, humanCount: 2);
      var state = LudoEngine.createNewGame(seats: seats);
      // Place Red token 0 at step 2 (track 2) and Yellow token 0 at step 29 (track (26+29)%52 = 3)
      final updatedTokens = Map<LudoColor, List<LudoToken>>.from(state.tokens);
      updatedTokens[LudoColor.red] = [
        const LudoToken(color: LudoColor.red, id: 0, step: 2),
        const LudoToken(color: LudoColor.red, id: 1, step: -1),
        const LudoToken(color: LudoColor.red, id: 2, step: -1),
        const LudoToken(color: LudoColor.red, id: 3, step: -1),
      ];
      updatedTokens[LudoColor.yellow] = [
        const LudoToken(color: LudoColor.yellow, id: 0, step: 29),
        const LudoToken(color: LudoColor.yellow, id: 1, step: -1),
        const LudoToken(color: LudoColor.yellow, id: 2, step: -1),
        const LudoToken(color: LudoColor.yellow, id: 3, step: -1),
      ];
      state = state.copyWith(tokens: updatedTokens);

      final (afterRoll, _) = LudoEngine.rollDice(state, forcedValue: 1);
      final (afterMove, outcome) = LudoEngine.moveToken(afterRoll, 0);
      expect(outcome.isCapture, isTrue);
      expect(outcome.capturedTokens.length, 1);
      expect(outcome.grantsBonusRoll, isTrue);
      expect(afterMove.tokens[LudoColor.yellow]![0].step, -1);
      expect(afterMove.currentTurn, LudoColor.red);
      expect(afterMove.capturesByRed, 1);
    });

    test('exact roll required to finish token and reach gameOver', () {
      final seats = LudoEngine.defaultOfflineSeats(playerCount: 2, humanCount: 2);
      var state = LudoEngine.createNewGame(seats: seats);
      final updatedTokens = Map<LudoColor, List<LudoToken>>.from(state.tokens);
      updatedTokens[LudoColor.red] = [
        const LudoToken(color: LudoColor.red, id: 0, step: 56),
        const LudoToken(color: LudoColor.red, id: 1, step: 56),
        const LudoToken(color: LudoColor.red, id: 2, step: 56),
        const LudoToken(color: LudoColor.red, id: 3, step: 54),
      ];
      state = state.copyWith(tokens: updatedTokens);

      expect(LudoEngine.legalTokenIds(state, LudoColor.red, 3), isEmpty);
      expect(LudoEngine.legalTokenIds(state, LudoColor.red, 2), [3]);

      final (afterRoll, _) = LudoEngine.rollDice(state, forcedValue: 2);
      final (afterMove, outcome) = LudoEngine.moveToken(afterRoll, 3);
      expect(outcome.reachedHome, isTrue);
      expect(afterMove.phase, TurnPhase.gameOver);
      expect(afterMove.winner, LudoColor.red);
      expect(afterMove.rankings, [LudoColor.red, LudoColor.yellow]);
    });

    test('opponent blockade blocks passage when blockadesEnabled is true', () {
      final seats = LudoEngine.defaultOfflineSeats(playerCount: 2, humanCount: 2);
      var state = LudoEngine.createNewGame(
        seats: seats,
        rules: const LudoRules(blockadesEnabled: true),
      );
      final updatedTokens = Map<LudoColor, List<LudoToken>>.from(state.tokens);
      // Red at track 2; Yellow blockade of 2 tokens at track 4 (Yellow step 30)
      updatedTokens[LudoColor.red] = [
        const LudoToken(color: LudoColor.red, id: 0, step: 2),
        const LudoToken(color: LudoColor.red, id: 1, step: -1),
        const LudoToken(color: LudoColor.red, id: 2, step: -1),
        const LudoToken(color: LudoColor.red, id: 3, step: -1),
      ];
      updatedTokens[LudoColor.yellow] = [
        const LudoToken(color: LudoColor.yellow, id: 0, step: 30),
        const LudoToken(color: LudoColor.yellow, id: 1, step: 30),
        const LudoToken(color: LudoColor.yellow, id: 2, step: -1),
        const LudoToken(color: LudoColor.yellow, id: 3, step: -1),
      ];
      state = state.copyWith(tokens: updatedTokens);

      expect(LudoEngine.legalTokenIds(state, LudoColor.red, 1), [0]);
      expect(LudoEngine.legalTokenIds(state, LudoColor.red, 2), isEmpty);
      expect(LudoEngine.legalTokenIds(state, LudoColor.red, 4), isEmpty);
    });

    test('game state JSON serialization round-trips accurately', () {
      final seats = LudoEngine.defaultOfflineSeats(playerCount: 3, humanCount: 1);
      final initial = LudoEngine.createNewGame(
        seats: seats,
        rules: const LudoRules(quickStart: true, blockadesEnabled: true),
      );
      final restored = LudoGameState.fromJson(initial.toJson());
      expect(restored.currentTurn, initial.currentTurn);
      expect(restored.rules.quickStart, isTrue);
      expect(restored.rules.blockadesEnabled, isTrue);
      expect(restored.tokens[LudoColor.red]![0].step, 0);
    });

    test('TokenShape serialization and distinct token shade contrast', () {
      for (final shape in TokenShape.values) {
        expect(TokenShape.fromName(shape.name), shape);
      }
      expect(TokenShape.fromName('unknown'), TokenShape.pawn);

      for (final color in LudoColor.values) {
        expect(color.tokenColor, isNot(equals(color.primary)));
        expect(color.tokenDeep, isNot(equals(color.tokenColor)));
        expect(color.tokenLight, isNot(equals(color.tokenColor)));
      }
    });

    test('board rotation places any target color yard at bottom-left (9, 0)', () {
      for (final color in LudoColor.values) {
        final turns = LudoBoardCoords.ccwTurnsForBottomLeft(color);
        final (rawR, rawC) = LudoBoardCoords.yardOrigin(color);
        final (rotR, rotC) = LudoBoardCoords.rotateCellRectOrigin(
          rawR.toDouble(),
          rawC.toDouble(),
          6.0,
          turns,
        );
        expect(rotR, closeTo(9.0, 0.001));
        expect(rotC, closeTo(0.0, 0.001));

        final corners = LudoBoardCoords.cornerColorsFor(color);
        expect(corners.bottomLeft, color);
        // Clockwise order BL -> TL -> TR -> BR
        expect(corners.topLeft.index, (color.index + 1) % 4);
        expect(corners.topRight.index, (color.index + 2) % 4);
        expect(corners.bottomRight.index, (color.index + 3) % 4);
      }
    });
  });
}
