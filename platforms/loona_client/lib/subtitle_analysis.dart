import 'dart:async';
import 'dart:io';

import 'package:media_kit/media_kit.dart';

import 'subtitle_sync.dart';

/// Seconds of audio used for the automatic subtitle alignment.
const double analysisSeconds = 180;

Future<int> _fileLength(File file) async {
  try {
    return await file.length();
  } catch (_) {
    return 0;
  }
}

/// Decodes the first [seconds] of the audio with a hidden mpv player and
/// returns the speech frames. The player writes a WAV file with the audio
/// output driver `pcm`, so it works on every platform the player supports.
/// For a network stream the player reads the first part of the media, so the
/// analysis uses some data; the video is not shown and nothing is reported
/// to Emby.
Future<List<bool>> analyzeSpeech({
  required Uri url,
  required Map<String, String> headers,
  double seconds = analysisSeconds,
  int sampleRate = syncSampleRate,
}) async {
  final dir = await Directory.systemTemp.createTemp('loona_sync_');
  final player = Player(
    configuration: const PlayerConfiguration(
      title: 'Loona analisi',
      vo: 'null',
      muted: true,
      bufferSize: 4 * 1024 * 1024,
    ),
  );
  try {
    final native = player.platform;
    if (native is! NativePlayer) {
      throw Exception('Analisi audio non disponibile su questo dispositivo.');
    }
    final path = '${dir.path}${Platform.pathSeparator}audio.wav';
    for (final (name, value) in [
      ('vid', 'no'),
      ('ao', 'pcm'),
      ('ao-pcm-file', path),
      ('ao-pcm-waveheader', 'yes'),
      ('audio-samplerate', '$sampleRate'),
      ('audio-channels', 'mono'),
      ('cache', 'no'),
      ('untimed', 'yes'),
      ('end', seconds.toStringAsFixed(0)),
    ]) {
      await native.setProperty(name, value);
    }
    var failure = '';
    final errorSub = player.stream.error.listen((message) => failure = message);
    final file = File(path);
    try {
      await player.open(Media(url.toString(), httpHeaders: headers));
      final target = (seconds * sampleRate * 2).toInt();
      final deadline = DateTime.now().add(const Duration(seconds: 150));
      while (failure.isEmpty &&
          !player.state.completed &&
          DateTime.now().isBefore(deadline)) {
        if (await _fileLength(file) >= target) break;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    } finally {
      await errorSub.cancel();
      await player.stop();
      await player.dispose();
    }
    final wav = decodeWav(await file.readAsBytes());
    if (wav == null || wav.samples.isEmpty) {
      throw Exception(
        failure.isNotEmpty
            ? 'Analisi audio non riuscita: $failure'
            : 'Analisi audio non disponibile su questo dispositivo.',
      );
    }
    return speechFrames(frameLevels(wav.samples, wav.sampleRate));
  } finally {
    try {
      await player.dispose();
    } catch (_) {
      // The player may already be disposed.
    }
    try {
      await dir.delete(recursive: true);
    } catch (_) {
      // Temporary files are cleaned up by the system.
    }
  }
}
