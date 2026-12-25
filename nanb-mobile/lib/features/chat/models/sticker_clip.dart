/// A short voice clip attached to a sticker: the encoded audio and how long it
/// plays. The audio is AAC in an MP4 container (recorded on a phone) or 16-bit
/// WAV (recorded in a browser), which every client can play.
class StickerClip {
  const StickerClip({required this.bytes, required this.durationMs});

  final List<int> bytes;
  final int durationMs;

  /// Whether [bytes] are a WAV file (`RIFF....WAVE`) rather than MP4 audio.
  bool get isWav =>
      bytes.length >= 12 &&
      _ascii(0, 4) == 'RIFF' &&
      _ascii(8, 4) == 'WAVE';

  String get mimeType => isWav ? 'audio/wav' : 'audio/mp4';

  String get fileExtension => isWav ? 'wav' : 'm4a';

  String _ascii(int start, int length) =>
      String.fromCharCodes(bytes.sublist(start, start + length));
}
