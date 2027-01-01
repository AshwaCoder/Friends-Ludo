import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:friends_ludo/audio/ima_adpcm.dart';

void main() {
  test('IMA-ADPCM achieves ~4:1 compression and accurate sine wave round-trip', () {
    const sampleCount = 320; // 20ms at 16kHz
    final pcm = Uint8List(sampleCount * 2);
    final bd = ByteData.sublistView(pcm);
    for (var i = 0; i < sampleCount; i++) {
      final v = (sin(2 * pi * 440 * i / 16000) * 14000).round();
      bd.setInt16(i * 2, v, Endian.little);
    }

    final encoded = ImaAdpcmCodec.encode(pcm);
    expect(encoded.length, lessThan(pcm.length ~/ 3));

    final decoded = ImaAdpcmCodec.decode(encoded);
    expect(decoded.length, pcm.length);

    final outBd = ByteData.sublistView(decoded);
    var totalError = 0.0;
    for (var i = 0; i < sampleCount; i++) {
      final orig = bd.getInt16(i * 2, Endian.little);
      final rec = outBd.getInt16(i * 2, Endian.little);
      totalError += (orig - rec).abs();
    }
    final avgError = totalError / sampleCount;
    expect(avgError, lessThan(900));
  });

  test('rmsLevel reports near zero for silence and positive for tone', () {
    final silence = Uint8List(640);
    expect(ImaAdpcmCodec.rmsLevel(silence), 0.0);

    final tone = Uint8List(640);
    final bd = ByteData.sublistView(tone);
    for (var i = 0; i < 320; i++) {
      bd.setInt16(i * 2, (sin(2 * pi * i / 16) * 12000).round(), Endian.little);
    }
    expect(ImaAdpcmCodec.rmsLevel(tone), greaterThan(0.5));
  });
}
