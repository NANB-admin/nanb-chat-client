import 'dart:typed_data';

/// Writes microphone samples out as a 16-bit mono WAV file, which phones and
/// every browser play. The browser can't record AAC reliably, and a WAV of a
/// few seconds at 16 kHz is small enough (about 32 KB a second).
class WavEncoder {
  const WavEncoder._();

  /// Sample rate of the WAV written: plenty for speech.
  static const targetRate = 16000;

  /// [samples] (each -1..1, recorded at [sourceRate] Hz) as a WAV file at
  /// [targetRate]. Averaging each run of source samples that maps onto one
  /// output sample acts as the low-pass filter the downsampling needs.
  static Uint8List encode(Float32List samples, int sourceRate) {
    final pcm = _toPcm16(samples, sourceRate);
    final dataLength = pcm.length * 2;
    final out = ByteData(44 + dataLength);
    void tag(int at, String text) {
      for (var i = 0; i < text.length; i++) {
        out.setUint8(at + i, text.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    out.setUint32(4, 36 + dataLength, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    out.setUint32(16, 16, Endian.little); // fmt chunk size
    out.setUint16(20, 1, Endian.little); // PCM
    out.setUint16(22, 1, Endian.little); // mono
    out.setUint32(24, targetRate, Endian.little);
    out.setUint32(28, targetRate * 2, Endian.little); // byte rate
    out.setUint16(32, 2, Endian.little); // block align
    out.setUint16(34, 16, Endian.little); // bits per sample
    tag(36, 'data');
    out.setUint32(40, dataLength, Endian.little);
    for (var i = 0; i < pcm.length; i++) {
      out.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return out.buffer.asUint8List();
  }

  /// How long [samples] recorded at [sourceRate] Hz play for.
  static int durationMs(int sampleCount, int sourceRate) =>
      (sampleCount * 1000 / sourceRate).round();

  static List<int> _toPcm16(Float32List samples, int sourceRate) {
    final outLength = (samples.length * targetRate / sourceRate).floor();
    final ratio = sourceRate / targetRate;
    final pcm = List<int>.filled(outLength, 0);
    for (var i = 0; i < outLength; i++) {
      final from = (i * ratio).floor();
      final to = ((i + 1) * ratio).floor().clamp(from + 1, samples.length);
      var sum = 0.0;
      for (var j = from; j < to; j++) {
        sum += samples[j];
      }
      final v = (sum / (to - from)).clamp(-1.0, 1.0);
      pcm[i] = (v * 32767).round();
    }
    return pcm;
  }
}
