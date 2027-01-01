import 'package:audioplayers/audioplayers.dart';

enum GameSound {
  tap('tap.wav'),
  diceRoll('dice_roll.wav'),
  tokenStep('token_step.wav'),
  tokenOut('token_out.wav'),
  capture('capture.wav'),
  safeStar('safe_star.wav'),
  tokenHome('token_home.wav'),
  victory('victory.wav'),
  chatPop('chat_pop.wav'),
  turnBell('turn_bell.wav');

  final String fileName;
  const GameSound(this.fileName);
}

class SoundService {
  SoundService({this.enabled = true});

  bool enabled;
  final List<AudioPlayer> _pool = [];
  int _nextIdx = 0;

  AudioPlayer _nextPlayer() {
    if (_pool.length < 4) {
      final p = AudioPlayer();
      p.setReleaseMode(ReleaseMode.stop);
      _pool.add(p);
      return p;
    }
    final p = _pool[_nextIdx % _pool.length];
    _nextIdx++;
    return p;
  }

  Future<void> play(GameSound sound, {double volume = 0.85}) async {
    if (!enabled) return;
    try {
      final player = _nextPlayer();
      await player.stop();
      await player.setVolume(volume);
      await player.play(AssetSource('sounds/${sound.fileName}'));
    } catch (_) {
      // Ignore audio errors on headless/test platforms.
    }
  }

  Future<void> dispose() async {
    for (final p in _pool) {
      try {
        await p.dispose();
      } catch (_) {}
    }
    _pool.clear();
  }
}
