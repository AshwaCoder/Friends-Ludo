import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ludo_types.dart';
import '../models/player_stats.dart';

class StorageService {
  static const String _keyPlayerName = 'player_name';
  static const String _keySoundEnabled = 'sound_enabled';
  static const String _keyServerUrl = 'online_server_url';
  static const String _keySavedOfflineGame = 'saved_offline_game';
  static const String _keyStats = 'player_stats';
  static const String _keyTokenShape = 'token_shape';
  static const String _keyUseCustomServer = 'online_use_custom_server';
  static const String _keyPreferredColor = 'preferred_color';
  static const String _keyLocalPeerId = 'local_peer_id';

  static const String defaultRelayUrl = 'wss://your-relay.onrender.com';

  Future<String?> loadLocalPeerId() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyLocalPeerId);
    if (saved == null || saved.trim().isEmpty) return null;
    return saved.trim();
  }

  Future<void> saveLocalPeerId(String peerId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLocalPeerId, peerId.trim());
  }

  Future<String> loadPlayerName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyPlayerName) ?? 'Player';
  }

  Future<void> savePlayerName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPlayerName, name.trim().isEmpty ? 'Player' : name.trim());
  }

  Future<bool> loadSoundEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keySoundEnabled) ?? true;
  }

  Future<void> saveSoundEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySoundEnabled, enabled);
  }

  Future<String> loadServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyServerUrl);
    if (saved == null || saved.trim().isEmpty) return defaultRelayUrl;
    return saved.trim();
  }

  Future<void> saveServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyServerUrl, url.trim());
  }

  Future<LudoGameState?> loadSavedOfflineGame() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keySavedOfflineGame);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final state = LudoGameState.fromJson(map);
      if (state.phase == TurnPhase.gameOver) return null;
      return state;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveOfflineGame(LudoGameState? state) async {
    final prefs = await SharedPreferences.getInstance();
    if (state == null || state.phase == TurnPhase.gameOver) {
      await prefs.remove(_keySavedOfflineGame);
      return;
    }
    await prefs.setString(_keySavedOfflineGame, jsonEncode(state.toJson()));
  }

  Future<PlayerStats> loadStats() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyStats);
    if (raw == null || raw.isEmpty) return const PlayerStats();
    try {
      return PlayerStats.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const PlayerStats();
    }
  }

  Future<void> saveStats(PlayerStats stats) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStats, jsonEncode(stats.toJson()));
  }

  Future<TokenShape> loadTokenShape() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyTokenShape);
    if (raw == null || raw.isEmpty) return TokenShape.pawn;
    return TokenShape.fromName(raw);
  }

  Future<void> saveTokenShape(TokenShape shape) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyTokenShape, shape.name);
  }

  Future<bool> loadUseCustomServer() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyUseCustomServer) ?? false;
  }

  Future<void> saveUseCustomServer(bool useCustom) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyUseCustomServer, useCustom);
  }

  Future<LudoColor> loadPreferredColor() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyPreferredColor);
    if (raw == null || raw.isEmpty) return LudoColor.blue;
    return LudoColor.fromName(raw);
  }

  Future<void> savePreferredColor(LudoColor color) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPreferredColor, color.name);
  }

  static const String _keyCoins = 'ludo_coins';
  static const String _keyLastPaidGameKey = 'last_paid_online_game_key';

  Future<int> loadCoins({int defaultBalance = 500}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyCoins) ?? defaultBalance;
  }

  Future<void> saveCoins(int coins) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyCoins, coins < 0 ? 0 : coins);
  }

  Future<String?> loadLastPaidGameKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLastPaidGameKey);
  }

  Future<void> saveLastPaidGameKey(String? key) async {
    final prefs = await SharedPreferences.getInstance();
    if (key == null || key.isEmpty) {
      await prefs.remove(_keyLastPaidGameKey);
    } else {
      await prefs.setString(_keyLastPaidGameKey, key);
    }
  }
}
