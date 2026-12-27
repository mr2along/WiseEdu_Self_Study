import 'dart:math' as math;
import 'dart:typed_data';

/// Độ lệch tần số giữa hai tai.
const thetaHz = 6.0;

/// Nhận file WAV giọng đọc, trả về bản stereo có tai trái thấp hơn và tai phải
/// cao hơn giọng gốc [thetaHz]/2, nên hai tai lệch nhau đúng [thetaHz].
///
/// Âm 6 Hz thật thì tai người không nghe được, vì vậy phải dùng độ lệch này.
/// Trả về null nếu file không phải PCM 16 bit.
Uint8List? thetaVoice(Uint8List wav) {
  final input = ByteData.sublistView(wav);
  String tag(int at) => String.fromCharCodes(wav, at, at + 4);
  if (wav.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') return null;

  int channels = 0, rate = 0, start = -1, end = 0;
  for (var at = 12; at + 8 <= wav.length;) {
    final size = input.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (tag(at) == 'fmt ' && body + 16 <= wav.length) {
      if (input.getUint16(body, Endian.little) != 1 ||
          input.getUint16(body + 14, Endian.little) != 16) {
        return null;
      }
      channels = input.getUint16(body + 2, Endian.little);
      rate = input.getUint32(body + 4, Endian.little);
    } else if (tag(at) == 'data') {
      start = body;
      // Có bộ đọc ghi sai độ dài, nên không tin quá cuối file.
      end = math.min(body + size, wav.length);
      break;
    }
    at = body + size + (size & 1);
  }
  if (start < 0 || channels == 0 || rate == 0) return null;

  final frames = (end - start) ~/ (2 * channels);
  final out = ByteData(44 + frames * 4);
  void text(int at, String value) {
    for (var i = 0; i < 4; i++) {
      out.setUint8(at + i, value.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  out.setUint32(4, 36 + frames * 4, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  out.setUint32(16, 16, Endian.little);
  out.setUint16(20, 1, Endian.little);
  out.setUint16(22, 2, Endian.little);
  out.setUint32(24, rate, Endian.little);
  out.setUint32(28, rate * 4, Endian.little);
  out.setUint16(32, 4, Endian.little);
  out.setUint16(34, 16, Endian.little);
  text(36, 'data');
  out.setUint32(40, frames * 4, Endian.little);

  // Hai chuỗi lọc cho ra hai bản của giọng lệch pha nhau 90 độ; xoay cặp này
  // theo thời gian sẽ dời mọi tần số đi cùng một lượng.
  final real = _AllPass(const [
    0.6923878,
    0.9360654322959,
    0.9882295226860,
    0.9987488452737,
  ]);
  final imaginary = _AllPass(const [
    0.4021921162426,
    0.8561710882420,
    0.9722909545651,
    0.9952884791278,
  ]);
  final step = math.pi * thetaHz / rate;
  var delayed = 0.0;
  for (var i = 0; i < frames; i++) {
    var x = 0.0;
    for (var c = 0; c < channels; c++) {
      x += input.getInt16(start + (i * channels + c) * 2, Endian.little);
    }
    x /= channels;
    final re = delayed;
    delayed = real.next(x);
    final im = imaginary.next(x);
    final a = re * math.cos(step * i), b = im * math.sin(step * i);
    // Lọc pha có thể làm đỉnh sóng cao hơn bản gốc, nên giảm nhẹ để không vỡ.
    int sample(double v) => (v * 0.8).round().clamp(-32768, 32767);
    out.setInt16(44 + i * 4, sample(a - b), Endian.little);
    out.setInt16(46 + i * 4, sample(a + b), Endian.little);
  }
  return out.buffer.asUint8List();
}

class _AllPass {
  _AllPass(List<double> poles) : _gains = [for (final p in poles) p * p];

  final List<double> _gains;
  late final _x1 = Float64List(_gains.length), _x2 = Float64List(_gains.length);
  late final _y1 = Float64List(_gains.length), _y2 = Float64List(_gains.length);

  double next(double x) {
    for (var k = 0; k < _gains.length; k++) {
      final y = _gains[k] * (x + _y2[k]) - _x2[k];
      _x2[k] = _x1[k];
      _x1[k] = x;
      _y2[k] = _y1[k];
      _y1[k] = y;
      x = y;
    }
    return x;
  }
}
