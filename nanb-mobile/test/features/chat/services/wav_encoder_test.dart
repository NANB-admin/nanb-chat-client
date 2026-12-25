import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip.dart';
import 'package:nanb_chat/features/chat/services/wav_encoder.dart';

void main() {
  Float32List tone(int count, [double value = 0.5]) =>
      Float32List.fromList(List<double>.filled(count, value));

  ByteData view(Uint8List wav) => ByteData.sublistView(wav);

  test('starts with a RIFF/WAVE header', () {
    final wav = WavEncoder.encode(tone(48000), 48000);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
  });

  test('is recognised as WAV by StickerClip', () {
    final wav = WavEncoder.encode(tone(48000), 48000);
    expect(StickerClip(bytes: wav, durationMs: 1000).isWav, isTrue);
  });

  test('writes 16 kHz mono 16-bit PCM', () {
    final v = view(WavEncoder.encode(tone(48000), 48000));
    expect(v.getUint16(20, Endian.little), 1);
    expect(v.getUint16(22, Endian.little), 1);
    expect(v.getUint32(24, Endian.little), 16000);
    expect(v.getUint16(34, Endian.little), 16);
  });

  test('downsamples 48 kHz to a third as many samples', () {
    final wav = WavEncoder.encode(tone(48000), 48000);
    expect(view(wav).getUint32(40, Endian.little), 16000 * 2);
    expect(wav.length, 44 + 16000 * 2);
  });

  test('keeps the RIFF length consistent with the data', () {
    final wav = WavEncoder.encode(tone(9000), 44100);
    expect(view(wav).getUint32(4, Endian.little), wav.length - 8);
  });

  test('scales a full-scale sample to the 16-bit maximum', () {
    final wav = WavEncoder.encode(tone(480, 1.0), 48000);
    expect(view(wav).getInt16(44, Endian.little), 32767);
  });

  test('clamps samples beyond full scale', () {
    final wav = WavEncoder.encode(tone(480, 3.0), 48000);
    expect(view(wav).getInt16(44, Endian.little), 32767);
  });

  test('writes silence as zeros', () {
    final wav = WavEncoder.encode(tone(480, 0.0), 48000);
    expect(view(wav).getInt16(44, Endian.little), 0);
  });

  test('encodes no samples as a header-only file', () {
    final wav = WavEncoder.encode(Float32List(0), 48000);
    expect(wav.length, 44);
  });

  test('averages source samples when downsampling', () {
    final alternating = Float32List.fromList(
        List<double>.generate(480, (i) => i.isEven ? 1.0 : -1.0));
    final wav = WavEncoder.encode(alternating, 48000);
    expect(view(wav).getInt16(44, Endian.little).abs(), lessThan(11000));
  });

  test('reports the duration of the recorded samples', () {
    expect(WavEncoder.durationMs(96000, 48000), 2000);
  });
}
