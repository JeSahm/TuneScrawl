import 'dart:io';
import 'dart:typed_data';

/// Mono samples and sample rate from a PCM (16/24/32-bit) or 32-bit float
/// WAV file. Stereo is mixed down.
({Float32List samples, double sampleRate}) readWav(File file) {
  final b = ByteData.sublistView(file.readAsBytesSync());
  String tag(int at) => String.fromCharCodes(b.buffer.asUint8List(b.offsetInBytes + at, 4));
  if (tag(0) != 'RIFF' || tag(8) != 'WAVE') throw FormatException('Not a WAV file', file.path);

  int? format, channels, rate, bits;
  var at = 12;
  while (at + 8 <= b.lengthInBytes) {
    final id = tag(at), size = b.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (id == 'fmt ') {
      format = b.getUint16(body, Endian.little);
      channels = b.getUint16(body + 2, Endian.little);
      rate = b.getUint32(body + 4, Endian.little);
      bits = b.getUint16(body + 14, Endian.little);
    } else if (id == 'data') {
      final bytesPer = bits! ~/ 8, frame = bytesPer * channels!;
      final count = size ~/ frame;
      final out = Float32List(count);
      for (var i = 0; i < count; i++) {
        var sum = 0.0;
        for (var c = 0; c < channels; c++) {
          final p = body + i * frame + c * bytesPer;
          sum += switch ((format, bits)) {
            (3, 32) => b.getFloat32(p, Endian.little),
            (_, 16) => b.getInt16(p, Endian.little) / 32768,
            (_, 24) => ((b.getUint8(p) | b.getUint8(p + 1) << 8 | b.getInt8(p + 2) << 16)) / 8388608,
            (_, 32) => b.getInt32(p, Endian.little) / 2147483648,
            _ => throw FormatException('Unsupported WAV format $format/$bits', file.path),
          };
        }
        out[i] = sum / channels;
      }
      return (samples: out, sampleRate: rate!.toDouble());
    }
    at = body + size + (size.isOdd ? 1 : 0);
  }
  throw FormatException('WAV file has no audio data', file.path);
}
