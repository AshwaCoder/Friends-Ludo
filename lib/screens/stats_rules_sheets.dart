import 'package:flutter/material.dart';
import '../models/player_stats.dart';
import '../theme/app_theme.dart';

class StatsRulesSheets {
  static Future<void> showStats(BuildContext context, PlayerStats stats) {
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
            const Text(
              'Career Stats',
              style: TextStyle(
                color: AppTheme.ivory,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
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
            _RuleRow('Safe Star Squares', 'Tokens on colored start squares and gold stars cannot be captured.'),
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
