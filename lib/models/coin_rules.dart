import 'ludo_types.dart';

/// Shared economy rules for Ludo Coins across Offline, Online, and P2P modes.
///
/// - **Online**: Players bet equal stakes (e.g., 100 coins each). Winner keeps 95%
///   of the gross pot (e.g., 2 × 100 = 200 -> **190 coins**; 5% table fee).
/// - **Offline vs CPU**: Zero entry fee; earn **100** (Easy), **200** (Smart),
///   or **300** (Master) coins when beating AI bots.
/// - **P2P Nearby**: Zero coins involved.
class CoinRules {
  CoinRules._();

  static const int startingCoins = 500;
  static const int defaultOnlineStake = 100;
  static const List<int> onlineStakeOptions = [0, 50, 100, 250, 500];
  static const double onlineFeeRate = 0.05;

  /// Returns the prize pot awarded to the winner after the 5% table fee.
  /// Example: 2 players × 100 = 200 gross -> fee 10 -> **190 coins**.
  static int winnerPrizeFor({
    required int entryFee,
    required int playerCount,
  }) {
    if (entryFee <= 0 || playerCount < 2) return 0;
    final gross = entryFee * playerCount;
    final fee = (gross * onlineFeeRate).floor();
    return gross - fee;
  }

  /// Offline reward for beating CPU bots based on AI difficulty.
  static int cpuRewardFor(AiDifficulty difficulty) {
    switch (difficulty) {
      case AiDifficulty.easy:
        return 100;
      case AiDifficulty.medium:
        return 200;
      case AiDifficulty.hard:
        return 300;
    }
  }

  /// Computes the Offline CPU coin reward for a game state (0 if no AI bots).
  static int offlineRewardForSeats(List<PlayerSeat> seats) {
    final aiSeats = seats.where((s) => s.kind == PlayerKind.ai).toList();
    if (aiSeats.isEmpty) return 0;
    // Use the highest active AI difficulty so challenging tables pay fairly.
    var best = 0;
    for (final s in aiSeats) {
      final r = cpuRewardFor(s.aiDifficulty);
      if (r > best) best = r;
    }
    return best;
  }
}
