import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:loona/subtitle_sync.dart';

const _rate = 8000;
const _bursts = [
  (1.0, 2.0),
  (4.0, 5.0),
  (8.0, 9.0),
  (12.0, 13.0),
  (16.0, 17.0),
  (20.0, 21.0),
];

/// 24 seconds of mono audio: speech bursts on a quiet background.
Float32List _speechAudio() {
  final samples = Float32List(24 * _rate);
  samples.fillRange(0, samples.length, 0.0005);
  for (final (start, end) in _bursts) {
    for (var i = (start * _rate).round();
        i < math.min(samples.length, (end * _rate).round());
        i++) {
      samples[i] = 0.35 * math.sin(2 * math.pi * 300 * i / _rate);
    }
  }
  return samples;
}

Uint8List _wav16(Float32List samples, int rate) {
  final data = ByteData(44 + samples.length * 2);
  void fourCC(int offset, String value) {
    for (var i = 0; i < 4; i++) {
      data.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  fourCC(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  fourCC(8, 'WAVE');
  fourCC(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  fourCC(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(
      44 + i * 2,
      (samples[i].clamp(-1.0, 1.0) * 32767).round(),
      Endian.little,
    );
  }
  return data.buffer.asUint8List();
}

void main() {
  test('decodeWav reads 16-bit PCM as mono samples', () {
    final input = Float32List.fromList(List.filled(800, 0.25));
    final wav = decodeWav(_wav16(input, _rate));
    expect(wav, isNotNull);
    expect(wav!.sampleRate, _rate);
    expect(wav.samples.length, 800);
    expect(wav.samples[400], closeTo(0.25, 0.001));
    expect(decodeWav(Uint8List(10)), isNull);
    expect(decodeWav(Uint8List(100)), isNull);
  });

  test('speech frames find voice over background', () {
    final levels = frameLevels(_speechAudio(), _rate);
    final speech = speechFrames(levels);
    expect(speech.length, 24 / syncFrameDuration);
    bool frame(double seconds) => speech[(seconds / syncFrameDuration).round()];
    expect(frame(1.5), isTrue);
    expect(frame(3.0), isFalse);
    expect(frame(12.5), isTrue);
    expect(frame(23.0), isFalse);
  });

  test('offset moves late subtitles back', () {
    final speech = speechFrames(frameLevels(_speechAudio(), _rate));
    final late = _bursts.map((burst) => burst.$1 + 0.8).toList();
    final result = subtitleOffset(late, speech);
    expect(result, isNotNull);
    expect(result!.offset, closeTo(-0.8, 0.06));
    expect(result.score, greaterThan(0.8));
  });

  test('aligned subtitles stay put', () {
    final speech = speechFrames(frameLevels(_speechAudio(), _rate));
    final result = subtitleOffset(
      _bursts.map((burst) => burst.$1).toList(),
      speech,
    );
    expect(result, isNotNull);
    expect(result!.offset, closeTo(0, 0.05));
  });

  test('too few cues give no answer', () {
    final speech = List<bool>.filled(200, true);
    expect(subtitleOffset([1, 2], speech), isNull);
    expect(subtitleOffset([1, 2, 3, 4], const []), isNull);
    final silent = speechFrames(List<double>.filled(40, -60));
    expect(silent.contains(true), isFalse);
    expect(subtitleOffset([1, 2, 3, 4], List<bool>.filled(200, false)), isNull);
  });
}
