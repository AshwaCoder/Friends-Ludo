import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:friends_ludo/audio/ima_adpcm.dart';
import 'package:friends_ludo/game/ludo_engine.dart';
import 'package:friends_ludo/models/ludo_types.dart';
import 'package:friends_ludo/services/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Rejoin grace window & forfeit (LOST)', () {
    test('PlayerSeat serializes isForfeited & disconnectDeadlineMs with safe defaults', () {
      const seat = PlayerSeat(
        color: LudoColor.blue,
        name: 'Jyoti',
        kind: PlayerKind.human,
        peerId: 'p_123',
        isConnected: false,
        isForfeited: true,
        disconnectDeadlineMs: 1700000060000,
      );
      final restored = PlayerSeat.fromJson(seat.toJson());
      expect(restored.isForfeited, isTrue);
      expect(restored.disconnectDeadlineMs, 1700000060000);
      expect(restored.isPlaying, isFalse);

      // Legacy JSON without new fields stays safe & connected
      final legacy = PlayerSeat.fromJson({
        'color': 'red',
        'name': 'Host',
        'kind': 'human',
      });
      expect(legacy.isForfeited, isFalse);
      expect(legacy.disconnectDeadlineMs, isNull);
      expect(legacy.isPlaying, isTrue);
    });

    test('remainingRejoinSeconds counts down accurately and stops when forfeited', () {
      final now = 1000000;
      final seat = PlayerSeat(
        color: LudoColor.red,
        name: 'Host',
        kind: PlayerKind.human,
        isConnected: false,
        disconnectDeadlineMs: now + 42500,
      );
      expect(seat.remainingRejoinSeconds(now), 43);
      expect(seat.remainingRejoinSeconds(now + 43000), 0);
      expect(seat.copyWith(isConnected: true).remainingRejoinSeconds(now), isNull);
      expect(seat.copyWith(isForfeited: true).remainingRejoinSeconds(now), isNull);
    });

    test('forfeitPlayer ends a 2-player game and places forfeited player last as LOST', () {
      final seats = [
        const PlayerSeat(color: LudoColor.red, name: 'Host', kind: PlayerKind.human, peerId: 'p1'),
        const PlayerSeat(color: LudoColor.blue, name: 'Friend', kind: PlayerKind.human, peerId: 'p2'),
      ];
      var state = LudoEngine.createNewGame(seats: seats);
      // Put a red token on the track so forfeit returns unfinished token to yard
      final tokens = Map<LudoColor, List<LudoToken>>.from(state.tokens);
      tokens[LudoColor.red] = [
        const LudoToken(color: LudoColor.red, id: 0, step: 12),
        const LudoToken(color: LudoColor.red, id: 1, step: -1),
        const LudoToken(color: LudoColor.red, id: 2, step: -1),
        const LudoToken(color: LudoColor.red, id: 3, step: -1),
      ];
      state = state.copyWith(tokens: tokens);

      final after = LudoEngine.forfeitPlayer(state, LudoColor.red);
      expect(after.phase, TurnPhase.gameOver);
      expect(after.winner, LudoColor.blue);
      expect(after.rankings, [LudoColor.blue, LudoColor.red]);
      expect(after.seatFor(LudoColor.red).isForfeited, isTrue);
      expect(after.seatFor(LudoColor.red).disconnectDeadlineMs, isNull);
      expect(after.tokens[LudoColor.red]![0].step, -1);
    });

    test('forfeitPlayer in a 3-player game advances turn and skips forfeited seat forever', () {
      final seats = [
        const PlayerSeat(color: LudoColor.red, name: 'A', kind: PlayerKind.human, peerId: 'p1'),
        const PlayerSeat(color: LudoColor.green, name: 'B', kind: PlayerKind.human, peerId: 'p2'),
        const PlayerSeat(color: LudoColor.yellow, name: 'C', kind: PlayerKind.human, peerId: 'p3'),
      ];
      var state = LudoEngine.createNewGame(seats: seats);
      expect(state.currentTurn, LudoColor.red);

      state = LudoEngine.forfeitPlayer(state, LudoColor.red);
      expect(state.phase, TurnPhase.waitingForRoll);
      expect(state.currentTurn, LudoColor.green);

      // Green rolls 2 (all in yard -> skips) -> Yellow (NOT forfeited Red)
      (state, _) = LudoEngine.rollDice(state, forcedValue: 2);
      expect(state.currentTurn, LudoColor.yellow);

      // Yellow rolls 3 (all in yard -> skips) -> Green (skips forfeited Red!)
      (state, _) = LudoEngine.rollDice(state, forcedValue: 3);
      expect(state.currentTurn, LudoColor.green);
    });

    test('localPeerId persists across SessionController restarts', () async {
      final first = SessionController();
      await first.initialize();
      final savedId = first.localPeerId;
      expect(savedId, isNotEmpty);

      final second = SessionController();
      await second.initialize();
      expect(second.localPeerId, savedId);
    });

    test('IMA-ADPCM codec cleanly encodes & decodes batched 3-frame (1920B) voice packet', () {
      final pcm = Uint8List(1920);
      final bd = ByteData.sublistView(pcm);
      for (var i = 0; i < 960; i++) {
        // Simple triangle wave simulating speech energy
        final sample = ((i % 40) - 20) * 500;
        bd.setInt16(i * 2, sample, Endian.little);
      }
      final encoded = ImaAdpcmCodec.encode(pcm);
      expect(encoded.length, lessThan(pcm.length ~/ 3));
      final decoded = ImaAdpcmCodec.decode(encoded);
      expect(decoded.length, pcm.length);
      expect(ImaAdpcmCodec.rmsLevel(pcm), greaterThan(0.05));
    });
  });
}
