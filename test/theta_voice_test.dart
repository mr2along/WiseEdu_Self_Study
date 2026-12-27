import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gplx_tuhoc/services/theta_voice.dart';

const _rate = 24000;

Uint8List _wav(List<int> samples, {int bits = 16}) {
  final data = ByteData(44 + samples.length * 2);
  void text(int at, String s) =>
      s.codeUnits.asMap().forEach((i, c) => data.setUint8(at + i, c));
  text(0, 'RIFF');
  text(8, 'WAVE');
  text(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, _rate, Endian.little);
  data.setUint16(34, bits, Endian.little);
  text(36, 'data');
  // Độ dài sai như một số bộ đọc vẫn ghi.
  data.setUint32(40, 0xffffffff, Endian.little);
  for (final (i, s) in samples.indexed) {
    data.setInt16(44 + i * 2, s, Endian.little);
  }
  return data.buffer.asUint8List();
}

/// Độ lớn của tần số [hz] ở tai [ear], đo trên giây thứ hai.
double _level(Uint8List wav, int ear, double hz) {
  final data = ByteData.sublistView(wav);
  var re = 0.0, im = 0.0;
  for (var i = _rate; i < 2 * _rate; i++) {
    final v = data.getInt16(44 + i * 4 + ear * 2, Endian.little);
    re += v * math.cos(2 * math.pi * hz * i / _rate);
    im += v * math.sin(2 * math.pi * hz * i / _rate);
  }
  return math.sqrt(re * re + im * im) * 2 / _rate;
}

void main() {
  for (final hz in [120.0, 440.0, 3000.0]) {
    test('âm $hz Hz: hai tai lệch nhau đúng 6 Hz', () {
      final out = thetaVoice(
        _wav([
          for (var i = 0; i < 2 * _rate; i++)
            (10000 * math.sin(2 * math.pi * hz * i / _rate)).round(),
        ]),
      )!;
      expect(out.length, 44 + 2 * _rate * 4);
      final ears = [
        for (final ear in [0, 1])
          [
            for (final d in [-3, 0, 3]) _level(out, ear, hz + d),
          ],
      ];
      // Mỗi tai chỉ có một tần số, tai này -3 Hz và tai kia +3 Hz.
      final low = ears[0][0] > ears[0][2] ? 0 : 1;
      expect(ears[low][0], closeTo(8000, 100));
      expect(ears[1 - low][2], closeTo(8000, 100));
      expect(ears[low][1] + ears[low][2], lessThan(200));
      expect(ears[1 - low][0] + ears[1 - low][1], lessThan(200));
    });
  }

  test('file không phải WAV PCM 16 bit thì bỏ qua', () {
    expect(thetaVoice(Uint8List(100)), isNull);
    expect(thetaVoice(_wav([1, 2, 3], bits: 8)), isNull);
  });
}
