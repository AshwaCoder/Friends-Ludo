import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:friends_ludo/game/ludo_ai.dart';
import 'package:friends_ludo/game/ludo_engine.dart';
import 'package:friends_ludo/models/ludo_types.dart';

void main() {
  test('smart AI prioritizes capturing an opponent over random advance', () {
    final seats = LudoEngine.defaultOfflineSeats(playerCount: 2, humanCount: 1);
    var state = LudoEngine.createNewGame(seats: seats);
    final tokens = Map<LudoColor, List<LudoToken>>.from(state.tokens);
    // Red token 0 at step 2 (track 2) can capture Yellow at track 5 with roll 3
    // Red token 1 at step 10 (track 10) has no capture
    tokens[LudoColor.red] = [
      const LudoToken(color: LudoColor.red, id: 0, step: 2),
      const LudoToken(color: LudoColor.red, id: 1, step: 10),
      const LudoToken(color: LudoColor.red, id: 2, step: -1),
      const LudoToken(color: LudoColor.red, id: 3, step: -1),
    ];
    tokens[LudoColor.yellow] = [
      const LudoToken(color: LudoColor.yellow, id: 0, step: 31), // (26+31)%52=5
      const LudoToken(color: LudoColor.yellow, id: 1, step: -1),
      const LudoToken(color: LudoColor.yellow, id: 2, step: -1),
      const LudoToken(color: LudoColor.yellow, id: 3, step: -1),
    ];
    state = state.copyWith(tokens: tokens);

    final choice = LudoAi.chooseToken(
      state,
      LudoColor.red,
      3,
      AiDifficulty.hard,
      random: Random(1),
    );
    expect(choice, 0);
  });

  test('smart AI prioritizes finishing a token home', () {
    final seats = LudoEngine.defaultOfflineSeats(playerCount: 2, humanCount: 1);
    var state = LudoEngine.createNewGame(seats: seats);
    final tokens = Map<LudoColor, List<LudoToken>>.from(state.tokens);
    tokens[LudoColor.red] = [
      const LudoToken(color: LudoColor.red, id: 0, step: 15),
      const LudoToken(color: LudoColor.red, id: 1, step: 52), // needs 4 to reach 56
      const LudoToken(color: LudoColor.red, id: 2, step: -1),
      const LudoToken(color: LudoColor.red, id: 3, step: -1),
    ];
    state = state.copyWith(tokens: tokens);

    final choice = LudoAi.chooseToken(
      state,
      LudoColor.red,
      4,
      AiDifficulty.medium,
      random: Random(2),
    );
    expect(choice, 1);
  });
}
