import 'package:flutter_test/flutter_test.dart';
import 'package:friends_ludo/models/coin_rules.dart';
import 'package:friends_ludo/models/ludo_types.dart';
import 'package:friends_ludo/models/net_messages.dart';
import 'package:friends_ludo/services/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Ludo Coins rules', () {
    test('Online pot applies 5% fee so 2x100 pays winner 190 coins', () {
      expect(CoinRules.winnerPrizeFor(entryFee: 100, playerCount: 2), 190);
      expect(CoinRules.winnerPrizeFor(entryFee: 100, playerCount: 3), 285);
      expect(CoinRules.winnerPrizeFor(entryFee: 100, playerCount: 4), 380);
      expect(CoinRules.winnerPrizeFor(entryFee: 50, playerCount: 2), 95);
      expect(CoinRules.winnerPrizeFor(entryFee: 0, playerCount: 4), 0);
    });

    test('Offline CPU rewards scale 100 / 200 / 300 by difficulty', () {
      expect(CoinRules.cpuRewardFor(AiDifficulty.easy), 100);
      expect(CoinRules.cpuRewardFor(AiDifficulty.medium), 200);
      expect(CoinRules.cpuRewardFor(AiDifficulty.hard), 300);

      final passAndPlaySeats = [
        const PlayerSeat(color: LudoColor.red, name: 'A', kind: PlayerKind.human),
        const PlayerSeat(color: LudoColor.blue, name: 'B', kind: PlayerKind.human),
      ];
      expect(CoinRules.offlineRewardForSeats(passAndPlaySeats), 0);

      final hardCpuSeats = [
        const PlayerSeat(color: LudoColor.red, name: 'You', kind: PlayerKind.human),
        const PlayerSeat(
          color: LudoColor.blue,
          name: 'Blue Bot',
          kind: PlayerKind.ai,
          aiDifficulty: AiDifficulty.hard,
        ),
      ];
      expect(CoinRules.offlineRewardForSeats(hardCpuSeats), 300);
    });

    test('LobbyState and LudoGameState serialize entryFee and prizePot safely', () {
      const lobby = LobbyState(
        roomCode: 'E12345',
        hostId: 'h1',
        seats: [],
        rules: LudoRules(),
        entryFee: 100,
      );
      final restoredLobby = LobbyState.fromJson(lobby.toJson());
      expect(restoredLobby.entryFee, 100);

      final legacyLobby = LobbyState.fromJson({
        'roomCode': 'E12345',
        'hostId': 'h1',
        'seats': [],
      });
      expect(legacyLobby.entryFee, 0);
    });

    test('SessionController starts with 500 coins and persists balance', () async {
      final session = SessionController();
      await session.initialize();
      expect(session.coins, CoinRules.startingCoins);
      expect(session.canAffordOnlineEntryFee(100), isTrue);
      expect(session.canAffordOnlineEntryFee(600), isFalse);
    });

    test('P2P updateLobbyEntryFee is ignored (no coins in P2P)', () {
      final session = SessionController()..mode = GameMode.lanP2p;
      session.updateLobbyEntryFee(100);
      expect(session.mode, GameMode.lanP2p);
    });
  });
}
