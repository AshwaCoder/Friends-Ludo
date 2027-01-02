import 'package:flutter/material.dart';
import '../models/coin_rules.dart';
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
  late LudoColor _userColor;
  LudoRules _rules = const LudoRules();
  AiDifficulty _difficulty = AiDifficulty.medium;
  int _playerCount = 4;

  @override
  void initState() {
    super.initState();
    _userColor = widget.session.preferredColor;
    _seats = LudoColor.values.map((color) {
      if (color == _userColor) {
        return PlayerSeat(
          color: color,
          name: widget.session.playerName,
          kind: PlayerKind.human,
          peerId: widget.session.localPeerId,
          isReady: true,
        );
      }
      return PlayerSeat(
        color: color,
        name: '${color.label} Bot',
        kind: PlayerKind.ai,
        aiDifficulty: _difficulty,
        isReady: true,
      );
    }).toList();
  }

  void _selectUserColor(LudoColor targetColor) {
    if (targetColor == _userColor) return;
    final oldColor = _userColor;
    setState(() {
      final oldIdx = _seats.indexWhere((s) => s.color == oldColor);
      final targetIdx = _seats.indexWhere((s) => s.color == targetColor);
      if (oldIdx < 0 || targetIdx < 0) return;

      final oldUserSeat = _seats[oldIdx];
      final displacedSeat = _seats[targetIdx];

      _seats[targetIdx] = oldUserSeat.copyWith(
        color: targetColor,
        name: widget.session.playerName,
        kind: PlayerKind.human,
        peerId: widget.session.localPeerId,
        isReady: true,
      );

      if (displacedSeat.kind == PlayerKind.ai) {
        _seats[oldIdx] = displacedSeat.copyWith(
          color: oldColor,
          name: '${oldColor.label} Bot',
          clearPeerId: true,
        );
      } else if (displacedSeat.kind == PlayerKind.human) {
        final wasDefaultLabel = LudoColor.values.any(
          (c) => c.label.toLowerCase() == displacedSeat.name.trim().toLowerCase(),
        );
        _seats[oldIdx] = displacedSeat.copyWith(
          color: oldColor,
          name: wasDefaultLabel ? oldColor.label : displacedSeat.name,
          clearPeerId: true,
        );
      } else {
        _seats[oldIdx] = PlayerSeat(
          color: oldColor,
          name: '${oldColor.label} (Off)',
          kind: PlayerKind.empty,
        );
      }

      _userColor = targetColor;
      _playerCount = _seats.where((s) => s.isActive).length;
    });
    widget.session.setPreferredColor(targetColor);
  }

  void _applyPlayerCount(int count) {
    setState(() {
      _playerCount = count;
      final idx = _userColor.index;
      final activeColors = count == 2
          ? [_userColor, LudoColor.values[(idx + 2) % 4]]
          : count == 3
              ? [
                  _userColor,
                  LudoColor.values[(idx + 1) % 4],
                  LudoColor.values[(idx + 2) % 4],
                ]
              : LudoColor.values;
      _seats = LudoColor.values.map((color) {
        final existing = _seats.firstWhere((s) => s.color == color);
        if (color == _userColor) {
          return existing.copyWith(
            name: widget.session.playerName,
            kind: PlayerKind.human,
            peerId: widget.session.localPeerId,
            isReady: true,
          );
        }
        if (!activeColors.contains(color)) {
          return existing.copyWith(kind: PlayerKind.empty, clearPeerId: true);
        }
        if (existing.kind == PlayerKind.empty) {
          return existing.copyWith(
            kind: PlayerKind.ai,
            name: '${color.label} Bot',
            aiDifficulty: _difficulty,
            clearPeerId: true,
          );
        }
        return existing;
      }).toList();
    });
  }

  void _toggleSeatKind(int index) {
    final seat = _seats[index];
    if (seat.color == _userColor) return; // User seat is always locked to YOU
    final activeCount = _seats.where((s) => s.isActive).length;
    setState(() {
      if (seat.kind == PlayerKind.human) {
        _seats[index] = seat.copyWith(
          kind: PlayerKind.ai,
          name: '${seat.color.label} Bot',
          aiDifficulty: _difficulty,
          clearPeerId: true,
        );
      } else if (seat.kind == PlayerKind.ai) {
        if (activeCount > 2) {
          _seats[index] = seat.copyWith(
            kind: PlayerKind.empty,
            clearPeerId: true,
          );
        } else {
          _seats[index] = seat.copyWith(
            kind: PlayerKind.human,
            name: seat.color.label,
            clearPeerId: true,
          );
        }
      } else {
        _seats[index] = seat.copyWith(
          kind: PlayerKind.human,
          name: seat.color.label,
          clearPeerId: true,
        );
      }
      _playerCount = _seats.where((s) => s.isActive).length;
    });
  }

  Future<void> _renameFriend(int index) async {
    final seat = _seats[index];
    if (seat.color == _userColor || seat.kind != PlayerKind.human) return;
    final ctrl = TextEditingController(text: seat.name);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text('${seat.color.label} Player Name'),
        content: TextField(
          controller: ctrl,
          maxLength: 18,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Friend name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (updated != null && updated.isNotEmpty && mounted) {
      setState(() {
        _seats[index] = _seats[index].copyWith(name: updated);
      });
    }
  }

  void _startGame() {
    if (_seats.where((s) => s.isActive).length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enable at least 2 players to start.')),
      );
      return;
    }
    final synced = _seats.map((s) {
      if (s.color == _userColor) {
        return s.copyWith(
          name: widget.session.playerName,
          kind: PlayerKind.human,
          peerId: widget.session.localPeerId,
          isReady: true,
        );
      }
      if (s.kind == PlayerKind.ai) {
        return s.copyWith(aiDifficulty: _difficulty, clearPeerId: true);
      }
      return s.copyWith(clearPeerId: true);
    }).toList();
    widget.session.startOfflineGame(
      seats: synced,
      rules: _rules,
      userColor: _userColor,
    );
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
          // Player colour picker
          Text(
            '${widget.session.playerName} (Bottom-Left)',
            style: const TextStyle(
              color: AppTheme.brass,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: LudoColor.values.map((color) {
              final selected = _userColor == color;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    onTap: () => _selectUserColor(color),
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: selected
                            ? color.primary.withValues(alpha: 0.22)
                            : AppTheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? AppTheme.brass
                              : color.primary.withValues(alpha: 0.4),
                          width: selected ? 2.0 : 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color.primary,
                              border: Border.all(
                                color: selected ? AppTheme.ivory : Colors.white24,
                                width: selected ? 2.0 : 1.0,
                              ),
                            ),
                            child: selected
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            color.label,
                            style: TextStyle(
                              color: selected
                                  ? AppTheme.ivory
                                  : AppTheme.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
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
            'Seats (Tap badge to cycle Friend / AI Bot / Off)',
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
            final isUserSeat = seat.color == _userColor;
            return Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: seat.isActive ? AppTheme.surface : AppTheme.bgMid,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isUserSeat
                      ? AppTheme.brass
                      : (seat.isActive
                          ? seat.color.primary.withValues(alpha: 0.5)
                          : AppTheme.borderSubtle),
                  width: isUserSeat ? 1.8 : 1.0,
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
                      border: isUserSeat
                          ? Border.all(color: AppTheme.ivory, width: 1.6)
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: seat.kind == PlayerKind.ai
                        ? const Icon(Icons.smart_toy_rounded,
                            size: 15, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            seat.isActive
                                ? seat.name
                                : '${seat.color.label} (Off)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: seat.isActive
                                  ? AppTheme.textPrimary
                                  : AppTheme.textSecondary,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (isUserSeat) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.brass.withValues(alpha: 0.24),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'YOU',
                              style: TextStyle(
                                color: AppTheme.brass,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!isUserSeat && seat.kind == PlayerKind.human)
                    IconButton(
                      tooltip: 'Rename friend',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _renameFriend(i),
                      icon: const Icon(
                        Icons.edit_rounded,
                        size: 17,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  if (isUserSeat)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.brass.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.brass.withValues(alpha: 0.5),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.person_rounded,
                              size: 15, color: AppTheme.brass),
                          SizedBox(width: 4),
                          Text(
                            'You',
                            style: TextStyle(
                              color: AppTheme.brass,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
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
                                  ? Icons.person_outline_rounded
                                  : (seat.kind == PlayerKind.ai
                                      ? Icons.smart_toy_rounded
                                      : Icons.block_rounded),
                              size: 16,
                              color: AppTheme.brass,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              seat.kind == PlayerKind.human
                                  ? 'Friend'
                                  : (seat.kind == PlayerKind.ai
                                      ? 'AI Bot'
                                      : 'Off'),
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
          Row(
            children: [
              const Text(
                'AI Difficulty',
                style: TextStyle(
                  color: AppTheme.brass,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.brass.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.brass.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.monetization_on_rounded,
                        size: 13, color: AppTheme.yellowPrimary),
                    const SizedBox(width: 4),
                    Text(
                      _seats.any((s) => s.kind == PlayerKind.ai)
                          ? 'Win +${CoinRules.cpuRewardFor(_difficulty)}'
                          : 'Pass & Play',
                      style: const TextStyle(
                        color: AppTheme.ivory,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: AiDifficulty.values.map((d) {
              final selected = _difficulty == d;
              final reward = CoinRules.cpuRewardFor(d);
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
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            d.label,
                            style: TextStyle(
                              color: selected
                                  ? AppTheme.bgDark
                                  : AppTheme.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '+$reward',
                            style: TextStyle(
                              color: selected
                                  ? AppTheme.bgDark.withValues(alpha: 0.85)
                                  : AppTheme.yellowPrimary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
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
                            color: _userColor,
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
            onPressed: _startGame,
            icon: const Icon(Icons.play_arrow_rounded, size: 22),
            label: const Text('Start Game'),
          ),
        ],
      ),
    );
  }
}
