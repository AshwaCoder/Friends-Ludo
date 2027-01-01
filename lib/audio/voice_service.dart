import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'ima_adpcm.dart';

enum TalkMode {
  pushToTalk,
  openMic,
}

/// Manages real-time low-bandwidth voice chat via native Android AudioRecord/AudioTrack
/// compressed with pure-Dart IMA-ADPCM (4:1 ratio).
class VoiceService extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel('friends_ludo/voice');
  static const EventChannel _captureChannel =
      EventChannel('friends_ludo/voice_stream');

  StreamSubscription<dynamic>? _captureSub;
  final Map<String, DateTime> _lastSpokeAt = {};
  final Map<String, double> _peerLevels = {};
  Timer? _decayTimer;

  void Function(String base64Adpcm, double level)? onEncodedFrame;

  bool _isSupported = !kIsWeb && Platform.isAndroid;
  bool _hasPermission = false;
  bool _isActive = false;
  bool _isMuted = true;
  bool _isDeafened = false;
  bool _speakerOn = true;
  bool _pttPressed = false;
  TalkMode _talkMode = TalkMode.pushToTalk;
  double _localLevel = 0.0;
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
    return _talkMode == TalkMode.pushToTalk ? _pttPressed : _localLevel > 0.08;
  }

  double speakingLevelFor(String peerId) => _peerLevels[peerId] ?? 0.0;

  bool isPeerSpeaking(String peerId) {
    final ts = _lastSpokeAt[peerId];
    if (ts == null) return false;
    return DateTime.now().difference(ts).inMilliseconds < 500;
  }

  Future<void> init() async {
    if (!_isSupported) {
      _statusMessage = 'Voice chat available on Android devices';
      return;
    }
    try {
      _hasPermission =
          await _channel.invokeMethod<bool>('hasPermission') ?? false;
      _statusMessage = _hasPermission ? null : 'Tap mic to enable voice chat';
    } on MissingPluginException {
      _isSupported = false;
      _statusMessage = 'Voice hardware unavailable';
    } catch (_) {
      _statusMessage = 'Voice chat ready';
    }
    notifyListeners();
  }

  Future<bool> ensurePermission() async {
    if (!_isSupported) return false;
    try {
      final already =
          await _channel.invokeMethod<bool>('hasPermission') ?? false;
      if (already) {
        _hasPermission = true;
        _statusMessage = null;
        notifyListeners();
        return true;
      }
      final granted =
          await _channel.invokeMethod<bool>('requestPermission') ?? false;
      _hasPermission = granted;
      _statusMessage =
          granted ? null : 'Microphone permission denied — text chat still works!';
      notifyListeners();
      return granted;
    } catch (_) {
      _statusMessage = 'Could not request microphone permission';
      notifyListeners();
      return false;
    }
  }

  Future<void> startSession() async {
    if (!_isSupported || _isActive) return;
    final ok = await ensurePermission();
    if (!ok) return;

    try {
      await _channel.invokeMethod<bool>('start', {'speakerOn': _speakerOn});
      _captureSub = _captureChannel.receiveBroadcastStream().listen(
        _handleCapturedPcm,
        onError: (_) {},
      );
      _isActive = true;
      _statusMessage = null;
      _startDecayTimer();
    } catch (_) {
      _statusMessage = 'Could not start voice engine';
    }
    notifyListeners();
  }

  Future<void> stopSession() async {
    _decayTimer?.cancel();
    _decayTimer = null;
    await _captureSub?.cancel();
    _captureSub = null;
    _localLevel = 0;
    _pttPressed = false;
    _lastSpokeAt.clear();
    _peerLevels.clear();

    if (_isSupported && _isActive) {
      try {
        await _channel.invokeMethod<void>('stop');
      } catch (_) {}
    }
    _isActive = false;
    notifyListeners();
  }

  void setTalkMode(TalkMode mode) {
    _talkMode = mode;
    if (mode == TalkMode.openMic) {
      _pttPressed = false;
    }
    notifyListeners();
  }

  Future<void> toggleMute() async {
    if (!_isActive && _isMuted) {
      await startSession();
    }
    _isMuted = !_isMuted;
    if (_isMuted) {
      _localLevel = 0;
      _pttPressed = false;
    }
    notifyListeners();
  }

  Future<void> setPttPressed(bool pressed) async {
    if (pressed && !_isActive) {
      await startSession();
    }
    if (pressed && _isMuted) {
      _isMuted = false;
    }
    _pttPressed = pressed;
    if (!pressed) _localLevel = 0;
    notifyListeners();
  }

  void toggleDeafen() {
    _isDeafened = !_isDeafened;
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    _speakerOn = !_speakerOn;
    if (_isSupported && _isActive) {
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

    // Noise gate in Open Mic mode saves bandwidth & suppresses silence hiss.
    if (_talkMode == TalkMode.openMic && level < 0.065) {
      if ((prevLevel - level).abs() > 0.05) notifyListeners();
      return;
    }

    final encoded = ImaAdpcmCodec.encode(event);
    if (encoded.isNotEmpty) {
      onEncodedFrame?.call(base64Encode(encoded), level);
    }
    if ((prevLevel - level).abs() > 0.04) notifyListeners();
  }

  /// Plays an incoming peer's ADPCM audio frame and updates their speaking indicator.
  Future<void> playRemoteFrame({
    required String peerId,
    required String base64Adpcm,
    required double level,
  }) async {
    if (level > 0.05) {
      _lastSpokeAt[peerId] = DateTime.now();
      _peerLevels[peerId] = level;
      notifyListeners();
    }
    if (_isDeafened || !_isSupported) return;
    try {
      if (!_isActive) {
        // Start playback-only lazily if user hasn't touched mic yet.
        await _channel.invokeMethod<void>('startPlaybackOnly', {
          'speakerOn': _speakerOn,
        });
        _startDecayTimer();
      }
      final adpcmBytes = base64Decode(base64Adpcm);
      final pcmBytes = ImaAdpcmCodec.decode(adpcmBytes);
      if (pcmBytes.isNotEmpty) {
        await _channel.invokeMethod<void>('playPcm', {'bytes': pcmBytes});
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
        if (now.difference(ts).inMilliseconds >= 500) {
          staleKeys.add(peerId);
        }
      });
      for (final k in staleKeys) {
        _lastSpokeAt.remove(k);
        _peerLevels.remove(k);
        changed = true;
      }
      if (changed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _decayTimer?.cancel();
    _captureSub?.cancel();
    super.dispose();
  }
}
