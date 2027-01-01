import 'package:flutter/material.dart';
import '../models/ludo_types.dart';
import '../services/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/token_painter.dart';
import 'game_screen.dart';

class OfflineSetupScreen extends StatefulWidget {
  final SessionController session;

  const OfflineSetupScreen({super.key, required this.session});

  @override
  State<OfflineSetupScreen> createState() => _OfflineSetupScreenState();
}

class _OfflineSetupScreenState extends State<OfflineSetupScreen> {
  late List<PlayerSeat> _seats;
  LudoRules _rules = const LudoRules();
  AiDifficulty _difficulty = AiDifficulty.medium;
  int _playerCount = 4;

  @override
  void initState() {
    super.initState();
    _seats = [
      PlayerSeat(
        color: LudoColor.red,
        name: 'Red Bot',
        kind: PlayerKind.ai,
        aiDifficulty: _difficulty,
        isReady: true,
      ),
      PlayerSeat(
        color: LudoColor.green,
        name: 'Green Bot',
        kind: PlayerKind.ai,
        aiDifficulty: _difficulty,
        isReady: true,
      ),
      PlayerSeat(
        color: LudoColor.yellow,
        name: 'Yellow Bot',
        kind: PlayerKind.ai,
        aiDifficulty: _difficulty,
        isReady: true,
      ),
      PlayerSeat(
        color: LudoColor.blue,
        name: widget.session.playerName,
        kind: PlayerKind.human,
        isReady: true,
      ),
    ];
  }

  void _applyPlayerCount(int count) {
    setState(() {
      _playerCount = count;
      final activeColors = count == 2
          ? [LudoColor.blue, LudoColor.green]
          : count == 3
              ? [LudoColor.blue, LudoColor.red, LudoColor.green]
              : LudoColor.values;
      _seats = LudoColor.values.map((color) {
        final existing = _seats.firstWhere((s) => s.color == color);
        if (!activeColors.contains(color)) {
          return existing.copyWith(kind: PlayerKind.empty);
        }
        if (existing.kind == PlayerKind.empty) {
          return existing.copyWith(
            kind: PlayerKind.ai,
            name: '${color.label} Bot',
            aiDifficulty: _difficulty,
          );
        }
        return existing;
      }).toList();
    });
  }

  void _toggleSeatKind(int index) {
    final activeCount = _seats.where((s) => s.isActive).length;
    setState(() {
      final seat = _seats[index];
      if (seat.kind == PlayerKind.human) {
        _seats[index] = seat.copyWith(
          kind: PlayerKind.ai,
          name: '${seat.color.label} Bot',
          aiDifficulty: _difficulty,
        );
      } else if (seat.kind == PlayerKind.ai) {
        if (activeCount > 2) {
          _seats[index] = seat.copyWith(kind: PlayerKind.empty);
        } else {
          _seats[index] = seat.copyWith(
            kind: PlayerKind.human,
            name: seat.color.label,
          );
        }
      } else {
        _seats[index] = seat.copyWith(
          kind: PlayerKind.human,
          name: seat.color.label,
        );
      }
      _playerCount = _seats.where((s) => s.isActive).length;
    });
  }

  void _startMatch() {
    if (_seats.where((s) => s.isActive).length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enable at least 2 players to start.')),
      );
      return;
    }
    final synced = _seats
        .map((s) => s.kind == PlayerKind.ai
            ? s.copyWith(aiDifficulty: _difficulty)
            : s)
        .toList();
    widget.session.startOfflineGame(seats: synced, rules: _rules);
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => GameScreen(session: widget.session),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Offline Setup')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          // Player count selector
          const Text(
            'Players',
            style: TextStyle(
              color: AppTheme.brass,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [2, 3, 4].map((count) {
              final selected = _playerCount == count;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    selected: selected,
                    showCheckmark: false,
                    selectedColor: AppTheme.brass,
                    backgroundColor: AppTheme.surface,
                    side: BorderSide(
                      color: selected ? AppTheme.brass : AppTheme.borderSubtle,
                    ),
                    label: Center(
                      child: Text(
                        '$count Players',
                        style: TextStyle(
                          color: selected
                              ? AppTheme.bgDark
                              : AppTheme.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    onSelected: (_) => _applyPlayerCount(count),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          // Seat list
          const Text(
            'Seats (Tap badge to cycle Human / Bot / Off)',
            style: TextStyle(
              color: AppTheme.brass,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          ...List.generate(4, (i) {
            final seat = _seats[i];
            return Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: seat.isActive ? AppTheme.surface : AppTheme.bgMid,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: seat.isActive
                      ? seat.color.primary.withValues(alpha: 0.5)
                      : AppTheme.borderSubtle,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: seat.isActive
                          ? seat.color.primary
                          : seat.color.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      seat.isActive ? seat.name : '${seat.color.label} (Off)',
                      style: TextStyle(
                        color: seat.isActive
                            ? AppTheme.textPrimary
                            : AppTheme.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => _toggleSeatKind(i),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.borderSubtle),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            seat.kind == PlayerKind.human
                                ? Icons.person_rounded
                                : (seat.kind == PlayerKind.ai
                                    ? Icons.smart_toy_rounded
                                    : Icons.block_rounded),
                            size: 16,
                            color: AppTheme.brass,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            seat.kind == PlayerKind.human
                                ? 'Human'
                                : (seat.kind == PlayerKind.ai ? 'AI Bot' : 'Off'),
                            style: const TextStyle(
                              color: AppTheme.ivory,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 14),
          // Bot Difficulty
          const Text(
            'AI Difficulty',
            style: TextStyle(
              color: AppTheme.brass,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: AiDifficulty.values.map((d) {
              final selected = _difficulty == d;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    selected: selected,
                    showCheckmark: false,
                    selectedColor: AppTheme.brass,
                    backgroundColor: AppTheme.surface,
                    side: BorderSide(
                      color: selected ? AppTheme.brass : AppTheme.borderSubtle,
                    ),
                    label: Center(
                      child: Text(
                        d.label,
                        style: TextStyle(
                          color: selected
                              ? AppTheme.bgDark
                              : AppTheme.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    onSelected: (_) => setState(() => _difficulty = d),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          // Token Shape selector
          const Text(
            'Token Shape',
            style: TextStyle(
              color: AppTheme.brass,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: widget.session,
            builder: (context, _) => SizedBox(
              height: 78,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: TokenShape.values.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final shape = TokenShape.values[idx];
                  final selected = widget.session.tokenShape == shape;
                  return InkWell(
                    onTap: () => widget.session.setTokenShape(shape),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 72,
                      padding: const EdgeInsets.symmetric(
                          vertical: 7, horizontal: 6),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTheme.surfaceElevated
                            : AppTheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? AppTheme.brass
                              : AppTheme.borderSubtle,
                          width: selected ? 1.8 : 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TokenPreviewBadge(
                            color: LudoColor.red,
                            shape: shape,
                            size: 36,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            shape.label,
                            style: TextStyle(
                              color: selected
                                  ? AppTheme.brass
                                  : AppTheme.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 18),
          // Rules toggles
          const Text(
            'House Rules',
            style: TextStyle(
              color: AppTheme.brass,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.borderSubtle),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Safe Star Squares'),
                  subtitle: const Text('Protect tokens on start & star tiles'),
                  value: _rules.safeStarsEnabled,
                  onChanged: (v) =>
                      setState(() => _rules = _rules.copyWith(safeStarsEnabled: v)),
                ),
                const Divider(height: 1, color: AppTheme.borderSubtle),
                SwitchListTile(
                  title: const Text('Triple-6 Forfeit'),
                  subtitle: const Text('Three 6s in a row ends your turn'),
                  value: _rules.tripleSixForfeit,
                  onChanged: (v) =>
                      setState(() => _rules = _rules.copyWith(tripleSixForfeit: v)),
                ),
                const Divider(height: 1, color: AppTheme.borderSubtle),
                SwitchListTile(
                  title: const Text('Capture Bonus Roll'),
                  subtitle: const Text('Roll again after sending a foe home'),
                  value: _rules.captureBonusRoll,
                  onChanged: (v) =>
                      setState(() => _rules = _rules.copyWith(captureBonusRoll: v)),
                ),
                const Divider(height: 1, color: AppTheme.borderSubtle),
                SwitchListTile(
                  title: const Text('Blockades (2-Token Wall)'),
                  subtitle: const Text('Two same-color tokens block passage'),
                  value: _rules.blockadesEnabled,
                  onChanged: (v) =>
                      setState(() => _rules = _rules.copyWith(blockadesEnabled: v)),
                ),
                const Divider(height: 1, color: AppTheme.borderSubtle),
                SwitchListTile(
                  title: const Text('Quick Start'),
                  subtitle: const Text('Begin with 1 token already on start'),
                  value: _rules.quickStart,
                  onChanged: (v) =>
                      setState(() => _rules = _rules.copyWith(quickStart: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          ElevatedButton.icon(
            onPressed: _startMatch,
            icon: const Icon(Icons.play_arrow_rounded, size: 22),
            label: const Text('Start Game'),
          ),
        ],
      ),
    );
  }
}
