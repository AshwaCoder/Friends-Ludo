import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Minimal zero-dependency MQTT 3.1.1 packet codec for WebSocket transport.
/// Used for instant, zero-setup online room signaling, game sync, chat & voice.
class MqttPacketCodec {
  MqttPacketCodec._();

  static Uint8List encodeRemainingLength(int length) {
    final out = <int>[];
    var x = length;
    do {
      var digit = x % 128;
      x ~/= 128;
      if (x > 0) digit |= 0x80;
      out.add(digit);
    } while (x > 0);
    return Uint8List.fromList(out);
  }

  static Uint8List _encodeString(String value) {
    final bytes = utf8.encode(value);
    final out = Uint8List(2 + bytes.length);
    out[0] = (bytes.length >> 8) & 0xFF;
    out[1] = bytes.length & 0xFF;
    out.setRange(2, out.length, bytes);
    return out;
  }

  static Uint8List encodeConnect({
    required String clientId,
    int keepAliveSeconds = 30,
  }) {
    final body = BytesBuilder(copy: false)
      ..add(_encodeString('MQTT')) // Protocol Name
      ..addByte(0x04) // Protocol Level 4 (MQTT 3.1.1)
      ..addByte(0x02) // Connect Flags: Clean Session
      ..addByte((keepAliveSeconds >> 8) & 0xFF)
      ..addByte(keepAliveSeconds & 0xFF)
      ..add(_encodeString(clientId));
    final payload = body.takeBytes();
    final rem = encodeRemainingLength(payload.length);
    final frame = BytesBuilder(copy: false)
      ..addByte(0x10)
      ..add(rem)
      ..add(payload);
    return frame.takeBytes();
  }

  static Uint8List encodeSubscribe({
    required int packetId,
    required List<String> topics,
  }) {
    final body = BytesBuilder(copy: false)
      ..addByte((packetId >> 8) & 0xFF)
      ..addByte(packetId & 0xFF);
    for (final topic in topics) {
      body.add(_encodeString(topic));
      body.addByte(0x00); // QoS 0
    }
    final payload = body.takeBytes();
    final rem = encodeRemainingLength(payload.length);
    final frame = BytesBuilder(copy: false)
      ..addByte(0x82)
      ..add(rem)
      ..add(payload);
    return frame.takeBytes();
  }

  static Uint8List encodePublish({
    required String topic,
    required String message,
  }) {
    final msgBytes = utf8.encode(message);
    final body = BytesBuilder(copy: false)
      ..add(_encodeString(topic))
      ..add(msgBytes);
    final payload = body.takeBytes();
    final rem = encodeRemainingLength(payload.length);
    final frame = BytesBuilder(copy: false)
      ..addByte(0x30) // PUBLISH, QoS 0, no DUP, no RETAIN
      ..add(rem)
      ..add(payload);
    return frame.takeBytes();
  }

  static Uint8List encodePingReq() => Uint8List.fromList(const [0xC0, 0x00]);
  static Uint8List encodeDisconnect() => Uint8List.fromList(const [0xE0, 0x00]);

  /// Decodes zero or more complete MQTT packets from [buffer], returning the
  /// parsed packets and any trailing incomplete bytes.
  static ({List<MqttFrame> frames, Uint8List rest}) decodeStream(
    Uint8List buffer,
  ) {
    final frames = <MqttFrame>[];
    var offset = 0;

    while (offset < buffer.length) {
      final header = buffer[offset];
      final type = (header >> 4) & 0x0F;

      var multiplier = 1;
      var remainingLength = 0;
      var idx = offset + 1;
      var completeHeader = false;
      while (idx < buffer.length && multiplier <= 128 * 128 * 128) {
        final encodedByte = buffer[idx++];
        remainingLength += (encodedByte & 0x7F) * multiplier;
        if ((encodedByte & 0x80) == 0) {
          completeHeader = true;
          break;
        }
        multiplier *= 128;
      }

      if (!completeHeader || idx + remainingLength > buffer.length) {
        break;
      }

      final body = Uint8List.sublistView(buffer, idx, idx + remainingLength);
      frames.add(parseFrame(type, header, body));
      offset = idx + remainingLength;
    }

    final rest = offset == 0
        ? buffer
        : Uint8List.fromList(buffer.sublist(offset));
    return (frames: frames, rest: rest);
  }

  static MqttFrame parseFrame(int type, int header, Uint8List body) {
    if (type == 2 && body.length >= 2) {
      // CONNACK
      return MqttFrame(type: type, connackCode: body[1]);
    }
    if (type == 3 && body.length >= 2) {
      // PUBLISH
      final topicLen = (body[0] << 8) | body[1];
      if (2 + topicLen <= body.length) {
        final topic = utf8.decode(
          body.sublist(2, 2 + topicLen),
          allowMalformed: true,
        );
        final qos = (header >> 1) & 0x03;
        final msgStart = qos > 0 ? 4 + topicLen : 2 + topicLen;
        if (msgStart <= body.length) {
          final msg = utf8.decode(
            body.sublist(msgStart),
            allowMalformed: true,
          );
          return MqttFrame(type: type, topic: topic, payload: msg);
        }
      }
    }
    return MqttFrame(type: type);
  }
}

class MqttFrame {
  final int type;
  final int? connackCode;
  final String? topic;
  final String? payload;

  const MqttFrame({
    required this.type,
    this.connackCode,
    this.topic,
    this.payload,
  });
}

/// Lightweight MQTT-over-WebSocket transport with automatic public broker fallback.
class MqttWsTransport {
  static const List<String> defaultBrokers = [
    'wss://broker.emqx.io:8084/mqtt',
    'wss://broker.hivemq.com:8884/mqtt',
    'wss://test.mosquitto.org:8081',
  ];

  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;
  Uint8List _rxBuffer = Uint8List(0);
  int _nextPacketId = 1;
  bool _connected = false;
  String? activeBroker;

  void Function(String topic, String payload)? onMessage;
  void Function(bool connected)? onConnectionChanged;
  void Function(String message)? onError;

  bool get isConnected => _connected;

  Future<void> connect({
    required String clientId,
    List<String>? brokers,
    Duration timeoutPerBroker = const Duration(seconds: 6),
  }) async {
    await disconnect();
    final candidates = brokers ?? defaultBrokers;
    Object? lastErr;

    for (final url in candidates) {
      try {
        final ws = await WebSocket.connect(
          url,
          protocols: const ['mqtt'],
        ).timeout(timeoutPerBroker);

        final connAck = Completer<int>();
        _socket = ws;
        _rxBuffer = Uint8List(0);

        _sub = ws.listen(
          (dynamic data) {
            Uint8List chunk;
            if (data is Uint8List) {
              chunk = data;
            } else if (data is List<int>) {
              chunk = Uint8List.fromList(data);
            } else {
              return;
            }

            final combined = Uint8List(_rxBuffer.length + chunk.length);
            combined.setRange(0, _rxBuffer.length, _rxBuffer);
            combined.setRange(_rxBuffer.length, combined.length, chunk);
            final decoded = MqttPacketCodec.decodeStream(combined);
            _rxBuffer = decoded.rest;

            for (final frame in decoded.frames) {
              if (frame.type == 2 && !connAck.isCompleted) {
                connAck.complete(frame.connackCode ?? -1);
              } else if (frame.type == 3 &&
                  frame.topic != null &&
                  frame.payload != null) {
                onMessage?.call(frame.topic!, frame.payload!);
              }
            }
          },
          onDone: () {
            if (!connAck.isCompleted) {
              connAck.completeError(StateError('Broker closed connection'));
            }
            if (_connected) {
              _connected = false;
              _pingTimer?.cancel();
              onConnectionChanged?.call(false);
            }
          },
          onError: (Object err) {
            if (!connAck.isCompleted) connAck.completeError(err);
            if (_connected) {
              _connected = false;
              _pingTimer?.cancel();
              onConnectionChanged?.call(false);
              onError?.call('Connection lost: $err');
            }
          },
        );

        ws.add(MqttPacketCodec.encodeConnect(clientId: clientId));
        final code = await connAck.future.timeout(timeoutPerBroker);
        if (code != 0) {
          throw StateError('MQTT broker rejected connect (code $code)');
        }

        activeBroker = url;
        _connected = true;
        onConnectionChanged?.call(true);

        _pingTimer?.cancel();
        _pingTimer = Timer.periodic(const Duration(seconds: 20), (_) {
          _sendRaw(MqttPacketCodec.encodePingReq());
        });
        return;
      } catch (e) {
        lastErr = e;
        await disconnect(silent: true);
      }
    }

    throw StateError('Could not connect to any online relay broker ($lastErr)');
  }

  void subscribe(List<String> topics) {
    if (!_connected || topics.isEmpty) return;
    final id = _nextPacketId++;
    if (_nextPacketId > 65500) _nextPacketId = 1;
    _sendRaw(MqttPacketCodec.encodeSubscribe(packetId: id, topics: topics));
  }

  void publish(String topic, String payload) {
    if (!_connected) return;
    _sendRaw(MqttPacketCodec.encodePublish(topic: topic, message: payload));
  }

  void _sendRaw(Uint8List bytes) {
    try {
      if (_socket != null && _socket!.readyState == WebSocket.open) {
        _socket!.add(bytes);
      }
    } catch (_) {}
  }

  Future<void> disconnect({bool silent = false}) async {
    _pingTimer?.cancel();
    _pingTimer = null;
    if (_socket != null && _socket!.readyState == WebSocket.open) {
      try {
        _socket!.add(MqttPacketCodec.encodeDisconnect());
      } catch (_) {}
    }
    await _sub?.cancel();
    _sub = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
    _rxBuffer = Uint8List(0);
    final wasConnected = _connected;
    _connected = false;
    activeBroker = null;
    if (!silent && wasConnected) {
      onConnectionChanged?.call(false);
    }
  }
}
