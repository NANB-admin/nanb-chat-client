import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../models/sticker_clip.dart';
import 'clip_recorder.dart';
import 'sticker_clip_codec.dart';
import 'wav_encoder.dart';

/// Browser: reads raw microphone samples through the Web Audio API and writes
/// them out as WAV. `MediaRecorder` is avoided on purpose: Chrome and Firefox
/// record WebM/Opus, which iPhones can't play, and a clip has to play on every
/// device that receives the sticker.
ClipRecorder createClipRecorder() => _WebClipRecorder();

class _WebClipRecorder implements ClipRecorder {
  final StreamController<Duration> _elapsed =
      StreamController<Duration>.broadcast();
  final List<Float32List> _chunks = [];
  int _sampleCount = 0;
  int _sampleRate = 48000;
  web.MediaStream? _stream;
  web.AudioContext? _context;
  web.ScriptProcessorNode? _processor;
  web.MediaStreamAudioSourceNode? _source;
  bool _active = false;

  @override
  Stream<Duration> get elapsed => _elapsed.stream;

  @override
  Future<void> start() async {
    if (_active) return;
    final devices = web.window.navigator.mediaDevices;
    final stream = await _openMicrophone(devices);
    final context = web.AudioContext();
    if (context.state == 'suspended') await context.resume().toDart;
    _stream = stream;
    _context = context;
    _sampleRate = context.sampleRate.round();
    _chunks.clear();
    _sampleCount = 0;
    final source = context.createMediaStreamSource(stream);
    final processor = context.createScriptProcessor(4096, 1, 1);
    processor.onaudioprocess = ((web.AudioProcessingEvent event) {
      final samples = event.inputBuffer.getChannelData(0).toDart;
      // The browser reuses the buffer, so keep a copy.
      _chunks.add(Float32List.fromList(samples));
      _sampleCount += samples.length;
      _elapsed.add(Duration(
          milliseconds: WavEncoder.durationMs(_sampleCount, _sampleRate)));
    }).toJS;
    // A script processor only runs while connected through to the output; it
    // writes no output, so nothing is heard.
    source.connect(processor);
    processor.connect(context.destination);
    _source = source;
    _processor = processor;
    _active = true;
  }

  Future<web.MediaStream> _openMicrophone(web.MediaDevices? devices) async {
    // `mediaDevices` is missing on a page that isn't https.
    if ((devices as JSObject?) == null) {
      throw StateError("Recording isn't available in this browser.");
    }
    try {
      return await devices!
          .getUserMedia(web.MediaStreamConstraints(audio: true.toJS))
          .toDart;
    } catch (e) {
      final text = e.toString();
      if (text.contains('NotAllowed') || text.contains('Permission')) {
        throw StateError('Microphone permission denied.');
      }
      throw StateError('No microphone is available.');
    }
  }

  @override
  Future<StickerClip?> stop() async {
    if (!_active) return null;
    final samples = _collect();
    final rate = _sampleRate;
    await _release();
    if (samples.isEmpty) return null;
    final ms = WavEncoder.durationMs(samples.length, rate)
        .clamp(1, StickerClipCodec.maxDurationMs);
    return StickerClip(
        bytes: WavEncoder.encode(samples, rate), durationMs: ms);
  }

  /// Everything recorded so far, as one run of samples, capped to the longest
  /// clip a sticker can carry.
  Float32List _collect() {
    final maxSamples = StickerClipCodec.maxDurationMs * _sampleRate ~/ 1000;
    final all = Float32List(_sampleCount);
    var at = 0;
    for (final chunk in _chunks) {
      all.setAll(at, chunk);
      at += chunk.length;
    }
    return all.length > maxSamples ? all.sublist(0, maxSamples) : all;
  }

  @override
  Future<void> cancel() async {
    if (!_active) return;
    await _release();
  }

  Future<void> _release() async {
    _active = false;
    _processor?.onaudioprocess = null;
    _processor?.disconnect();
    _source?.disconnect();
    final stream = _stream;
    if (stream != null) {
      for (final track in stream.getTracks().toDart) {
        track.stop();
      }
    }
    final context = _context;
    if (context != null && context.state != 'closed') {
      await context.close().toDart;
    }
    _processor = null;
    _source = null;
    _stream = null;
    _context = null;
    _chunks.clear();
    _sampleCount = 0;
  }

  @override
  Future<void> dispose() async {
    if (_active) await _release();
    await _elapsed.close();
  }
}
