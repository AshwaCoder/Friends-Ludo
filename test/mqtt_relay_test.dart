import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:friends_ludo/services/mqtt_relay.dart';

void main() {
  group('MqttPacketCodec', () {
    test('encodes and decodes CONNECT packet with MQTT 3.1.1 header', () {
      final bytes = MqttPacketCodec.encodeConnect(clientId: 'fl_test_1');
      expect(bytes[0], 0x10);
      expect(bytes.length, greaterThan(12));
    });

    test('round-trips multi-byte remaining length PUBLISH packets (> 127 bytes)', () {
      final topic = 'friendsludo/v1/rooms/K7P9M2/broadcast';
      final payload = 'x' * 650; // Forces 2-byte remaining length encoding
      final encoded = MqttPacketCodec.encodePublish(
        topic: topic,
        message: payload,
      );

      final decoded = MqttPacketCodec.decodeStream(encoded);
      expect(decoded.rest, isEmpty);
      expect(decoded.frames.length, 1);
      expect(decoded.frames.first.type, 3);
      expect(decoded.frames.first.topic, topic);
      expect(decoded.frames.first.payload, payload);
    });

    test('handles split and concatenated packets in stream buffer', () {
      final p1 = MqttPacketCodec.encodePublish(topic: 'a/b', message: 'hello');
      final p2 = MqttPacketCodec.encodePublish(topic: 'c/d', message: 'world!');
      final combined = Uint8List.fromList([...p1, ...p2]);

      // Feed first half across split boundary
      final splitAt = p1.length + 3;
      final first = MqttPacketCodec.decodeStream(
        Uint8List.sublistView(combined, 0, splitAt),
      );
      expect(first.frames.length, 1);
      expect(first.frames.first.payload, 'hello');
      expect(first.rest.length, 3);

      // Append remaining bytes
      final merged = Uint8List.fromList([
        ...first.rest,
        ...combined.sublist(splitAt),
      ]);
      final second = MqttPacketCodec.decodeStream(merged);
      expect(second.frames.length, 1);
      expect(second.frames.first.topic, 'c/d');
      expect(second.frames.first.payload, 'world!');
      expect(second.rest, isEmpty);
    });

    test('parses CONNACK accepted frame', () {
      final connAck = Uint8List.fromList(const [0x20, 0x02, 0x00, 0x00]);
      final decoded = MqttPacketCodec.decodeStream(connAck);
      expect(decoded.frames.length, 1);
      expect(decoded.frames.first.type, 2);
      expect(decoded.frames.first.connackCode, 0);
    });

    test('encodes SUBSCRIBE packet with multiple topics', () {
      final sub = MqttPacketCodec.encodeSubscribe(
        packetId: 7,
        topics: ['t/1', 't/2'],
      );
      expect(sub[0], 0x82);
      expect(sub[2], 0x00);
      expect(sub[3], 0x07);
    });

    test('parses SUBACK packetId accurately', () {
      final subAck = Uint8List.fromList(const [0x90, 0x04, 0x01, 0x2A, 0x00, 0x00]);
      final decoded = MqttPacketCodec.decodeStream(subAck);
      expect(decoded.frames.length, 1);
      expect(decoded.frames.first.type, 9);
      expect(decoded.frames.first.packetId, 0x012A);
    });

    test('encodes and decodes retained PUBLISH flag (0x31)', () {
      final encoded = MqttPacketCodec.encodePublish(
        topic: 'friendsludo/v1/rooms/E12345/info',
        message: '{"roomCode":"E12345"}',
        retain: true,
      );
      expect(encoded[0], 0x31);
      final decoded = MqttPacketCodec.decodeStream(encoded);
      expect(decoded.frames.length, 1);
      expect(decoded.frames.first.retained, isTrue);
      expect(decoded.frames.first.payload, '{"roomCode":"E12345"}');
    });

    test('brokerTagFor and brokersForRoomCode pin Host and Guest to same broker', () {
      expect(MqttWsTransport.brokerTagFor(MqttWsTransport.defaultBrokers[0]), 'E');
      expect(MqttWsTransport.brokerTagFor(MqttWsTransport.defaultBrokers[1]), 'H');
      expect(MqttWsTransport.brokerTagFor(MqttWsTransport.defaultBrokers[2]), 'M');

      expect(
        MqttWsTransport.brokersForRoomCode('H9K2P4').first,
        MqttWsTransport.defaultBrokers[1],
      );
      expect(
        MqttWsTransport.brokersForRoomCode('m3x7q2').first,
        MqttWsTransport.defaultBrokers[2],
      );
      expect(
        MqttWsTransport.brokersForRoomCode('E7P9M2').first,
        MqttWsTransport.defaultBrokers[0],
      );
    });
  });
}
