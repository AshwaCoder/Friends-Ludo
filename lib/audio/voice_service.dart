import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'ima_adpcm.dart';

enum TalkMode {
  pushToTalk,
  openMic,
}

/// Manages real-time low-bandwidth voice chat via native Android AudioRecord/AudioTrack
/// compressed with pure-Dart IMA-ADPCM (4:1 ratio).
///
/// Key fixes for reliable PTT & Open Mic:
/// - Attaches EventChannel listener BEFORE calling native `start` so zero frames are lost.
/// - Checks the boolean return value of native `start` instead of silently ignoring failures.
/// - Batches 3 PCM frames (~60ms, ~16 pkt/s) before publishing so public MQTT brokers don't throttle.
/// - Prevents async permission-dialog race conditions with `_pttWanted`.
/// - Uses a gentle noise gate (0.025) + 360ms hangover timer in Open Mic mode so normal speech transmits smoothly.
class VoiceService extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel('friends_ludo/voice');
  static const EventChannel _captureChannel =
      EventChannel('friends_ludo/voice_stream');

  /// 3 × 20ms frames (1920 PCM bytes -> ~484 ADPCM bytes) ≈ 16 packets/sec.
  static const int _batchThresholdBytes = 1920;
  static const double _openMicGateThreshold = 0.025;
  static const Duration _openMicHangover = Duration(milliseconds: 360);

  StreamSubscription<dynamic>? _captureSub;
  final Map<String, DateTime> _lastSpokeAt = {};
  final Map<String, double> _peerLevels = {};
  final BytesBuilder _txBuffer = BytesBuilder(copy: false);
  Timer? _decayTimer;
  Timer? _statusClearTimer;

  void Function(String base64Adpcm, double level)? onEncodedFrame;

  bool _isSupported = !kIsWeb && Platform.isAndroid;
  bool _hasPermission = false;
  bool _isActive = false;
  bool _playbackStarted = false;
  bool _starting = false;
  bool _isMuted = true;
  bool _isDeafened = false;
  bool _speakerOn = true;
  bool _pttPressed = false;
  bool _pttWanted = false;
  TalkMode _talkMode = TalkMode.pushToTalk;
  double _localLevel = 0.0;
  double _batchPeakLevel = 0.0;
  DateTime? _hangoverUntil;
  String? _statusMessage;

  bool get isSupported => _isSupported;
  bool get hasPermission => _hasPermission;
  bool get isActive => _isActive;
  bool get isMuted => _isMuted;
  bool get isDeafened => _isDeafened;
  bool get speakerOn => _speakerOn;
  bool get pttPressed => _pttPressed;
  TalkMode get talkMode => _talkMode;
  double get localLevel => _localLevel;
  String? get statusMessage => _statusMessage;

  bool get isTransmitting {
    if (!_isActive || _isMuted) return false;
    if (_talkMode == TalkMode.pushToTalk) return _pttPressed;
    if (_localLevel > _openMicGateThreshold) return true;
    final until = _hangoverUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  double speakingLevelFor(String peerId) => _peerLevels[peerId] ?? 0.0;

  bool isPeerSpeaking(String peerId) {
    final ts = _lastSpokeAt[peerId];
    if (ts == null) return false;
    return DateTime.now().difference(ts).inMilliseconds < 600;
  }

  void _setStatus(String? msg, {bool autoClear = false}) {
    _statusClearTimer?.cancel();
    _statusMessage = msg;
    if (msg != null && autoClear) {
      _statusClearTimer = Timer(const Duration(seconds: 4), () {
        if (_statusMessage == msg) {
          _statusMessage = null;
          notifyListeners();
        }
      });
    }
  }

  bool _missingPlugin = false;

  Future<void> init() async {
    if (!_isSupported) {
      _setStatus('Voice chat available on Android devices');
      return;
    }
    try {
      _hasPermission =
          await _channel.invokeMethod<bool>('hasPermission') ?? false;
      _missingPlugin = false;
      _setStatus(_hasPermission ? null : 'Tap Hold to Talk to allow mic');
    } on MissingPluginException {
      _isSupported = false;
      _missingPlugin = true;
      _setStatus('Voice plugin unavailable — install latest APK');
    } catch (_) {
      _setStatus(null);
    }
    notifyListeners();
  }

  Future<bool> ensurePermission() async {
    if (!_isSupported) {
      _setStatus(
        _missingPlugin
            ? 'Voice plugin unavailable — install latest APK'
            : 'Voice chat available on Android devices',
      );
      notifyListeners();
      return false;
    }
    try {
      final already =
          await _channel.invokeMethod<bool>('hasPermission') ?? false;
      if (already) {
        _hasPermission = true;
        _setStatus(null);
        notifyListeners();
        return true;
      }
      final granted =
          await _channel.invokeMethod<bool>('requestPermission') ?? false;
      _hasPermission = granted;
      _setStatus(
        granted ? 'Mic ready — hold to talk!' : 'Mic permission denied — chat still works',
        autoClear: granted,
      );
      notifyListeners();
      return granted;
    } catch (_) {
      _setStatus('Could not request microphone permission');
      notifyListeners();
      return false;
    }
  }

  Future<bool> startSession() async {
    if (!_isSupported) {
      _setStatus(
        _missingPlugin
            ? 'Voice plugin unavailable — install latest APK'
            : 'Voice chat available on Android devices',
      );
      notifyListeners();
      return false;
    }
    if (_isActive) return true;
    if (_starting) return false;
    _starting = true;

    try {
      final ok = await ensurePermission();
      if (!ok) return false;

      // Subscribe BEFORE starting native AudioRecord so zero frames are missed.
      await _captureSub?.cancel();
      _captureSub = _captureChannel.receiveBroadcastStream().listen(
        _handleCapturedPcm,
        onError: (Object err) {
          _isActive = false;
          _isMuted = true;
          _pttPressed = false;
          _setStatus('Microphone error — tap to retry');
          notifyListeners();
        },
      );

      final started =
          await _channel.invokeMethod<bool>('start', {'speakerOn': _speakerOn}) ??
              false;
      if (!started) {
        await _captureSub?.cancel();
        _captureSub = null;
        _isActive = false;
        _isMuted = true;
        _setStatus('Could not open microphone');
        notifyListeners();
        return false;
      }

      _isActive = true;
      _playbackStarted = true;
      _startDecayTimer();
      notifyListeners();
      return true;
    } catch (_) {
      await _captureSub?.cancel();
      _captureSub = null;
      _isActive = false;
      _isMuted = true;
      _setStatus('Could not start voice engine');
      notifyListeners();
      return false;
    } finally {
      _starting = false;
    }
  }

  Future<void> stopSession() async {
    _flushTxBuffer(force: true);
    _decayTimer?.cancel();
    _decayTimer = null;
    _statusClearTimer?.cancel();
    _statusClearTimer = null;
    await _captureSub?.cancel();
    _captureSub = null;
    _localLevel = 0;
    _batchPeakLevel = 0;
    _hangoverUntil = null;
    _pttPressed = false;
    _pttWanted = false;
    _isMuted = true;
    _lastSpokeAt.clear();
    _peerLevels.clear();

    if (_isSupported && (_isActive || _playbackStarted)) {
      try {
        await _channel.invokeMethod<void>('stop');
      } catch (_) {}
    }
    _isActive = false;
    _playbackStarted = false;
    notifyListeners();
  }

  Future<void> setTalkMode(TalkMode mode) async {
    _talkMode = mode;
    _pttWanted = false;
    _pttPressed = false;
    _hangoverUntil = null;
    _flushTxBuffer(force: true);

    if (mode == TalkMode.openMic) {
      // One-tap OPEN mode: activate mic and go live immediately!
      final started = await startSession();
      if (started) {
        _isMuted = false;
        _setStatus('Open mic active — speak anytime', autoClear: true);
      } else {
        _isMuted = true;
      }
    } else {
      _localLevel = 0;
      _setStatus('Hold button to talk', autoClear: true);
    }
    notifyListeners();
  }

  Future<void> toggleMute() async {
    if (_isMuted) {
      final started = await startSession();
      if (!started) {
        _isMuted = true;
        notifyListeners();
        return;
      }
      _isMuted = false;
      _setStatus('Mic live', autoClear: true);
    } else {
      _flushTxBuffer(force: true);
      _isMuted = true;
      _localLevel = 0;
      _pttPressed = false;
      _hangoverUntil = null;
      _setStatus(null);
    }
    notifyListeners();
  }

  Future<void> setPttPressed(bool pressed) async {
    _pttWanted = pressed;
    if (!pressed) {
      _pttPressed = false;
      _localLevel = 0;
      _flushTxBuffer(force: true);
      notifyListeners();
      return;
    }

    if (!_isActive) {
      final started = await startSession();
      // If user already released (or Android permission dialog canceled the touch), don't latch on!
      if (!started || !_pttWanted) {
        _pttPressed = false;
        if (started && !_pttWanted) {
          _setStatus('Mic ready — hold to talk!', autoClear: true);
        }
        notifyListeners();
        return;
      }
    }

    _isMuted = false;
    _pttPressed = true;
    _setStatus(null);
    notifyListeners();
  }

  void toggleDeafen() {
    _isDeafened = !_isDeafened;
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    _speakerOn = !_speakerOn;
    if (_isSupported && (_isActive || _playbackStarted)) {
      try {
        await _channel.invokeMethod<void>('setSpeaker', {'on': _speakerOn});
      } catch (_) {}
    }
    notifyListeners();
  }

  void _handleCapturedPcm(dynamic event) {
    if (!_isActive || _isMuted) {
      if (_localLevel > 0) {
        _localLevel = 0;
        notifyListeners();
      }
      return;
    }
    if (_talkMode == TalkMode.pushToTalk && !_pttPressed) return;
    if (event is! Uint8List || event.isEmpty) return;

    final level = ImaAdpcmCodec.rmsLevel(event);
    final prevLevel = _localLevel;
    _localLevel = level;

    if (_talkMode == TalkMode.openMic) {
      final now = DateTime.now();
      if (level >= _openMicGateThreshold) {
        _hangoverUntil = now.add(_openMicHangover);
      } else if (_hangoverUntil == null || now.isAfter(_hangoverUntil!)) {
        _flushTxBuffer(force: true);
        if ((prevLevel - level).abs() > 0.03) notifyListeners();
        return;
      }
    }

    if (level > _batchPeakLevel) _batchPeakLevel = level;
    _txBuffer.add(event);
    if (_txBuffer.length >= _batchThresholdBytes) {
      _flushTxBuffer();
    }

    if ((prevLevel - level).abs() > 0.03) notifyListeners();
  }

  void _flushTxBuffer({bool force = false}) {
    if (_txBuffer.isEmpty) return;
    if (!force && _txBuffer.length < _batchThresholdBytes) return;
    final pcm = _txBuffer.takeBytes();
    final level = _batchPeakLevel;
    _batchPeakLevel = 0.0;
    final encoded = ImaAdpcmCodec.encode(pcm);
    if (encoded.isNotEmpty) {
      onEncodedFrame?.call(base64Encode(encoded), level);
    }
  }

  /// Plays an incoming peer's ADPCM audio frame and updates their speaking indicator.
  Future<void> playRemoteFrame({
    required String peerId,
    required String base64Adpcm,
    required double level,
  }) async {
    if (level > 0.025) {
      _lastSpokeAt[peerId] = DateTime.now();
      _peerLevels[peerId] = level;
      notifyListeners();
    }
    if (_isDeafened || !_isSupported) return;
    try {
      if (!_isActive && !_playbackStarted) {
        // Start playback-only once if user hasn't touched mic yet.
        _playbackStarted = true;
        final ok = await _channel.invokeMethod<bool>('startPlaybackOnly', {
              'speakerOn': _speakerOn,
            }) ??
            false;
        _playbackStarted = ok;
        _startDecayTimer();
      }
      final adpcmBytes = base64Decode(base64Adpcm);
      final pcmBytes = ImaAdpcmCodec.decode(adpcmBytes);
      if (pcmBytes.isNotEmpty) {
        await _channel.invokeMethod<void>('playPcm', {
          'bytes': pcmBytes,
          'speakerOn': _speakerOn,
        });
      }
    } catch (_) {}
  }

  void _startDecayTimer() {
    _decayTimer?.cancel();
    _decayTimer = Timer.periodic(const Duration(milliseconds: 220), (_) {
      final now = DateTime.now();
      var changed = false;
      final staleKeys = <String>[];
      _lastSpokeAt.forEach((peerId, ts) {
        if (now.difference(ts).inMilliseconds >= 600) {
          staleKeys.add(peerId);
        }
      });
      for (final k in staleKeys) {
        _lastSpokeAt.remove(k);
        _peerLevels.remove(k);
        changed = true;
      }
      if (_talkMode == TalkMode.openMic &&
          _hangoverUntil != null &&
          now.isAfter(_hangoverUntil!)) {
        _hangoverUntil = null;
        _localLevel = 0;
        _flushTxBuffer(force: true);
        changed = true;
      }
      if (changed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _decayTimer?.cancel();
    _statusClearTimer?.cancel();
    _captureSub?.cancel();
    super.dispose();
  }
}
