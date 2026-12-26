import 'dart:math' as math;
import 'dart:typed_data';

/// Automatic subtitle alignment. Loona measures where speech starts in the
/// audio and finds the offset that lines the subtitle cues up with it.
/// The values mirror the macOS client.
const double syncFrameDuration = 0.05;
const double syncLimit = 10;
const int syncSampleRate = 8000;

class SubtitleOffset {
  /// Seconds to ADD to every subtitle cue. Positive delays the subtitles.
  final double offset;
  final double score;
  const SubtitleOffset(this.offset, this.score);
}

class DecodedAudio {
  final Float32List samples;
  final int sampleRate;
  const DecodedAudio(this.samples, this.sampleRate);
}

String _fourCC(Uint8List bytes, int start) =>
    String.fromCharCodes(bytes.sublist(start, start + 4));

/// Reads a WAV file (8/16/32-bit PCM or 32-bit float) into mono float samples.
DecodedAudio? decodeWav(Uint8List bytes) {
  if (bytes.length < 44) return null;
  if (_fourCC(bytes, 0) != 'RIFF' || _fourCC(bytes, 8) != 'WAVE') return null;
  final data = ByteData.sublistView(bytes);
  var tag = 0, channels = 0, rate = 0, bits = 0;
  var dataOffset = -1, dataLength = 0;
  var pos = 12;
  while (pos + 8 <= bytes.length) {
    final id = _fourCC(bytes, pos);
    final size = data.getUint32(pos + 4, Endian.little);
    final start = pos + 8;
    if (id == 'fmt ' && start + 16 <= bytes.length) {
      tag = data.getUint16(start, Endian.little);
      channels = data.getUint16(start + 2, Endian.little);
      rate = data.getUint32(start + 4, Endian.little);
      bits = data.getUint16(start + 14, Endian.little);
      if (tag == 0xfffe && start + 26 <= bytes.length) {
        tag = data.getUint16(start + 24, Endian.little);
      }
    } else if (id == 'data') {
      dataOffset = start;
      dataLength = size;
      break;
    }
    pos = start + size + (size.isOdd ? 1 : 0);
  }
  if (dataOffset < 0 || channels <= 0 || channels > 8 || bits <= 0) return null;
  final available = bytes.length - dataOffset;
  final length = dataLength > 0 && dataLength <= available
      ? dataLength
      : available;
  final bytesPerSample = bits ~/ 8;
  final frames = length ~/ (bytesPerSample * channels);
  if (frames <= 0) return null;
  final mono = Float32List(frames);
  var offset = dataOffset;
  for (var i = 0; i < frames; i++) {
    var sum = 0.0;
    for (var c = 0; c < channels; c++) {
      double value;
      if (tag == 3 && bits == 32) {
        value = data.getFloat32(offset, Endian.little);
      } else if (bits == 16) {
        value = data.getInt16(offset, Endian.little) / 32768;
      } else if (bits == 32) {
        value = data.getInt32(offset, Endian.little) / 2147483648;
      } else if (bits == 8) {
        value = (data.getUint8(offset) - 128) / 128;
      } else {
        return null;
      }
      sum += value;
      offset += bytesPerSample;
    }
    mono[i] = sum / channels;
  }
  return DecodedAudio(mono, rate);
}

/// Loudness in dB for every [frameDuration] slice of mono samples.
List<double> frameLevels(
  Float32List samples,
  int sampleRate, {
  double frameDuration = syncFrameDuration,
}) {
  final size = math.max(1, (math.max(1, sampleRate) * frameDuration).round());
  final levels = <double>[];
  var index = 0;
  while (index < samples.length) {
    final end = math.min(samples.length, index + size);
    var sum = 0.0;
    for (var i = index; i < end; i++) {
      sum += samples[i] * samples[i];
    }
    levels.add(
      10 * math.log(math.max(sum / math.max(1, end - index), 1e-10)) / math.ln10,
    );
    index = end;
  }
  return levels;
}

/// Marks frames that probably contain speech, using the quietest and the
/// loudest parts of the analysed audio as reference.
List<bool> speechFrames(List<double> levels) {
  if (levels.length < 10) return List<bool>.filled(levels.length, false);
  final sorted = [...levels]..sort();
  double percentile(double fraction) => sorted[math.min(
        sorted.length - 1,
        math.max(0, ((sorted.length - 1) * fraction).floor()),
      )];
  final floor = percentile(0.2);
  final peak = percentile(0.95);
  if (peak - floor < 8) return List<bool>.filled(levels.length, false);
  final threshold = floor + (peak - floor) * 0.35;
  return levels.map((level) => level >= threshold).toList();
}

/// Offset to add to every subtitle cue. Each cue start is compared with the
/// nearest speech onset and the offset with the highest total match wins.
/// Returns null when the cue starts do not give a clear match.
SubtitleOffset? subtitleOffset(
  List<double> cueStarts,
  List<bool> speech, {
  double frameDuration = syncFrameDuration,
  double limit = syncLimit,
}) {
  if (cueStarts.length < 4 || speech.isEmpty || frameDuration <= 0 || limit <= 0) {
    return null;
  }
  final onsets = <double>[];
  for (var i = 0; i < speech.length; i++) {
    if (speech[i] && (i == 0 || !speech[i - 1])) {
      onsets.add(i * frameDuration);
    }
  }
  if (onsets.isEmpty) return null;
  final audioLength = speech.length * frameDuration;
  final maxFrames = math.max(1, (limit / frameDuration).round());
  final starts = cueStarts
      .where((start) => start >= 0 && start <= audioLength + maxFrames * frameDuration)
      .toList();
  if (starts.length < 4) return null;
  const window = 0.6;
  double match(double start, double offset) {
    final target = start + offset;
    var low = 0, high = onsets.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (onsets[mid] < target) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    var distance = double.infinity;
    if (low < onsets.length) distance = (onsets[low] - target).abs();
    if (low > 0) distance = math.min(distance, (onsets[low - 1] - target).abs());
    return math.max(0.0, 1 - distance / window);
  }

  // Test the smallest moves first so an already aligned subtitle stays put.
  final frames = <int>[];
  for (var step = 0; step <= maxFrames; step++) {
    if (step > 0) frames.add(-step);
    frames.add(step);
  }
  final results = <({double offset, double score})>[];
  for (final frameOffset in frames) {
    final offset = frameOffset * frameDuration;
    var total = 0.0;
    for (final start in starts) {
      total += match(start, offset);
    }
    results.add((offset: offset, score: total / starts.length));
  }
  var best = 0.0;
  for (final result in results) {
    if (result.score > best) best = result.score;
  }
  if (best < 0.35) return null;
  final tolerance = math.max(0.005, best * 0.01);
  final choice = results.firstWhere(
    (result) => result.score >= best - tolerance,
    orElse: () => results.first,
  );
  return SubtitleOffset(choice.offset, choice.score);
}
