class PlayerStats {
  final int gamesPlayed;
  final int gamesWon;
  final int capturesMade;
  final int sixesRolled;
  final int currentWinStreak;
  final int bestWinStreak;

  const PlayerStats({
    this.gamesPlayed = 0,
    this.gamesWon = 0,
    this.capturesMade = 0,
    this.sixesRolled = 0,
    this.currentWinStreak = 0,
    this.bestWinStreak = 0,
  });

  double get winRate => gamesPlayed == 0 ? 0 : (gamesWon / gamesPlayed) * 100;

  PlayerStats recordGame({
    required bool won,
    required int captures,
    required int sixes,
  }) {
    final nextStreak = won ? currentWinStreak + 1 : 0;
    return PlayerStats(
      gamesPlayed: gamesPlayed + 1,
      gamesWon: gamesWon + (won ? 1 : 0),
      capturesMade: capturesMade + captures,
      sixesRolled: sixesRolled + sixes,
      currentWinStreak: nextStreak,
      bestWinStreak: nextStreak > bestWinStreak ? nextStreak : bestWinStreak,
    );
  }

  Map<String, dynamic> toJson() => {
        'gamesPlayed': gamesPlayed,
        'gamesWon': gamesWon,
        'capturesMade': capturesMade,
        'sixesRolled': sixesRolled,
        'currentWinStreak': currentWinStreak,
        'bestWinStreak': bestWinStreak,
      };

  factory PlayerStats.fromJson(Map<String, dynamic> json) => PlayerStats(
        gamesPlayed: json['gamesPlayed'] as int? ?? 0,
        gamesWon: json['gamesWon'] as int? ?? 0,
        capturesMade: json['capturesMade'] as int? ?? 0,
        sixesRolled: json['sixesRolled'] as int? ?? 0,
        currentWinStreak: json['currentWinStreak'] as int? ?? 0,
        bestWinStreak: json['bestWinStreak'] as int? ?? 0,
      );
}
