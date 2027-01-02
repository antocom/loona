import 'dart:convert';

/// Ticks per second used by Emby timestamps.
const int embyTicksPerSecond = 10000000;

/// Chapters supplied by Emby, used for the timeline markers and smart skip.
class MediaChapter {
  final Duration start, end;
  final String name, markerType;
  const MediaChapter({
    required this.start,
    required this.end,
    required this.name,
    this.markerType = '',
  });

  ChapterKind get kind => chapterKind(name: name, markerType: markerType);
  Duration get length => end - start;
}

enum ChapterKind { intro, recap, credits, chapter }

ChapterKind chapterKind({required String name, String markerType = ''}) {
  final marker = markerType.trim().toLowerCase();
  if (marker == 'intro') return ChapterKind.intro;
  if (marker == 'recap') return ChapterKind.recap;
  if (marker == 'credits' || marker == 'outro') return ChapterKind.credits;
  final value = name.trim().toLowerCase();
  if (value.isEmpty) return ChapterKind.chapter;
  if (RegExp(
    r'\b(recap|riepilogo|riassunto|previously|anteprima)\b',
  ).hasMatch(value)) {
    return ChapterKind.recap;
  }
  if (RegExp(
    r'\b(intro|opening|sigla|tema|theme|titoli di testa)\b',
  ).hasMatch(value)) {
    return ChapterKind.intro;
  }
  if (RegExp(
    r'\b(credits|outro|ending|closing|titoli di coda)\b',
  ).hasMatch(value)) {
    return ChapterKind.credits;
  }
  return ChapterKind.chapter;
}

/// Reads Emby `Chapters` entries. The last chapter ends at [duration] when known.
List<MediaChapter> parseChapters(dynamic raw, {Duration? duration}) {
  final entries = raw is List ? raw : const [];
  final rows = <({Duration start, String name, String marker})>[];
  for (final entry in entries) {
    if (entry is! Map) continue;
    final ticks = (entry['StartPositionTicks'] as num?)?.toInt() ?? 0;
    rows.add((
      start: Duration(microseconds: (ticks / 10).round()),
      name: entry['Name']?.toString() ?? '',
      marker: entry['MarkerType']?.toString() ?? '',
    ));
  }
  rows.sort((a, b) => a.start.compareTo(b.start));
  final result = <MediaChapter>[];
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    Duration end;
    if (i + 1 < rows.length) {
      end = rows[i + 1].start;
    } else if (duration != null && duration > row.start) {
      end = duration;
    } else {
      end = row.start;
    }
    if (end <= row.start) continue;
    result.add(
      MediaChapter(
        start: row.start,
        end: end,
        name: row.name,
        markerType: row.marker,
      ),
    );
  }
  return result;
}

MediaChapter? chapterAt(Duration position, List<MediaChapter> chapters) {
  for (final chapter in chapters) {
    if (position >= chapter.start && position < chapter.end) return chapter;
  }
  return null;
}

class ChapterAction {
  final MediaChapter chapter;
  final Duration target;
  final String label;
  final bool canAutoSkip;
  const ChapterAction({
    required this.chapter,
    required this.target,
    required this.label,
    required this.canAutoSkip,
  });
}

/// Tells what the smart skip can do at [position].
/// A chapter after the credits means a post-credit scene exists: in that case
/// Loona offers to jump to it instead of skipping the credits automatically.
ChapterAction? chapterActionAt(
  Duration position,
  List<MediaChapter> chapters, {
  bool autoSkip = true,
}) {
  final chapter = chapterAt(position, chapters);
  if (chapter == null || chapter.end <= chapter.start) return null;
  final kind = chapter.kind;
  if (kind == ChapterKind.chapter) return null;
  final remaining = chapter.end - position;
  if (remaining <= const Duration(seconds: 1)) return null;
  if (kind == ChapterKind.credits) {
    final later =
        chapters.where((entry) => entry.start > chapter.start).toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    if (later.isNotEmpty) {
      return ChapterAction(
        chapter: chapter,
        target: later.first.start,
        label: 'Vai alla scena dopo i titoli',
        canAutoSkip: false,
      );
    }
    return ChapterAction(
      chapter: chapter,
      target: chapter.end,
      label: 'Salta titoli di coda',
      canAutoSkip: autoSkip,
    );
  }
  // A normal intro or recap is short. Avoid skipping a long chapter with a
  // similar name, for example a full episode called "Opening".
  if (chapter.length > const Duration(minutes: 6)) return null;
  return ChapterAction(
    chapter: chapter,
    target: chapter.end,
    label: kind == ChapterKind.intro ? 'Salta sigla' : 'Salta riepilogo',
    canAutoSkip: autoSkip,
  );
}

class SubtitleCue {
  final double start, end;
  final String text;
  const SubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });
}

double? _cueSeconds(String value) {
  final parts = value.trim().replaceAll(',', '.').split(':');
  if (parts.length < 2 || parts.length > 3) return null;
  final last = double.tryParse(parts.last);
  final minutes = double.tryParse(parts[parts.length - 2]);
  final hours = parts.length == 3 ? double.tryParse(parts.first) : 0.0;
  if (last == null || minutes == null || hours == null) return null;
  return hours * 3600 + minutes * 60 + last;
}

/// Decodes subtitle bytes from a server. Emby sends UTF-8 without a charset
/// header; the http package would otherwise read it as Latin-1 and show
/// accented letters as "Ã¨" and similar. Latin-1 and UTF-16 files are also
/// accepted, and text that was already decoded twice is repaired.
String decodeSubtitleBytes(List<int> bytes) {
  var text = _decodeSubtitleRaw(bytes);
  for (var round = 0; round < 3; round++) {
    if (!text.contains('Ã') && !text.contains('Â') && !text.contains('â€')) {
      break;
    }
    if (text.codeUnits.any((unit) => unit > 255)) break;
    try {
      final fixed = utf8.decode(latin1.encode(text));
      if (fixed == text) break;
      text = fixed;
    } catch (_) {
      break;
    }
  }
  return text;
}

String _decodeSubtitleRaw(List<int> bytes) {
  if (bytes.length >= 2) {
    final big = bytes[0] == 0xFE && bytes[1] == 0xFF;
    final little = bytes[0] == 0xFF && bytes[1] == 0xFE;
    if (big || little) {
      final units = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        units.add(big ? (bytes[i] << 8) | bytes[i + 1] : bytes[i] | (bytes[i + 1] << 8));
      }
      return String.fromCharCodes(units);
    }
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  try {
    return utf8.decode(bytes);
  } catch (_) {
    return latin1.decode(bytes);
  }
}

/// Parses WebVTT and SRT text into timed cues.
List<SubtitleCue> parseSubtitleCues(String input) {
  final normalized = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final cues = <SubtitleCue>[];
  for (final block in normalized.split(RegExp(r'\n{2,}'))) {
    final lines = block.split('\n');
    final arrow = lines.indexWhere((line) => line.contains('-->'));
    if (arrow < 0) continue;
    final times = lines[arrow].split('-->');
    if (times.length != 2) continue;
    final start = _cueSeconds(times[0]);
    final endToken = times[1].trim().split(RegExp(r'\s+')).first;
    final end = _cueSeconds(endToken);
    if (start == null || end == null || end <= start) continue;
    final text = lines
        .skip(arrow + 1)
        .join('\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .trim();
    if (text.isEmpty) continue;
    cues.add(SubtitleCue(start: start, end: end, text: text));
  }
  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}

class ResumeTarget {
  final double seconds;
  final bool fromCue;
  const ResumeTarget(this.seconds, {required this.fromCue});
}

/// Rewinds a resume point to the start of the sentence so the viewer gets
/// context. Without subtitle cues, it rewinds five seconds.
ResumeTarget resumeContextTarget(double resume, List<SubtitleCue> cues) {
  if (resume <= 0) return const ResumeTarget(0, fromCue: false);
  for (final cue in cues) {
    if (cue.start <= resume && resume <= cue.end + 0.5) {
      final start = cue.start < 0 ? 0.0 : cue.start;
      if (resume - start <= 30) {
        return ResumeTarget(start, fromCue: true);
      }
      break;
    }
  }
  for (final cue in cues.reversed) {
    if (cue.start <= resume && resume - cue.start <= 30) {
      return ResumeTarget(cue.start < 0 ? 0.0 : cue.start, fromCue: true);
    }
  }
  if (resume <= 20) return ResumeTarget(resume, fromCue: false);
  return ResumeTarget(resume - 5, fromCue: false);
}

/// Automatic reopen attempts after a stream error before Loona shows a
/// message. A dropped Wi-Fi connection or a stream closed by the server after
/// a long pause can need more than one try.
const int maxPlaybackRecoveryAttempts = 4;

/// Delay before reopening a stream after an error; it grows with each attempt.
Duration playbackRecoveryDelay(int attempt) {
  final safe = attempt < 1 ? 1 : attempt;
  return Duration(milliseconds: 400 + 400 * safe);
}

/// A direct stream is first reopened as it is. From the second attempt, and
/// whenever the stream already comes from a transcode, Loona asks Emby for a
/// transcode stream, which survives a dropped connection better.
bool playbackRecoveryTranscodes(String method, int attempt) =>
    method == 'Transcode' || attempt >= 2;

/// Remembered audio/subtitle languages for a series or a genre.
const String trackMemoryPrefix = 'trackMemory';

String seriesMemoryKey({required String seriesId, required String seriesName}) {
  final id = seriesId.trim();
  if (id.isNotEmpty) return '$trackMemoryPrefix:series:$id';
  final name = seriesName.trim().toLowerCase();
  return name.isEmpty ? '' : '$trackMemoryPrefix:series:name:$name';
}

String genreMemoryKey(String genre) {
  final name = genre.trim().toLowerCase();
  return name.isEmpty ? '' : '$trackMemoryPrefix:genre:$name';
}

Map<String, String> decodeTrackMemory(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    final value = jsonDecode(raw);
    if (value is! Map) return {};
    return {
      for (final entry in value.entries)
        if (entry.key is String && entry.value is String)
          entry.key as String: entry.value as String,
    };
  } catch (_) {
    return {};
  }
}

String encodeTrackMemory(
  Map<String, String> current, {
  String? audio,
  String? subtitle,
}) {
  final next = {...current};
  if (audio != null && audio.trim().isNotEmpty) next['audio'] = audio.trim();
  if (subtitle != null && subtitle.trim().isNotEmpty) {
    next['subtitle'] = subtitle.trim();
  }
  return jsonEncode(next);
}
