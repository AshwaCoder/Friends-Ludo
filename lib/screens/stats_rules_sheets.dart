import 'package:flutter/material.dart';
import '../models/ludo_types.dart';
import '../models/player_stats.dart';
import '../services/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/token_painter.dart';

class StatsRulesSheets {
  static Future<void> showStats(
    BuildContext context,
    PlayerStats stats, {
    int? coins,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.bgMid,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Career Stats',
                  style: TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                if (coins != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.brass.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppTheme.brass.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.monetization_on_rounded,
                          size: 16,
                          color: AppTheme.yellowPrimary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$coins',
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.2,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _StatTile('Games Played', '${stats.gamesPlayed}'),
                _StatTile('Wins', '${stats.gamesWon}'),
                _StatTile('Win Rate', '${stats.winRate.toStringAsFixed(0)}%'),
                _StatTile('Best Streak', '${stats.bestWinStreak}'),
                _StatTile('Captures', '${stats.capturesMade}'),
                _StatTile('Sixes Rolled', '${stats.sixesRolled}'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> showCoinInfo(
    BuildContext context, {
    required int coins,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.bgMid,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.monetization_on_rounded,
                  color: AppTheme.yellowPrimary,
                  size: 26,
                ),
                const SizedBox(width: 8),
                Text(
                  '$coins Ludo Coins',
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const _RuleRow(
              'Online Betting',
              'Bet equal coins (50, 100, 250, or 500 each). Winner keeps 95% of the pot — e.g. 2 × 100 = 200 → winner keeps 190!',
            ),
            const _RuleRow(
              'Offline vs CPU Rewards',
              'Play against AI bots to earn free coins: Easy (+100), Smart (+200), Master (+300).',
            ),
            const _RuleRow(
              'P2P Nearby',
              'Zero coins are involved in P2P games — pure friendly play!',
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> showTokenShapes(
    BuildContext context,
    SessionController session,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.bgMid,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => ListenableBuilder(
        listenable: session,
        builder: (_, __) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choose Token Shape',
                style: TextStyle(
                  color: AppTheme.ivory,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Previewed on colored start squares for contrast',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 16),
              GridView.count(
                shrinkWrap: true,
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.92,
                physics: const NeverScrollableScrollPhysics(),
                children: TokenShape.values.map((shape) {
                  final selected = session.tokenShape == shape;
                  return InkWell(
                    onTap: () => session.setTokenShape(shape),
                    borderRadius: BorderRadius.circular(16),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTheme.surfaceElevated
                            : AppTheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selected
                              ? AppTheme.brass
                              : AppTheme.borderSubtle,
                          width: selected ? 2.0 : 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // 2x2 preview sitting on matching colored board swatches
                          SizedBox(
                            width: 60,
                            height: 60,
                            child: GridView.count(
                              crossAxisCount: 2,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: EdgeInsets.zero,
                              mainAxisSpacing: 3,
                              crossAxisSpacing: 3,
                              children: LudoColor.values.map((c) {
                                return Container(
                                  decoration: BoxDecoration(
                                    color: c.primary,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  alignment: Alignment.center,
                                  child: TokenPreviewBadge(
                                    color: c,
                                    shape: shape,
                                    size: 24,
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            shape.label,
                            style: TextStyle(
                              color: selected
                                  ? AppTheme.brass
                                  : AppTheme.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> showRules(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.bgMid,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const Padding(
        padding: EdgeInsets.fromLTRB(22, 18, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How to Play Friends Ludo',
              style: TextStyle(
                color: AppTheme.ivory,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 12),
            _RuleRow('Roll a 6', 'Bring a token out of your yard onto the start square and roll again.'),
            _RuleRow('Triple-6 Forfeit', 'Rolling three 6s in a row cancels the 3rd turn (optional rule).'),
            _RuleRow('Safe Star Squares', 'Tokens on colored start squares (white star) and black star squares cannot be captured.'),
            _RuleRow('Capture Bonus', 'Landing on an opponent outside a safe square sends them back to yard and grants an extra roll.'),
            _RuleRow('Exact Finish', 'Roll the exact number needed to move all 4 tokens into your center home triangle.'),
          ],
        ),
      ),
    );
  }

  static Future<void> showVoiceTips(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.bgMid,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const Padding(
        padding: EdgeInsets.fromLTRB(22, 18, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Talk During Play',
              style: TextStyle(
                color: AppTheme.ivory,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 12),
            _RuleRow('Push-to-Talk (PTT)', 'Hold the mic button whenever you want to speak. Cleanest in noisy rooms!'),
            _RuleRow('Open Mic Mode', 'Tap the PTT chip to switch to OPEN for hands-free voice chat with noise gating.'),
            _RuleRow('P2P Offline Voice', 'Works over local Wi-Fi or hotspot with zero internet using compressed IMA-ADPCM audio.'),
            _RuleRow('Live Chat & Bubbles', 'Text messages and quick reactions pop up right beside your corner on the board.'),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;

  const _StatTile(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.brass,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  final String title;
  final String body;

  const _RuleRow(this.title, this.body);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: CircleAvatar(radius: 3.5, backgroundColor: AppTheme.brass),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(fontSize: 13.5, height: 1.38),
                children: [
                  TextSpan(
                    text: '$title: ',
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(
                    text: body,
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
