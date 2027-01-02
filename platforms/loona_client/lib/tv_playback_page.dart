import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'catalog.dart';
import 'handoff.dart';
import 'smart_playback.dart';
import 'subtitle_appearance.dart';
import 'loona_brand.dart';
import 'main.dart';

/// Android TV player backed by the native Media3 ExoPlayer engine, the same
String _cleanPlaybackError(Object error) => error
    .toString()
    .replaceAll(RegExp(r'[?&]api_key=[^&\s)]*', caseSensitive: false), '')
    .replaceAll(RegExp(r'https?://[^\s)]+', caseSensitive: false), 'server');

bool _isSubtitleFailure(String message) {
  final m = message.toLowerCase();
  return m.contains('.vtt') ||
      m.contains('.srt') ||
      m.contains('.ass') ||
      m.contains('sub-add') ||
      m.contains('/subtitles/');
}

/// family of player used by the official Emby app. It starts direct streams
/// at once, switches audio natively, shows the Emby text subtitles as WebVTT
/// sidecars and never restarts the stream on its own after a slow start.
class TvPlaybackPage extends StatefulWidget {
  final LoonaItem item;
  final EmbyClient emby;
  final double? startAt;
  const TvPlaybackPage({
    super.key,
    required this.item,
    required this.emby,
    this.startAt,
  });
  @override
  State<TvPlaybackPage> createState() => _TvPlaybackPageState();
}

class _TvPlaybackPageState extends State<TvPlaybackPage> {
  static const _channel = MethodChannel('com.antocom.loona/tv_player');
  static const _events = EventChannel('com.antocom.loona/tv_player_events');
  final String _playerId = 'tv${DateTime.now().microsecondsSinceEpoch}';
  Completer<void> _viewReady = Completer<void>();
  StreamSubscription<dynamic>? _eventsSub;
  // SurfaceView is the fast path, like the official Emby app. If it never
  // presents a frame, the view is rebuilt with a TextureView instead.
  bool _useTexture = false;
  bool _surfaceSwitching = false;
  int _viewGeneration = 0;
  String get _viewId => '$_playerId-v$_viewGeneration';

  PlaybackPlan? plan;
  PlayerQuality quality = playerQualities.first;
  Duration position = Duration.zero;
  Duration _target = Duration.zero;
  bool _positionSynced = false;
  final ValueNotifier<Duration> playhead = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> length = ValueNotifier(Duration.zero);
  bool isPlaying = false;
  bool bufferingNow = false;
  String cueText = '';
  bool _ready = false;
  bool _ended = false;
  bool controls = true;
  bool dialogOpen = false;
  String error = '';
  String nativeError = '';
  IconData? seekHint;
  Timer? seekHintTimer;
  Timer? hideTimer;
  Timer? _bufferingDelay;
  Timer? handoffTimer;
  bool seekFocused = false;
  int? selectedServerAudio;
  int? selectedServerSubtitle;
  int? _serverAudioIndex;
  bool retried = false;
  bool _renewed = false;
  bool _recovering = false;
  int _openGeneration = 0;
  double playbackRate = 1.0;
  bool fillScreen = false;
  bool autoSkip = true;
  bool handoffEnabled = true;
  SubtitleAppearance subtitleAppearance = const SubtitleAppearance();
  List<MediaChapter> chapters = const [];
  final Set<int> skippedChapters = {};
  String handoffDeviceIdValue = '';
  int lastHandoffSecond = -100;
  int lastReport = -10;
  Timer? progressHeartbeat;
  Timer? resumeWatchdog;
  DateTime? lastPausedReport;
  static const timeStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: Colors.white,
    letterSpacing: .2,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  final FocusNode rootFocus = FocusNode(debugLabel: 'TVPlayerRoot');
  final FocusNode backFocus = FocusNode(debugLabel: 'TVBack');
  final FocusNode seekFocus = FocusNode(debugLabel: 'TVSeek');
  final FocusNode experienceFocus = FocusNode(debugLabel: 'TVExperience');
  final FocusNode infoFocus = FocusNode(debugLabel: 'TVInfo');
  LoonaItem? detailItem;
  final FocusNode rewindFocus = FocusNode(debugLabel: 'TVRewind');
  final FocusNode playFocus = FocusNode(debugLabel: 'TVPlay');
  final FocusNode forwardFocus = FocusNode(debugLabel: 'TVForward');
  final FocusNode audioFocus = FocusNode(debugLabel: 'TVAudio');
  final FocusNode subtitleFocus = FocusNode(debugLabel: 'TVSubtitles');
  final FocusNode qualityFocus = FocusNode(debugLabel: 'TVQuality');
  final FocusNode skipFocus = FocusNode(debugLabel: 'TVSkip');

  String get _seriesId => text(widget.item.raw['SeriesId']).isNotEmpty
      ? text(widget.item.raw['SeriesId'])
      : (widget.item.type == 'Series' ? widget.item.id : '');
  String get _seriesName => text(widget.item.raw['SeriesName']).isNotEmpty
      ? text(widget.item.raw['SeriesName'])
      : (widget.item.type == 'Series' ? widget.item.title : '');
  String get _handoffSubtitleLabel {
    final item = widget.item;
    if (item.type != 'Episode') return item.year > 0 ? '${item.year}' : '';
    final series = text(item.raw['SeriesName']);
    final season = item.raw['ParentIndexNumber'];
    final episode = item.raw['IndexNumber'];
    final code = [
      if (season is num) 'S${season.toInt().toString().padLeft(2, '0')}',
      if (episode is num) 'E${episode.toInt().toString().padLeft(2, '0')}',
    ].join(' ');
    return [series, code].where((part) => part.isNotEmpty).join(' · ');
  }

  bool _sameLanguage(String a, String b) {
    const iso639 = {
      'ar': 'ara',
      'de': 'deu',
      'en': 'eng',
      'es': 'spa',
      'fr': 'fra',
      'it': 'ita',
      'ja': 'jpn',
      'ko': 'kor',
      'nl': 'nld',
      'pt': 'por',
      'ru': 'rus',
      'zh': 'zho',
    };
    String code(String value) {
      final base = value
          .trim()
          .toLowerCase()
          .replaceAll('_', '-')
          .split('-')
          .first;
      return iso639[base] ?? base;
    }

    final wanted = code(a), actual = code(b);
    return wanted.isNotEmpty && wanted == actual;
  }

  Future<void> _invoke(String method, [Map<String, dynamic>? args]) async {
    await _channel.invokeMethod<void>(
      method,
      <String, dynamic>{'id': _playerId, ...?args},
    );
  }

  @override
  void initState() {
    super.initState();
    tvFullscreenVideo.value = true;
    _eventsSub = _events.receiveBroadcastStream().listen(
      _onEvent,
      onError: (_) {},
    );
    startProgressHeartbeat();
    start();
  }

  /// Keeps the Emby session alive while paused: the server expects regular
  /// progress updates even without position changes.
  void startProgressHeartbeat() {
    progressHeartbeat?.cancel();
    progressHeartbeat = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted || isPlaying) return;
      final current = plan;
      if (current == null ||
          current.method == 'Link' ||
          widget.item.external) {
        return;
      }
      final now = DateTime.now();
      if (lastPausedReport == null ||
          now.difference(lastPausedReport!) >= const Duration(seconds: 25)) {
        lastPausedReport = now;
        _report('Sessions/Playing/Progress');
      }
    });
  }

  @override
  void dispose() {
    tvFullscreenVideo.value = false;
    _report('Sessions/Playing/Stopped');
    unawaited(_publishHandoff(playing: false, at: position));
    _eventsSub?.cancel();
    hideTimer?.cancel();
    seekHintTimer?.cancel();
    _bufferingDelay?.cancel();
    handoffTimer?.cancel();
    progressHeartbeat?.cancel();
    resumeWatchdog?.cancel();
    playhead.dispose();
    length.dispose();
    unawaited(_invoke('release').then((_) {}, onError: (_) {}));
    for (final node in [
      rootFocus,
      backFocus,
      seekFocus,
      experienceFocus,
      infoFocus,
      rewindFocus,
      playFocus,
      forwardFocus,
      audioFocus,
      subtitleFocus,
      qualityFocus,
      skipFocus,
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> start() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedQuality = prefs.getString('playerQuality') ?? 'auto';
      quality = playerQualities.firstWhere(
        (q) => q.id == savedQuality,
        orElse: () => playerQualities.first,
      );
      playbackRate = (prefs.getDouble('playbackRate') ?? 1.0)
          .clamp(0.5, 2.0)
          .toDouble();
      fillScreen = prefs.getBool('playerFillScreen') ?? false;
      autoSkip = prefs.getBool('autoSkipChapters') ?? true;
      handoffEnabled = prefs.getBool('handoffEnabled') ?? true;
      subtitleAppearance = SubtitleAppearance.load(prefs);
      handoffDeviceIdValue = await handoffDeviceId();
      if (mounted) setState(() {});
      final seriesKey = seriesMemoryKey(
        seriesId: _seriesId,
        seriesName: _seriesName,
      );
      final genreKey = widget.item.genres.isEmpty
          ? ''
          : genreMemoryKey(widget.item.genres.first);
      final seriesMemory = decodeTrackMemory(
        seriesKey.isEmpty ? null : prefs.getString(seriesKey),
      );
      final genreMemory = decodeTrackMemory(
        genreKey.isEmpty ? null : prefs.getString(genreKey),
      );
      String remembered(String field, String fallback) =>
          seriesMemory[field] ?? genreMemory[field] ?? fallback;
      final preferredAudio = remembered(
        'audio',
        prefs.getString('preferredAudioLanguage') ?? '',
      );
      final preferredSubtitle = remembered(
        'subtitle',
        prefs.getString('preferredSubtitleLanguage') ?? '',
      );
      final savedAudioIndex = int.tryParse(
        prefs.getString('audioTrack:${widget.item.id}') ?? '',
      );
      final savedSubtitleIndex = int.tryParse(
        prefs.getString('subtitleTrack:${widget.item.id}') ?? '',
      );
      final first = await widget.emby.playback(
        widget.item,
        transcode: quality.transcode,
        television: true,
        maxStreamingBitrate: quality.bitrate,
        maxWidth: quality.width,
        maxHeight: quality.height,
      );
      ServerAudioTrack? chosenAudio;
      if (savedAudioIndex != null) {
        chosenAudio = first.audioTracks
            .where((track) => track.index == savedAudioIndex)
            .firstOrNull;
      }
      chosenAudio ??= first.audioTracks
          .where((track) => _sameLanguage(preferredAudio, track.language))
          .firstOrNull;
      chosenAudio ??= first.audioTracks
          .where((track) => track.isDefault)
          .firstOrNull;
      chosenAudio ??= first.audioTracks.firstOrNull;
      int? chosenSubtitle;
      if (first.subtitleTracks.isEmpty) {
        chosenSubtitle = -1;
      } else if (savedSubtitleIndex == -1) {
        chosenSubtitle = -1;
      } else if (savedSubtitleIndex != null &&
          first.subtitleTracks.any((track) => track.index == savedSubtitleIndex)) {
        chosenSubtitle = savedSubtitleIndex;
      } else if (preferredSubtitle == '__off') {
        chosenSubtitle = -1;
      } else {
        final preferredTrack = first.subtitleTracks
            .where((track) => _sameLanguage(preferredSubtitle, track.language))
            .firstOrNull;
        chosenSubtitle =
            preferredTrack?.index ??
            first.subtitleTracks.where((track) => track.isDefault).firstOrNull
                ?.index ??
            -1;
      }
      final active = await _withAudioIfTranscode(
        first,
        chosenAudio?.index,
        transcode: quality.transcode,
        q: quality,
      );
      if (!mounted) return;
      selectedServerAudio = chosenAudio?.index;
      selectedServerSubtitle = chosenSubtitle;
      _serverAudioIndex = active.method == 'Transcode'
          ? chosenAudio?.index
          : null;
      retried = active.method == 'Transcode';
      var resumeAt = widget.item.resume.floor();
      if (widget.startAt != null && widget.startAt! > 0) {
        resumeAt = widget.startAt!.floor();
      }
      if (resumeAt < 0) resumeAt = 0;
      await _open(
        active,
        Duration(seconds: resumeAt),
        audioIndex: chosenAudio?.index,
        subtitleIndex: chosenSubtitle,
      );
      if (!widget.item.external) unawaited(_loadChapters());
      _report('Sessions/Playing');
      reveal(focusPlay: true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  /// Builds a transcoded stream with the chosen audio when the selected
  /// quality or the server forces transcoding; direct play stays untouched.
  Future<PlaybackPlan> _withAudioIfTranscode(
    PlaybackPlan base,
    int? audioIndex, {
    bool transcode = false,
    PlayerQuality? q,
  }) async {
    if (audioIndex == null) return base;
    if (!transcode && base.method != 'Transcode') return base;
    final target = q ?? quality;
    try {
      return await widget.emby.playback(
        widget.item,
        transcode: true,
        television: true,
        audioIndex: audioIndex,
        sourceId: base.sourceId,
        maxStreamingBitrate: transcode && !target.transcode
            ? 40000000
            : target.bitrate,
        maxWidth: target.width,
        maxHeight: target.height,
      );
    } catch (_) {
      return base;
    }
  }

  Future<void> _open(
    PlaybackPlan next,
    Duration at, {
    int? audioIndex,
    int? subtitleIndex,
  }) async {
    final generation = ++_openGeneration;
    _target = at;
    _positionSynced = false;
    _ready = false;
    _ended = false;
    nativeError = '';
    bufferingNow = false;
    _bufferingDelay?.cancel();
    lastReport = at.inSeconds - 10;
    lastHandoffSecond = at.inSeconds;
    if (mounted) {
      setState(() {
        plan = next;
        position = at;
        playhead.value = at;
        error = '';
        cueText = '';
      });
    }
    final subtitles = <Map<String, dynamic>>[];
    var subtitleId = 'off';
    if (next.subtitleTracks.isNotEmpty) {
      for (final track in next.subtitleTracks) {
        subtitles.add({
          'id': 'sub${track.index}',
          'url': widget.emby
              .subtitleVttUri(widget.item.id, next.sourceId, track.index)
              .toString(),
          'language': track.language,
          'label': track.label,
        });
      }
      if (subtitleIndex != null &&
          subtitleIndex >= 0 &&
          next.subtitleTracks.any((track) => track.index == subtitleIndex)) {
        subtitleId = 'sub$subtitleIndex';
      }
    }
    String? audioLanguage;
    var audioOccurrence = 0;
    if (audioIndex != null) {
      final track = next.audioTracks
          .where((entry) => entry.index == audioIndex)
          .firstOrNull;
      if (track != null && track.language.isNotEmpty) {
        audioLanguage = track.language;
        final same = next.audioTracks
            .where((entry) => _sameLanguage(entry.language, track.language))
            .toList();
        final index = same.indexWhere((entry) => entry.index == audioIndex);
        audioOccurrence = index < 0 ? 0 : index;
      }
    }
    try {
      await _viewReady.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () {},
      );
      if (generation != _openGeneration || !mounted) return;
      await _invoke('open', {
        'viewId': _viewId,
        'surface': _useTexture ? 'texture' : 'surface',
        'url': next.url.toString(),
        'headers': widget.emby.headers,
        'startMs': at.inMilliseconds,
        'hls': next.method == 'Transcode',
        'subtitles': subtitles,
        'audioLanguage': audioLanguage,
        'audioOccurrence': audioOccurrence,
        'subtitleId': subtitleId,
        'rate': playbackRate,
        'fill': fillScreen,
      });
    } catch (e) {
      if (mounted && generation == _openGeneration) {
        setState(() => error = _cleanPlaybackError(e));
      }
    }
  }

  int _intOf(dynamic value) => value is num ? value.toInt() : 0;

  void _onEvent(dynamic raw) {
    if (raw is! Map) return;
    if (raw['id'] != _playerId) return;
    if (raw['type'] == 'playing' || raw['type'] == 'error') {
    }
    switch (raw['type']) {
      case 'playing':
        final value = raw['value'] == true;
        if (value) resumeWatchdog?.cancel();
        if (!value) lastPausedReport = DateTime.now();
        if (mounted) setState(() => isPlaying = value);
        unawaited(_publishHandoff(playing: value));
        _report('Sessions/Playing/Progress');
      case 'buffering':
        _setBuffering(raw['value'] == true);
      case 'firstFrame':
        if (mounted) setState(() => _ready = true);
      case 'cues':
        final value = raw['text']?.toString() ?? '';
        if (mounted && value != cueText) setState(() => cueText = value);
      case 'duration':
        final ms = _intOf(raw['ms']);
        if (ms > 0) length.value = Duration(milliseconds: ms);
      case 'position':
        final ms = _intOf(raw['ms']);
        final durationMs = _intOf(raw['durationMs']);
        if (durationMs > 0 && durationMs != length.value.inMilliseconds) {
          length.value = Duration(milliseconds: durationMs);
        }
        final at = Duration(milliseconds: ms);
        if (!_positionSynced) {
          if (at.inMilliseconds < _target.inMilliseconds - 2500) return;
          _positionSynced = true;
        }
        _onPosition(at);
      case 'ended':
        if (mounted) {
          setState(() {
            isPlaying = false;
            _ended = true;
          });
          unawaited(_publishHandoff(playing: false));
          reveal();
        }
      case 'surfaceFailed':
        if (!_useTexture && !_surfaceSwitching && plan != null) {
          _surfaceSwitching = true;
          _useTexture = true;
          _viewGeneration++;
          _viewReady = Completer<void>();
          if (mounted) setState(() {});
          unawaited(_reopenOnTexture());
        }
      case 'error':
        final message = raw['message']?.toString() ?? '';
        // A subtitle file that fails to load must not stop the video or show
        // the stream address.
        if (_isSubtitleFailure(message)) {
          if (mounted) showHint(Icons.subtitles_off_rounded);
          return;
        }
        nativeError = _cleanPlaybackError(message);
        unawaited(_recover());
    }
  }

  /// Rebuilds the platform view with a TextureView and reopens the same
  /// stream at the current position when the SurfaceView showed no frame.
  Future<void> _reopenOnTexture() async {
    try {
      final current = plan;
      if (current == null) return;
      final wasPlaying = isPlaying;
      await _viewReady.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () {},
      );
      if (!mounted) return;
      await _open(
        current,
        position,
        audioIndex: selectedServerAudio,
        subtitleIndex: selectedServerSubtitle,
      );
      if (!wasPlaying) await _invoke('pause');
    } finally {
      _surfaceSwitching = false;
    }
  }

  void _onPosition(Duration at) {
    position = at;
    playhead.value = at;
    if (!_ready &&
        _positionSynced &&
        (at.inMilliseconds > _target.inMilliseconds + 400 ||
            at > Duration.zero)) {
      if (mounted) setState(() => _ready = true);
    }
    if (_positionSynced && at.inMilliseconds > _target.inMilliseconds + 2000) {
      _renewed = false;
    }
    _maybeAutoSkip(at);
    if (at > Duration.zero &&
        (at.inSeconds - lastHandoffSecond >= 15 ||
            at.inSeconds < lastHandoffSecond)) {
      lastHandoffSecond = at.inSeconds;
      unawaited(_publishHandoff());
    }
    if (at.inSeconds - lastReport >= 10) {
      lastReport = at.inSeconds;
      _report('Sessions/Playing/Progress');
    }
  }

  void _setBuffering(bool waiting) {
    _bufferingDelay?.cancel();
    if (!waiting) {
      if (bufferingNow && mounted) setState(() => bufferingNow = false);
      return;
    }
    _bufferingDelay = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => bufferingNow = true);
    });
  }

  Future<void> _recover() async {
    if (!mounted || _recovering) return;
    final current = plan;
    if (current == null) return;
    _recovering = true;
    try {
      final at = position;
      final wasTranscode = current.method == 'Transcode';
      // A paused session can be closed by Emby after an idle period. Ask the
      // server for a fresh playback session and reopen the same stream at the
      // current position before showing an error.
      if (!_renewed) {
        _renewed = true;
        try {
          final base = await widget.emby.playback(
            widget.item,
            transcode: wasTranscode ? quality.transcode : true,
            television: true,
            sourceId: current.sourceId,
            maxStreamingBitrate: quality.transcode
                ? quality.bitrate
                : 40000000,
            maxWidth: quality.transcode ? quality.width : null,
            maxHeight: quality.transcode ? quality.height : null,
          );
          final next = await _withAudioIfTranscode(
            base,
            selectedServerAudio,
            transcode: base.method == 'Transcode',
          );
          if (!mounted) return;
          _serverAudioIndex = selectedServerAudio;
          await _open(
            next,
            at,
            audioIndex: selectedServerAudio,
            subtitleIndex: selectedServerSubtitle,
          );
          if (!isPlaying) unawaited(_invoke('pause'));
          return;
        } catch (_) {}
      }
      if (mounted) {
        setState(
          () => error = 'Riproduzione non riuscita. Verifica il server e il formato.',
        );
      }
    } finally {
      _recovering = false;
    }
  }

  Future<void> _retry() async {
    final current = plan;
    if (current == null) {
      if (mounted) setState(() => error = '');
      await start();
      return;
    }
    if (mounted) {
      _renewed = false;
      setState(() {
        error = '';
        nativeError = '';
        retried = current.method == 'Transcode';
      });
    }
    await _open(
      current,
      position,
      audioIndex: selectedServerAudio,
      subtitleIndex: selectedServerSubtitle,
    );
    if (isPlaying) unawaited(_invoke('play'));
  }

  void showHint(
    IconData icon, {
    Duration duration = const Duration(milliseconds: 900),
  }) {
    if (!mounted) return;
    seekHintTimer?.cancel();
    setState(() => seekHint = icon);
    seekHintTimer = Timer(duration, () {
      if (mounted) setState(() => seekHint = null);
    });
  }

  void reveal({bool focusPlay = false}) {
    if (!mounted) return;
    if (!controls) setState(() => controls = true);
    if (focusPlay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && controls) playFocus.requestFocus();
      });
    }
    hideTimer?.cancel();
    hideTimer = Timer(const Duration(seconds: 10), () {
      if (mounted &&
          error.isEmpty &&
          !dialogOpen &&
          isPlaying &&
          _ready) {
        setState(() => controls = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !controls) rootFocus.requestFocus();
        });
      }
    });
  }

  Widget controlButton(
    IconData icon,
    String label,
    VoidCallback action, {
    FocusNode? focusNode,
    bool primary = false,
  }) => FocusTile(
    focusNode: focusNode,
    radius: 999,
    focusScale: primary ? 1.1 : 1.07,
    ringColor: primary ? const Color(0xfff1ecff) : accent,
    onTap: () {
      reveal();
      action();
    },
    child: Semantics(
      button: true,
      label: label,
      child: Container(
        width: primary ? 66 : 52,
        height: primary ? 66 : 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: primary
              ? const LinearGradient(
                  colors: [Color(0xffece5ff), Color(0xffc3b2ff), accent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: primary ? null : Colors.white.withValues(alpha: .08),
          border: Border.all(
            color: primary
                ? Colors.white.withValues(alpha: .55)
                : Colors.white.withValues(alpha: .14),
          ),
        ),
        child: Icon(
          icon,
          size: primary ? 34 : 24,
          color: primary ? ink : Colors.white,
        ),
      ),
    ),
  );

  Widget trackLabel(String label, bool selected) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
    child: Row(
      children: [
        SizedBox(
          width: 22,
          child: selected
              ? const Icon(Icons.check_circle_rounded, size: 19, color: accent)
              : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ],
    ),
  );

  Future<T?> playerDialog<T>(WidgetBuilder builder) {
    final returnFocus = FocusManager.instance.primaryFocus;
    dialogOpen = true;
    hideTimer?.cancel();
    return showDialog<T>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return Theme(
          data: theme.copyWith(
            dialogTheme: DialogThemeData(
              backgroundColor: const Color(0xff12141f),
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: Colors.white.withValues(alpha: .08)),
              ),
              titleTextStyle: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: textMain,
                letterSpacing: -.2,
              ),
            ),
            focusColor: accent.withValues(alpha: .22),
            hoverColor: Colors.white.withValues(alpha: .05),
            highlightColor: Colors.transparent,
            splashColor: Colors.transparent,
          ),
          child: builder(dialogContext),
        );
      },
    ).whenComplete(() {
      dialogOpen = false;
      if (!mounted) return;
      reveal();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !controls) return;
        final target = returnFocus != null && returnFocus.context != null
            ? returnFocus
            : playFocus;
        if (target.context != null) target.requestFocus();
      });
    });
  }

  Map<FocusNode, Map<TraversalDirection, FocusNode?>> _tvMoves() => {
    backFocus: {
      TraversalDirection.right: seekFocus,
      TraversalDirection.down: seekFocus,
    },
    experienceFocus: {
      TraversalDirection.left: null,
      TraversalDirection.right: rewindFocus,
      TraversalDirection.up: seekFocus,
    },
    skipFocus: {
      TraversalDirection.left: seekFocus,
      TraversalDirection.down: qualityFocus,
      TraversalDirection.up: seekFocus,
    },
    seekFocus: {
      TraversalDirection.up: backFocus,
      TraversalDirection.down: playFocus,
    },
    rewindFocus: {
      TraversalDirection.left: experienceFocus,
      TraversalDirection.right: playFocus,
      TraversalDirection.up: seekFocus,
    },
    playFocus: {
      TraversalDirection.left: rewindFocus,
      TraversalDirection.right: forwardFocus,
      TraversalDirection.up: seekFocus,
    },
    forwardFocus: {
      TraversalDirection.left: playFocus,
      TraversalDirection.right: audioFocus,
      TraversalDirection.up: seekFocus,
    },
    audioFocus: {
      TraversalDirection.left: forwardFocus,
      TraversalDirection.right: infoFocus,
      TraversalDirection.up: seekFocus,
    },
    infoFocus: {
      TraversalDirection.left: audioFocus,
      TraversalDirection.right: subtitleFocus,
      TraversalDirection.up: seekFocus,
    },
    subtitleFocus: {
      TraversalDirection.left: infoFocus,
      TraversalDirection.right: qualityFocus,
      TraversalDirection.up: seekFocus,
    },
    qualityFocus: {
      TraversalDirection.left: subtitleFocus,
      TraversalDirection.up: seekFocus,
      TraversalDirection.right: null,
    },
  };

  void seekTo(Duration target) {
    final total = length.value > Duration.zero
        ? length.value
        : Duration(seconds: widget.item.duration.round());
    var next = target < Duration.zero ? Duration.zero : target;
    if (total > Duration.zero && next > total) next = total;
    position = next;
    playhead.value = next;
    _target = next;
    _positionSynced = true;
    unawaited(_invoke('seekTo', {'ms': next.inMilliseconds}));
    scheduleHandoff();
    reveal();
  }

  void togglePlay() {
    if (_ended) {
      if (mounted) {
        setState(() {
          _ended = false;
          isPlaying = true;
        });
      }
      seekTo(Duration.zero);
      unawaited(_invoke('play'));
      unawaited(_publishHandoff(playing: true));
      return;
    }
    final next = !isPlaying;
    setState(() => isPlaying = next);
    unawaited(next ? _invoke('play') : _invoke('pause'));
    unawaited(_publishHandoff(playing: next));
    _report('Sessions/Playing/Progress');
    resumeWatchdog?.cancel();
    if (!next) {
      lastPausedReport = DateTime.now();
      return;
    }
    final at = position;
    resumeWatchdog = Timer(const Duration(seconds: 8), () {
      if (!mounted || !isPlaying || error.isNotEmpty) return;
      if (position <= at) {
        nativeError = 'Ripresa dopo la pausa non riuscita.';
        unawaited(_recover());
      }
    });
  }

  void skipBy(int seconds) {
    seekTo(position + Duration(seconds: seconds));
    if (!mounted) return;
    showHint(
      seconds > 0 ? Icons.forward_10_rounded : Icons.replay_10_rounded,
    );
  }

  Future<void> _rememberTrack({String? audio, String? subtitle}) async {
    final keys = <String>[
      seriesMemoryKey(seriesId: _seriesId, seriesName: _seriesName),
      if (widget.item.genres.isNotEmpty)
        genreMemoryKey(widget.item.genres.first),
    ].where((key) => key.isNotEmpty).toList();
    if (keys.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    for (final key in keys) {
      final current = decodeTrackMemory(prefs.getString(key));
      await prefs.setString(
        key,
        encodeTrackMemory(current, audio: audio, subtitle: subtitle),
      );
    }
  }

  Future<void> _saveAudioChoice(ServerAudioTrack track) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('audioTrack:${widget.item.id}', '${track.index}');
    if (track.language.isNotEmpty) {
      await prefs.setString('preferredAudioLanguage', track.language);
      await _rememberTrack(audio: track.language);
    }
  }

  Future<void> _applySubtitle(int? index, {bool remember = true}) async {
    final current = plan;
    if (current == null) return;
    final off =
        index == null || index < 0 || current.subtitleTracks.isEmpty;
    final value = off ? 'off' : 'sub$index';
    if (!off &&
        !current.subtitleTracks.any((track) => track.index == index)) {
      return;
    }
    try {
      await _invoke('setSubtitle', {'subtitleId': value});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sottotitolo non disponibile.')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => selectedServerSubtitle = off ? -1 : index);
    if (!remember) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'subtitleTrack:${widget.item.id}',
      off ? '-1' : '$index',
    );
    if (off) {
      await prefs.setString('preferredSubtitleLanguage', '__off');
      await _rememberTrack(subtitle: '__off');
    } else {
      final language = current.subtitleTracks
              .where((track) => track.index == index)
              .firstOrNull
              ?.language ??
          '';
      if (language.isNotEmpty) {
        await prefs.setString('preferredSubtitleLanguage', language);
        await _rememberTrack(subtitle: language);
      }
    }
  }

  Future<void> _reopenAt(
    PlaybackPlan next,
    Duration at, {
    int? audioIndex,
    int? subtitleIndex,
    bool resume = true,
  }) async {
    if (!mounted) return;
    await _open(
      next,
      at,
      audioIndex: audioIndex,
      subtitleIndex: subtitleIndex,
    );
    if (!resume) await _invoke('pause');
  }

  Future<void> _selectAudio(ServerAudioTrack track) async {
    final current = plan;
    if (current == null) return;
    if (selectedServerAudio == track.index && _serverAudioIndex == null) {
      return;
    }
    try {
      if (current.method == 'DirectPlay' && track.language.isNotEmpty) {
        final same = current.audioTracks
            .where((entry) => _sameLanguage(entry.language, track.language))
            .toList();
        final occurrence = same.indexWhere((entry) => entry.index == track.index);
        await _invoke('setAudio', {
          'language': track.language,
          'occurrence': occurrence < 0 ? 0 : occurrence,
        });
        if (!mounted) return;
        setState(() {
          selectedServerAudio = track.index;
          _serverAudioIndex = null;
        });
        await _saveAudioChoice(track);
        return;
      }
      final at = position;
      final wasPlaying = isPlaying;
      final next = await widget.emby.playback(
        widget.item,
        transcode: true,
        television: true,
        audioIndex: track.index,
        sourceId: current.sourceId,
        maxStreamingBitrate: quality.transcode ? quality.bitrate : 40000000,
        maxWidth: quality.transcode ? quality.width : null,
        maxHeight: quality.transcode ? quality.height : null,
      );
      if (!mounted) return;
      _serverAudioIndex = track.index;
      retried = true;
      setState(() => selectedServerAudio = track.index);
      await _reopenAt(
        next,
        at,
        audioIndex: track.index,
        subtitleIndex: selectedServerSubtitle,
        resume: wasPlaying,
      );
      await _saveAudioChoice(track);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cambio audio non riuscito: $e')),
        );
      }
    }
  }

  Future<void> _applyQuality(PlayerQuality next) async {
    final current = plan;
    if (current == null) return;
    final previous = quality;
    setState(() => quality = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('playerQuality', next.id);
    try {
      final at = position;
      final wasPlaying = isPlaying;
      final base = await widget.emby.playback(
        widget.item,
        transcode: next.transcode,
        television: true,
        sourceId: current.sourceId,
        maxStreamingBitrate: next.bitrate,
        maxWidth: next.width,
        maxHeight: next.height,
      );
      final selected = await _withAudioIfTranscode(
        base,
        selectedServerAudio,
        transcode: next.transcode,
        q: next,
      );
      if (!mounted) return;
      _serverAudioIndex = selected.method == 'Transcode'
          ? selectedServerAudio
          : null;
      retried = selected.method == 'Transcode';
      await _reopenAt(
        selected,
        at,
        audioIndex: selectedServerAudio,
        subtitleIndex: selectedServerSubtitle,
        resume: wasPlaying,
      );
    } catch (e) {
      await prefs.setString('playerQuality', previous.id);
      if (!mounted) return;
      setState(() => quality = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cambio qualità non riuscito: $e')),
      );
    }
  }

  Future<void> _loadChapters() async {
    try {
      final list = await widget.emby.chapters(widget.item);
      if (!mounted || list.isEmpty) return;
      setState(() => chapters = list);
    } catch (_) {
      // Chapters are optional; playback continues without markers.
    }
  }

  void _maybeAutoSkip(Duration at) {
    if (!autoSkip || chapters.isEmpty || dialogOpen) return;
    final action = chapterActionAt(at, chapters, autoSkip: autoSkip);
    if (action == null || !action.canAutoSkip) return;
    if (action.target <= at) return;
    final key = action.chapter.start.inMilliseconds;
    if (!skippedChapters.add(key)) return;
    seekTo(action.target);
    final icon = switch (action.chapter.kind) {
      ChapterKind.intro => Icons.skip_next_rounded,
      ChapterKind.recap => Icons.replay_rounded,
      ChapterKind.credits => Icons.theaters_rounded,
      _ => Icons.skip_next_rounded,
    };
    showHint(icon);
  }

  Future<void> _setRate(double rate) async {
    final value = rate.clamp(0.5, 2.0).toDouble();
    playbackRate = value;
    await _invoke('setRate', {'rate': value});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('playbackRate', value);
  }

  Future<void> _setFill(bool value) async {
    if (mounted) setState(() => fillScreen = value);
    await _invoke('setFill', {'fill': value});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('playerFillScreen', value);
  }

  Future<void> _toggleAutoSkip(bool value) async {
    setState(() => autoSkip = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('autoSkipChapters', value);
  }

  Future<void> _toggleHandoff(bool value) async {
    setState(() => handoffEnabled = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('handoffEnabled', value);
    if (value) unawaited(_publishHandoff());
  }

  String _rateLabel(double value) => value == value.roundToDouble()
      ? '${value.round()}×'
      : '${value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}×';

  void _report(String endpoint) {
    final current = plan;
    if (current == null || current.method == 'Link' || widget.item.id.isEmpty) {
      return;
    }
    unawaited(
      widget.emby
          .post(endpoint, {
            'ItemId': widget.item.id,
            'MediaSourceId': current.sourceId,
            if (current.sessionId.isNotEmpty)
              'PlaySessionId': current.sessionId,
            'PositionTicks': position.inMilliseconds * 10000,
            'PlayMethod': current.method,
            'IsPaused': !isPlaying,
          })
          .then((_) {})
          .catchError((_) {}),
    );
  }

  Future<void> _publishHandoff({bool? playing, Duration? at}) async {
    final current = plan;
    if (!handoffEnabled ||
        widget.item.external ||
        widget.item.id.isEmpty ||
        current == null ||
        current.method == 'Link' ||
        widget.emby.base == null ||
        widget.emby.token.isEmpty) {
      return;
    }
    if (handoffDeviceIdValue.isEmpty) {
      handoffDeviceIdValue = await handoffDeviceId();
    }
    final seconds = (at ?? position).inMilliseconds / 1000;
    if (seconds <= 0) return;
    final total = length.value > Duration.zero
        ? length.value.inMilliseconds / 1000
        : widget.item.duration;
    final state = HandoffState(
      itemId: widget.item.id,
      title: widget.item.title,
      subtitle: _handoffSubtitleLabel,
      position: seconds,
      duration: total,
      deviceId: handoffDeviceIdValue,
      deviceName: handoffDeviceName(tv: true),
      updatedAt: DateTime.now(),
      playing: playing ?? isPlaying,
    );
    try {
      await widget.emby.post(
        handoffPath,
        {
          'Id': handoffPreferenceId,
          'UserId': widget.emby.userId,
          'Client': 'Loona',
          'CustomPrefs': state.toPrefs(),
        },
        {'userId': widget.emby.userId},
      );
    } catch (_) {
      // Handoff is best effort.
    }
  }

  void scheduleHandoff() {
    handoffTimer?.cancel();
    handoffTimer = Timer(const Duration(seconds: 2), () {
      unawaited(_publishHandoff());
    });
  }

  Future<void> _experienceDialog() async {
    await playerDialog<void>(
      (dialogContext) => StatefulBuilder(
        builder: (context, refresh) {
          return AlertDialog(
            title: const Text('Esperienza'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Velocità · ${_rateLabel(playbackRate)}'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final (index, value) in const [
                          0.5,
                          0.75,
                          1.0,
                          1.25,
                          1.5,
                          2.0,
                        ].indexed)
                          ChoiceChip(
                            autofocus: index == 0,
                            label: Text(_rateLabel(value)),
                            selected: playbackRate == value,
                            onSelected: (_) {
                              unawaited(_setRate(value));
                              refresh(() {});
                            },
                          ),
                      ],
                    ),
                    const Text(
                      'La voce resta intonata.',
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Riempi schermo'),
                      subtitle: const Text(
                        'Taglia le bande nere e usa tutto lo schermo',
                      ),
                      value: fillScreen,
                      onChanged: (value) {
                        unawaited(_setFill(value));
                        refresh(() {});
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Salta sigla, riepilogo e titoli di coda',
                      ),
                      subtitle: const Text(
                        "Se c'è una scena dopo i titoli, Loona non salta i titoli",
                      ),
                      value: autoSkip,
                      onChanged: (value) {
                        unawaited(_toggleAutoSkip(value));
                        refresh(() {});
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Continua su un altro dispositivo'),
                      subtitle: const Text(
                        'Salva qui il punto di riproduzione per riprenderlo da un altro Loona',
                      ),
                      value: handoffEnabled,
                      onChanged: (value) {
                        unawaited(_toggleHandoff(value));
                        refresh(() {});
                      },
                    ),
                    if (chapters.isNotEmpty)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.list_alt_rounded),
                        title: const Text('Capitoli'),
                        subtitle: Text(
                          '${chapters.length} capitoli sulla barra',
                        ),
                        onTap: () {
                          Navigator.pop(dialogContext);
                          unawaited(_chaptersDialog());
                        },
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Chiudi'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _audioDialog() async {
    final current = plan;
    if (current == null) return;
    await playerDialog<void>(
      (dialogContext) => AlertDialog(
        title: const Text('Traccia audio'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, track) in current.audioTracks.indexed)
                  FocusTile(
                    autofocus: index == 0,
                    selected: selectedServerAudio == track.index,
                    onTap: () {
                      Navigator.pop(dialogContext);
                      unawaited(_selectAudio(track));
                    },
                    child: trackLabel(
                      track.label.isEmpty
                          ? 'Audio ${track.index}'
                          : track.label,
                      selectedServerAudio == track.index,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
  }

  Future<void> _subtitleDialog() async {
    final current = plan;
    if (current == null) return;
    final action = await playerDialog<String>(
      (dialogContext) => AlertDialog(
        title: const Text('Sottotitoli'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FocusTile(
                  autofocus: true,
                  selected: selectedServerSubtitle == null ||
                      selectedServerSubtitle == -1,
                  onTap: () {
                    Navigator.pop(dialogContext);
                    unawaited(_applySubtitle(-1));
                  },
                  child: trackLabel(
                    'Disattivati',
                    selectedServerSubtitle == null ||
                        selectedServerSubtitle == -1,
                  ),
                ),
                for (final track in current.subtitleTracks)
                  FocusTile(
                    selected: selectedServerSubtitle == track.index,
                    onTap: () {
                      Navigator.pop(dialogContext);
                      unawaited(_applySubtitle(track.index));
                    },
                    child: trackLabel(
                      track.label.isEmpty
                          ? 'Sottotitolo ${track.index + 1}'
                          : track.label,
                      selectedServerSubtitle == track.index,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'style'),
            child: const Text('Aspetto'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
    if (action == 'style' && mounted) await _subtitleStyleDialog();
  }

  Future<void> _subtitleStyleDialog() async {
    await playerDialog<void>(
      (dialogContext) => StatefulBuilder(
        builder: (context, refresh) {
          void change(SubtitleAppearance value) {
            setState(() => subtitleAppearance = value);
            refresh(() {});
            unawaited(value.save());
          }

          final style = subtitleAppearance;
          return AlertDialog(
            title: const Text('Aspetto sottotitoli'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Dimensione · ${style.size.round()}'),
                    Slider(
                      value: style.size,
                      min: 14,
                      max: 48,
                      divisions: 34,
                      onChanged: (v) => change(style.copy(size: v)),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final color in SubtitleAppearance.colors.keys)
                          ChoiceChip(
                            label: Text(SubtitleAppearance.names[color]!),
                            selected: style.color == color,
                            onSelected: (_) => change(style.copy(color: color)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Carattere'),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final entry in SubtitleAppearance.fonts.entries)
                          ChoiceChip(
                            label: Text(entry.value),
                            selected: style.font == entry.key,
                            onSelected: (_) =>
                                change(style.copy(font: entry.key)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('Sfondo · ${(style.background * 100).round()}%'),
                    Slider(
                      value: style.background,
                      min: 0,
                      max: 1,
                      divisions: 20,
                      onChanged: (v) => change(style.copy(background: v)),
                    ),
                    SwitchListTile(
                      title: const Text('Contorno'),
                      value: style.outline,
                      onChanged: (v) => change(style.copy(outline: v)),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (label, position) in [
                          ('Bassa', .08),
                          ('Media', .18),
                          ('Alta', .30),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: style.position == position,
                            onSelected: (_) =>
                                change(style.copy(position: position)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => change(const SubtitleAppearance()),
                child: const Text('Ripristina'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Chiudi'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _qualityDialog() async {
    final choice = await playerDialog<PlayerQuality>(
      (dialogContext) => AlertDialog(
        title: const Text('Qualità'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final q in playerQualities)
                  FocusTile(
                    autofocus: q.id == quality.id,
                    selected: q.id == quality.id,
                    onTap: () => Navigator.pop(dialogContext, q),
                    child: trackLabel(q.label, q.id == quality.id),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
    if (choice != null && mounted && choice.id != quality.id) {
      await _applyQuality(choice);
    }
  }

  Future<LoonaItem> _loadInfoItem() async {
    final cached = detailItem;
    if (cached != null) return cached;
    if (widget.item.external ||
        widget.emby.base == null ||
        widget.item.id.isEmpty) {
      return widget.item;
    }
    try {
      final data = await widget.emby.get(
        'Users/${widget.emby.userId}/Items/${widget.item.id}',
        {'Fields': 'Overview,People'},
      );
      final fresh = LoonaItem.emby(data);
      if (mounted) setState(() => detailItem = fresh);
      return fresh;
    } catch (_) {
      return widget.item;
    }
  }

  /// Emby-style info panel with the "Trama" and "Cast" tabs.
  Future<void> _infoDialog() async {
    final future = _loadInfoItem();
    await playerDialog<void>(
      (dialogContext) => AlertDialog(
        title: const Text('Trama e cast'),
        content: FutureBuilder<LoonaItem>(
          future: future,
          initialData: widget.item,
          builder: (context, snapshot) => PlayerInfoTabs(
            item: snapshot.data ?? widget.item,
            emby: widget.emby,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
  }

  Future<void> _chaptersDialog() async {
    await playerDialog<void>(
      (dialogContext) => AlertDialog(
        title: const Text('Capitoli'),
        content: SizedBox(
          width: 420,
          height: 360,
          child: ListView.builder(
            itemCount: chapters.length,
            itemBuilder: (context, index) {
              final chapter = chapters[index];
              return ListTile(
                dense: true,
                leading: Icon(switch (chapter.kind) {
                  ChapterKind.intro => Icons.skip_next_rounded,
                  ChapterKind.recap => Icons.replay_rounded,
                  ChapterKind.credits => Icons.theaters_rounded,
                  _ => Icons.bookmark_border_rounded,
                }),
                title: Text(
                  chapter.name.isEmpty ? 'Capitolo ${index + 1}' : chapter.name,
                ),
                subtitle: Text(_clock(chapter.start)),
                onTap: () {
                  Navigator.pop(dialogContext);
                  skippedChapters.add(chapter.start.inMilliseconds);
                  seekTo(chapter.start);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
  }

  String _clock(Duration d) {
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${d.inHours}:${pad(d.inMinutes.remainder(60))}:${pad(d.inSeconds.remainder(60))}';
  }

  @override
  Widget build(BuildContext context) {
    final logo = widget.emby.image(widget.item, 'Logo');
    final headers = widget.emby.headers;
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final safePadding = MediaQuery.paddingOf(context);
    final edge = EdgeInsets.fromLTRB(
      viewPadding.left > safePadding.left ? viewPadding.left : safePadding.left,
      viewPadding.top > safePadding.top ? viewPadding.top : safePadding.top,
      viewPadding.right > safePadding.right
          ? viewPadding.right
          : safePadding.right,
      viewPadding.bottom > safePadding.bottom
          ? viewPadding.bottom
          : safePadding.bottom,
    );
    final screen = Focus(
      focusNode: rootFocus,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (!controls) {
          reveal(focusPlay: true);
          return KeyEventResult.handled;
        }
        reveal();
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: PlatformViewLink(
                key: ValueKey('tvSurface-$_viewGeneration'),
                viewType: 'com.antocom.loona/tv_player',
                surfaceFactory: (context, controller) => AndroidViewSurface(
                  controller: controller as AndroidViewController,
                  gestureRecognizers:
                      const <Factory<OneSequenceGestureRecognizer>>{},
                  hitTestBehavior: PlatformViewHitTestBehavior.opaque,
                ),
                onCreatePlatformView: (params) =>
                    PlatformViewsService.initSurfaceAndroidView(
                      id: params.id,
                      viewType: 'com.antocom.loona/tv_player',
                      layoutDirection: TextDirection.ltr,
                      creationParams: {
                        'id': _playerId,
                        'viewId': _viewId,
                        'surface': _useTexture ? 'texture' : 'surface',
                      },
                      creationParamsCodec: const StandardMessageCodec(),
                    )
                      ..addOnPlatformViewCreatedListener(
                        params.onPlatformViewCreated,
                      )
                      ..addOnPlatformViewCreatedListener((_) {
                        if (!_viewReady.isCompleted) _viewReady.complete();
                      })
                      ..create(),
              ),
            ),
            Positioned.fill(
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: tvCanvasWidth,
                  height: tvCanvasHeight,
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      size: const Size(tvCanvasWidth, tvCanvasHeight),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: () {
                            if (controls) {
                              hideTimer?.cancel();
                              setState(() => controls = false);
                            } else {
                              reveal();
                            }
                          },
                        ),
                        _chapterButton(edge),
                        if (cueText.isNotEmpty && error.isEmpty && !_ended)
                          _subtitles(cueText),
                        if (!_ready && error.isEmpty) _centerLoader(),
                        if (_ready &&
                            bufferingNow &&
                            error.isEmpty &&
                            !dialogOpen)
                          _bufferPill(),
                        if (seekHint != null)
                          IgnorePointer(
                            child: Center(
                              child: Container(
                                width: 78,
                                height: 78,
                                alignment: Alignment.center,
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  seekHint,
                                  size: 42,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, .035),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: !(controls || error.isNotEmpty)
                  ? const SizedBox.shrink(key: ValueKey('tvHidden'))
                  : Stack(
                      key: const ValueKey('tvControls'),
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ColoredBox(
                              color: Colors.black.withValues(alpha: .24),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 128 + edge.top,
                          child: const IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xe6000000),
                                    Color(0x88000000),
                                    Colors.transparent,
                                  ],
                                  stops: [0, .5, 1],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 236 + edge.bottom,
                          child: const IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [
                                    Color(0xf5000000),
                                    Color(0xa6000000),
                                    Colors.transparent,
                                  ],
                                  stops: [0, .55, 1],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: edge,
                          child: Column(
                            children: [
                              _topBar(logo, headers),
                              const Spacer(),
                              if (error.isNotEmpty) _errorPanel(),
                              Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Color(0xf0000000),
                                      Color(0x99000000),
                                      Colors.transparent,
                                    ],
                                    stops: [0, .55, 1],
                                  ),
                                ),
                                padding: const EdgeInsets.fromLTRB(
                                  36,
                                  64,
                                  36,
                                  20,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ListenableBuilder(
                                      listenable: Listenable.merge([
                                        playhead,
                                        length,
                                      ]),
                                      builder: (context, _) {
                                        final fallback = Duration(
                                          seconds: widget.item.duration.round(),
                                        );
                                        final total =
                                            length.value > Duration.zero
                                                ? length.value
                                                : fallback;
                                        final current =
                                            total > Duration.zero &&
                                                playhead.value > total
                                                ? total
                                                : playhead.value;
                                        return Column(
                                          children: [
                                            Focus(
                                              focusNode: seekFocus,
                                              canRequestFocus: true,
                                              onFocusChange: (focused) {
                                                setState(
                                                  () => seekFocused = focused,
                                                );
                                              },
                                              onKeyEvent: (node, event) {
                                                if (event is! KeyDownEvent) {
                                                  return KeyEventResult.ignored;
                                                }
                                                if (event.logicalKey ==
                                                    LogicalKeyboardKey
                                                        .arrowLeft) {
                                                  seekTo(
                                                    position -
                                                        const Duration(
                                                          seconds: 10,
                                                        ),
                                                  );
                                                  return KeyEventResult.handled;
                                                }
                                                if (event.logicalKey ==
                                                    LogicalKeyboardKey
                                                        .arrowRight) {
                                                  seekTo(
                                                    position +
                                                        const Duration(
                                                          seconds: 10,
                                                        ),
                                                  );
                                                  return KeyEventResult.handled;
                                                }
                                                return KeyEventResult.ignored;
                                              },
                                              child: LoonaSeekBar(
                                                position: playhead,
                                                duration: length,
                                                fallbackDuration: fallback,
                                                onSeek: seekTo,
                                                focused: seekFocused,
                                                markers: [
                                                  for (final chapter
                                                      in chapters)
                                                    if (total.inMilliseconds >
                                                        0)
                                                      chapter
                                                              .start
                                                              .inMilliseconds /
                                                          total.inMilliseconds,
                                                ],
                                              ),
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 16,
                                                    vertical: 2,
                                                  ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Text(
                                                    _clock(current),
                                                    style:
                                                        timeStyle.copyWith(
                                                          color: Colors.white,
                                                        ),
                                                  ),
                                                  Text(
                                                    _clock(total),
                                                    style: timeStyle.copyWith(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: .6,
                                                          ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      height: 70,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          controlButton(
                                            Icons.tune_rounded,
                                            'Esperienza',
                                            _experienceDialog,
                                            focusNode: experienceFocus,
                                          ),
                                          const SizedBox(width: 12),
                                          controlButton(
                                            Icons.replay_10_rounded,
                                            'Indietro 10 s',
                                            () => skipBy(-10),
                                            focusNode: rewindFocus,
                                          ),
                                          const SizedBox(width: 18),
                                          controlButton(
                                            isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            isPlaying ? 'Pausa' : 'Riproduci',
                                            togglePlay,
                                            focusNode: playFocus,
                                            primary: true,
                                          ),
                                          const SizedBox(width: 18),
                                          controlButton(
                                            Icons.forward_10_rounded,
                                            'Avanti 10 s',
                                            () => skipBy(10),
                                            focusNode: forwardFocus,
                                          ),
                                          const SizedBox(width: 12),
                                          controlButton(
                                            Icons.audiotrack_rounded,
                                            'Audio',
                                            _audioDialog,
                                            focusNode: audioFocus,
                                          ),
                                          const SizedBox(width: 12),
                                          controlButton(
                                            Icons.info_outline_rounded,
                                            'Trama e cast',
                                            _infoDialog,
                                            focusNode: infoFocus,
                                          ),
                                          const SizedBox(width: 12),
                                          controlButton(
                                            Icons.subtitles_rounded,
                                            'Sottotitoli',
                                            _subtitleDialog,
                                            focusNode: subtitleFocus,
                                          ),
                                          const SizedBox(width: 12),
                                          controlButton(
                                            Icons.high_quality_rounded,
                                            'Qualità',
                                            _qualityDialog,
                                            focusNode: qualityFocus,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return FocusTraversalGroup(
      policy: PlayerTraversalPolicy(_tvMoves()),
      child: screen,
    );
  }

  Widget _subtitles(String text) {
    final style = subtitleAppearance;
    final pos = style.position.clamp(0.0, 0.6);
    final bottom = 26 + pos * tvCanvasHeight + (controls ? 132.0 : 0.0);
    return Positioned(
      left: 56,
      right: 56,
      bottom: bottom,
      child: IgnorePointer(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: style.textStyle.copyWith(
            fontSize: style.size.clamp(14, 48).toDouble(),
          ),
        ),
      ),
    );
  }

  Widget _centerLoader() => IgnorePointer(
    child: Center(
      child: Container(
        width: 64,
        height: 64,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .42),
          shape: BoxShape.circle,
        ),
        child: const SizedBox(
          width: 30,
          height: 30,
          child: CircularProgressIndicator(strokeWidth: 2.6, color: accent),
        ),
      ),
    ),
  );

  Widget _bufferPill() => IgnorePointer(
    child: Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 84),
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .55),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: .10)),
          ),
          child: const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: accent),
          ),
        ),
      ),
    ),
  );

  Widget _topBar(Uri? logo, Map<String, String> headers) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xdd000000), Color(0x66000000), Colors.transparent],
        stops: [0, .55, 1],
      ),
    ),
    padding: const EdgeInsets.fromLTRB(20, 12, 24, 34),
    child: Row(
      children: [
        FocusTile(
          focusNode: backFocus,
          radius: 999,
          ringColor: Colors.white,
          focusScale: 1.08,
          onTap: () => Navigator.pop(context),
          child: Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: .08),
              border: Border.all(color: Colors.white.withValues(alpha: .12)),
            ),
            child: const Icon(Icons.arrow_back_rounded, size: 24),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (logo != null)
                Flexible(
                  child: SizedBox(
                    height: 40,
                    child: Artwork(
                      url: logo,
                      headers: headers,
                      fit: BoxFit.contain,
                      alignment: Alignment.centerLeft,
                      fallback: Text(
                        widget.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.2,
                        ),
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    widget.item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.2,
                    ),
                  ),
                ),
              const SizedBox(width: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const LoonaBrand(markSize: 28, fontSize: 18),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _errorPanel() => Container(
    margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    decoration: BoxDecoration(
      color: surface.withValues(alpha: .92),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: line),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          error,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 15),
        ),
        const SizedBox(height: 10),
        FocusTile(
          radius: 999,
          onTap: () => unawaited(_retry()),
          child: Semantics(
            button: true,
            label: 'Riprova',
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: accent,
              ),
              child: const Icon(
                Icons.refresh_rounded,
                size: 26,
                color: ink,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _chapterButton(EdgeInsets edge) => ValueListenableBuilder<Duration>(
    valueListenable: playhead,
    builder: (context, at, _) {
      final action = chapterActionAt(at, chapters, autoSkip: autoSkip);
      if (action == null) return const SizedBox.shrink();
      return Positioned(
        right: 20 + edge.right,
        bottom: (controls ? 196 : 36) + edge.bottom,
        child: FocusTile(
          focusNode: skipFocus,
          radius: 999,
          ringColor: Colors.white,
          onTap: () {
            skippedChapters.add(action.chapter.start.inMilliseconds);
            seekTo(action.target);
            showHint(Icons.skip_next_rounded);
          },
          child: Semantics(
            button: true,
            label: action.label,
            child: Container(
              width: 50,
              height: 50,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: .72),
                border: Border.all(
                  color: Colors.white.withValues(alpha: .28),
                ),
              ),
              child: const Icon(
                Icons.skip_next_rounded,
                size: 26,
                color: Colors.white,
              ),
            ),
          ),
        ),
      );
    },
  );
}
