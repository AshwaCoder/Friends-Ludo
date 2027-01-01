import 'package:flutter_test/flutter_test.dart';
import 'package:friends_ludo/game/ludo_engine.dart';
import 'package:friends_ludo/models/ludo_board_coords.dart';
import 'package:friends_ludo/models/ludo_types.dart';
import 'package:friends_ludo/services/lan_host_server.dart';
import 'package:friends_ludo/services/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('User color mapping & bottom-left perspective', () {
    test('Jyoti on Blue with Green also Human stays mapped to Blue', () {
      final session = SessionController()
        ..playerName = 'Jyoti'
        ..sound.enabled = false;

      final seats = [
        const PlayerSeat(
          color: LudoColor.red,
          name: 'Red Bot',
          kind: PlayerKind.ai,
        ),
        const PlayerSeat(
          color: LudoColor.green,
          name: 'Green',
          kind: PlayerKind.human,
        ),
        const PlayerSeat(
          color: LudoColor.yellow,
          name: 'Yellow Bot',
          kind: PlayerKind.ai,
        ),
        const PlayerSeat(
          color: LudoColor.blue,
          name: 'Jyoti',
          kind: PlayerKind.human,
        ),
      ];

      session.startOfflineGame(
        seats: seats,
        rules: const LudoRules(),
        userColor: LudoColor.blue,
      );

      final state = session.gameState!;
      expect(session.myColor, LudoColor.blue);
      expect(session.perspectiveColor, LudoColor.blue);
      expect(session.resolveLocalUserColor(state), LudoColor.blue);
      expect(state.seatFor(LudoColor.blue).peerId, session.localPeerId);
      expect(state.seatFor(LudoColor.green).peerId, isNull);
      expect(LudoBoardCoords.cornerColorsFor(session.perspectiveColor).bottomLeft,
          LudoColor.blue);
    });

    test('Legacy saved game without peerId resolves user by playerName before first human', () async {
      final session = SessionController()
        ..playerName = 'Jyoti'
        ..sound.enabled = false;

      final seats = [
        const PlayerSeat(
          color: LudoColor.red,
          name: 'Red Bot',
          kind: PlayerKind.ai,
        ),
        const PlayerSeat(
          color: LudoColor.green,
          name: 'Green',
          kind: PlayerKind.human,
        ),
        const PlayerSeat(
          color: LudoColor.yellow,
          name: 'Yellow Bot',
          kind: PlayerKind.ai,
        ),
        const PlayerSeat(
          color: LudoColor.blue,
          name: 'Jyoti',
          kind: PlayerKind.human,
        ),
      ];

      final legacyState = LudoEngine.createNewGame(seats: seats);
      // Simulate stale myColor from an earlier session
      session.myColor = LudoColor.red;
      session.savedOfflineGame = legacyState;

      // resumeOfflineGame must clear stale myColor and map Jyoti -> Blue!
      await session.resumeOfflineGame();
      expect(session.myColor, LudoColor.blue);
      expect(session.perspectiveColor, LudoColor.blue);
    });

    test('startOfflineGame respects explicit userColor even when name matches another seat', () {
      final session = SessionController()
        ..playerName = 'Jyoti'
        ..sound.enabled = false;

      final seats = [
        const PlayerSeat(
          color: LudoColor.red,
          name: 'Red Bot',
          kind: PlayerKind.ai,
        ),
        const PlayerSeat(
          color: LudoColor.green,
          name: 'Jyoti',
          kind: PlayerKind.human,
        ),
        const PlayerSeat(
          color: LudoColor.yellow,
          name: 'Jyoti',
          kind: PlayerKind.human,
        ),
        const PlayerSeat(
          color: LudoColor.blue,
          name: 'Blue Bot',
          kind: PlayerKind.ai,
        ),
      ];

      session.startOfflineGame(
        seats: seats,
        rules: const LudoRules(),
        userColor: LudoColor.yellow,
      );

      expect(session.myColor, LudoColor.yellow);
      expect(session.perspectiveColor, LudoColor.yellow);
      expect(session.gameState!.seatFor(LudoColor.yellow).peerId,
          session.localPeerId);
      expect(session.gameState!.seatFor(LudoColor.green).peerId, isNull);
    });
  });

  group('LanHostServer color swapping', () {
    test('host can swap into AI bot seat and bot moves to old color', () async {
      final host = LanHostServer(hostId: 'host_1', hostName: 'Jyoti');
      try {
        await host.start();
        // Put a bot on Blue
        host.toggleBotAtSeat(LudoColor.blue);
        expect(
          host.lobby!.seats.firstWhere((s) => s.color == LudoColor.blue).kind,
          PlayerKind.ai,
        );

        // Host swaps from Red into Blue (where bot sits)
        host.pickPeerColor('host_1', LudoColor.blue);

        final redSeat =
            host.lobby!.seats.firstWhere((s) => s.color == LudoColor.red);
        final blueSeat =
            host.lobby!.seats.firstWhere((s) => s.color == LudoColor.blue);

        expect(blueSeat.kind, PlayerKind.human);
        expect(blueSeat.peerId, 'host_1');
        expect(blueSeat.name, 'Jyoti');

        expect(redSeat.kind, PlayerKind.ai);
        expect(redSeat.name, 'Red Bot');
        expect(redSeat.peerId, isNull);
      } finally {
        await host.stop();
      }
    });
  });
}
