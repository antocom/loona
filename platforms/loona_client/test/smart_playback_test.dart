import 'package:flutter_test/flutter_test.dart';
import 'package:loona/smart_playback.dart';

void main() {
  test('Chapters are parsed from Emby ticks and keep the runtime end', () {
    final chapters = parseChapters([
      {'StartPositionTicks': 0, 'Name': 'Intro', 'MarkerType': 'Chapter'},
      {'StartPositionTicks': 900000000, 'Name': 'Chapter 1'},
      {'StartPositionTicks': 1800000000, 'Name': 'Credits'},
    ], duration: const Duration(seconds: 300));
    expect(chapters.map((c) => c.start.inSeconds), [0, 90, 180]);
    expect(chapters.map((c) => c.end.inSeconds), [90, 180, 300]);
    expect(chapters.first.kind, ChapterKind.intro);
    expect(chapters.last.kind, ChapterKind.credits);
  });

  test('Smart skip finds intro, recap and credits', () {
    final chapters = parseChapters([
      {'StartPositionTicks': 0, 'Name': 'Riepilogo'},
      {'StartPositionTicks': 300000000, 'Name': 'Episodio'},
      {'StartPositionTicks': 1200000000, 'Name': 'Sigla'},
      {'StartPositionTicks': 1500000000, 'Name': 'Storia'},
      {'StartPositionTicks': 2700000000, 'Name': 'Titoli di coda'},
    ], duration: const Duration(seconds: 330));
    final recap = chapterActionAt(const Duration(seconds: 5), chapters);
    expect(recap?.target, const Duration(seconds: 30));
    expect(recap?.label, 'Salta riepilogo');
    final intro = chapterActionAt(const Duration(seconds: 121), chapters);
    expect(intro?.target, const Duration(seconds: 150));
    expect(intro?.label, 'Salta sigla');
    final credits = chapterActionAt(const Duration(seconds: 280), chapters);
    expect(credits?.target, const Duration(seconds: 330));
    expect(credits?.canAutoSkip, isTrue);
    expect(chapterActionAt(const Duration(seconds: 60), chapters), isNull);
  });

  test('Credits with a post-credit scene are not skipped automatically', () {
    final chapters = parseChapters([
      {'StartPositionTicks': 0, 'Name': 'Film'},
      {'StartPositionTicks': 6000000000, 'Name': 'Credits'},
      {'StartPositionTicks': 6300000000, 'Name': 'Scena dopo i titoli'},
    ], duration: const Duration(seconds: 650));
    final action = chapterActionAt(const Duration(seconds: 610), chapters);
    expect(action?.label, 'Vai alla scena dopo i titoli');
    expect(action?.target, const Duration(seconds: 630));
    expect(action?.canAutoSkip, isFalse);
  });

  test('Subtitles are parsed and resume rewinds to the previous sentence', () {
    const vtt =
        'WEBVTT\n\n'
        '1\n00:01:00.000 --> 00:01:03.000\nCiao a tutti.\n\n'
        '2\n00:01:03.500 --> 00:01:07.000\nCome state?\n';
    final cues = parseSubtitleCues(vtt);
    expect(cues.length, 2);
    final target = resumeContextTarget(65, cues);
    expect(target.fromCue, isTrue);
    expect(target.seconds, 63.5);
    final fallback = resumeContextTarget(100, const []);
    expect(fallback.fromCue, isFalse);
    expect(fallback.seconds, 95);
    expect(resumeContextTarget(8, const []).seconds, 8);
  });

  test('SRT commas and resume in a gap use the cue start', () {
    const srt =
        '1\n00:00:10,000 --> 00:00:12,000\nPrima frase\n\n'
        '2\n00:00:15,000 --> 00:00:18,000\nSeconda frase\n';
    final cues = parseSubtitleCues(srt);
    expect(cues.length, 2);
    final target = resumeContextTarget(13.5, cues);
    expect(target.fromCue, isTrue);
    expect(target.seconds, 10);
  });

  test('Playback recovery retries direct streams, then transcodes', () {
    expect(playbackRecoveryTranscodes('DirectPlay', 1), isFalse);
    expect(playbackRecoveryTranscodes('DirectPlay', 2), isTrue);
    expect(playbackRecoveryTranscodes('DirectStream', 1), isFalse);
    expect(playbackRecoveryTranscodes('Transcode', 1), isTrue);
    expect(maxPlaybackRecoveryAttempts, greaterThan(1));
    expect(
      playbackRecoveryDelay(2),
      greaterThan(playbackRecoveryDelay(1)),
    );
  });

  test('Track memory keeps audio and subtitle choices per series or genre', () {
    final stored = encodeTrackMemory(const {}, audio: 'jpn', subtitle: 'ita');
    expect(decodeTrackMemory(stored), {'audio': 'jpn', 'subtitle': 'ita'});
    final updated = encodeTrackMemory(
      decodeTrackMemory(stored),
      subtitle: '__off',
    );
    expect(decodeTrackMemory(updated), {'audio': 'jpn', 'subtitle': '__off'});
    expect(
      seriesMemoryKey(seriesId: '42', seriesName: 'Nome'),
      'trackMemory:series:42',
    );
    expect(
      seriesMemoryKey(seriesId: '', seriesName: 'Anime'),
      'trackMemory:series:name:anime',
    );
    expect(genreMemoryKey('Animation'), 'trackMemory:genre:animation');
    expect(genreMemoryKey(' '), isEmpty);
    expect(decodeTrackMemory('not json'), isEmpty);
  });
}
