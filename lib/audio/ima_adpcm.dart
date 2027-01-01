import 'dart:typed_data';

/// Pure-Dart IMA-ADPCM 4:1 audio codec for low-bandwidth LAN & Online voice chat.
///
/// Compresses 16-bit signed linear PCM (16 kHz mono = 256 kbps)
/// down to 4-bit ADPCM (~64 kbps, 160 bytes per 20ms frame).
class ImaAdpcmCodec {
  static const List<int> _indexTable = [
    -1, -1, -1, -1, 2, 4, 6, 8,
    -1, -1, -1, -1, 2, 4, 6, 8,
  ];

  static const List<int> _stepTable = [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17,
    19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
    50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
    130, 143, 157, 173, 190, 209, 230, 253, 279, 307,
    337, 371, 408, 449, 494, 544, 598, 658, 724, 796,
    876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066,
    2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358,
    5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899,
    15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
  ];

  /// Encodes little-endian 16-bit signed PCM bytes to a self-contained ADPCM packet.
  /// Packet header (4 bytes): predictor (int16 LE), stepIndex (uint8), sampleCountLow/odd flag.
  static Uint8List encode(Uint8List pcmBytes) {
    final sampleCount = pcmBytes.length >> 1;
    if (sampleCount == 0) return Uint8List(0);

    final bd = ByteData.sublistView(pcmBytes);
    var predictor = bd.getInt16(0, Endian.little);
    var stepIndex = 0;

    final nibbleCount = sampleCount - 1;
    final payloadLen = (nibbleCount + 1) >> 1;
    final out = Uint8List(4 + payloadLen);
    final outBd = ByteData.sublistView(out);
    outBd.setInt16(0, predictor, Endian.little);
    out[2] = stepIndex;
    out[3] = nibbleCount & 1; // 1 if odd nibble count

    var outPos = 4;
    var writeHigh = false;
    var currentByte = 0;

    for (var i = 1; i < sampleCount; i++) {
      final sample = bd.getInt16(i * 2, Endian.little);
      var diff = sample - predictor;
      var code = 0;
      if (diff < 0) {
        code = 8;
        diff = -diff;
      }

      final step = _stepTable[stepIndex];
      var delta = step >> 3;
      var tempStep = step;

      if (diff >= tempStep) {
        code |= 4;
        diff -= tempStep;
        delta += tempStep;
      }
      tempStep >>= 1;
      if (diff >= tempStep) {
        code |= 2;
        diff -= tempStep;
        delta += tempStep;
      }
      tempStep >>= 1;
      if (diff >= tempStep) {
        code |= 1;
        delta += tempStep;
      }

      if ((code & 8) != 0) {
        predictor -= delta;
      } else {
        predictor += delta;
      }
      if (predictor > 32767) predictor = 32767;
      if (predictor < -32768) predictor = -32768;

      stepIndex += _indexTable[code];
      if (stepIndex < 0) stepIndex = 0;
      if (stepIndex > 88) stepIndex = 88;

      if (!writeHigh) {
        currentByte = code & 0x0F;
        writeHigh = true;
      } else {
        currentByte |= (code & 0x0F) << 4;
        out[outPos++] = currentByte;
        writeHigh = false;
      }
    }

    if (writeHigh) {
      out[outPos++] = currentByte;
    }

    return out;
  }

  /// Decodes a self-contained ADPCM packet back to little-endian 16-bit signed PCM.
  static Uint8List decode(Uint8List adpcmBytes) {
    if (adpcmBytes.length < 4) return Uint8List(0);
    final inBd = ByteData.sublistView(adpcmBytes);
    var predictor = inBd.getInt16(0, Endian.little);
    var stepIndex = adpcmBytes[2].clamp(0, 88);
    final isOdd = adpcmBytes[3] == 1;

    final payloadBytes = adpcmBytes.length - 4;
    final nibbleCount =
        payloadBytes == 0 ? 0 : (payloadBytes * 2 - (isOdd ? 1 : 0));
    final sampleCount = 1 + nibbleCount;
    final out = Uint8List(sampleCount * 2);
    final outBd = ByteData.sublistView(out);
    outBd.setInt16(0, predictor, Endian.little);

    var sampleIdx = 1;
    for (var i = 0; i < nibbleCount; i++) {
      final byteVal = adpcmBytes[4 + (i >> 1)];
      final code = (i & 1) == 0 ? (byteVal & 0x0F) : ((byteVal >> 4) & 0x0F);

      final step = _stepTable[stepIndex];
      var delta = step >> 3;
      if ((code & 4) != 0) delta += step;
      if ((code & 2) != 0) delta += step >> 1;
      if ((code & 1) != 0) delta += step >> 2;

      if ((code & 8) != 0) {
        predictor -= delta;
      } else {
        predictor += delta;
      }
      if (predictor > 32767) predictor = 32767;
      if (predictor < -32768) predictor = -32768;

      stepIndex += _indexTable[code];
      if (stepIndex < 0) stepIndex = 0;
      if (stepIndex > 88) stepIndex = 88;

      outBd.setInt16(sampleIdx * 2, predictor, Endian.little);
      sampleIdx++;
    }

    return out;
  }

  /// Computes normalized RMS energy (0.0..1.0) of a 16-bit LE PCM frame for VAD & UI meter.
  static double rmsLevel(Uint8List pcmBytes) {
    final sampleCount = pcmBytes.length >> 1;
    if (sampleCount == 0) return 0;
    final bd = ByteData.sublistView(pcmBytes);
    var sumSq = 0.0;
    for (var i = 0; i < sampleCount; i++) {
      final s = bd.getInt16(i * 2, Endian.little) / 32768.0;
      sumSq += s * s;
    }
    final rms = _sqrt(sumSq / sampleCount);
    return (rms * 4.5).clamp(0.0, 1.0);
  }

  static double _sqrt(double x) {
    if (x <= 0) return 0;
    var r = x;
    for (var i = 0; i < 10; i++) {
      r = 0.5 * (r + x / r);
    }
    return r;
  }
}
