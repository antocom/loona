import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chrome_cast/flutter_chrome_cast.dart';
import 'catalog.dart';

const castInk = Color(0xff0b0d16);
const castPanel = Color(0xff141724);
const castSurface = Color(0xff1b1f30);
const castSurfaceHigh = Color(0xff242941);
const castAccent = Color(0xffb3a0ff);
const castMint = Color(0xff6dded6);
const castText = Color(0xfff3f1fb);
const castMuted = Color(0xffa1a7b8);
const castLine = Color(0x1fffffff);

/// Holds the Google Cast session used by phones. Fire TV and desktop return
/// from [initialize] without touching the Cast SDK.
class CastController extends ChangeNotifier {
  CastController._();
  static final CastController instance = CastController._();

  bool initialized = false;
  bool available = false;
  bool connecting = false;
  bool disconnecting = false;
  String error = '';
  GoogleCastDevice? device;
  GoogleCastSession? session;
  GoggleCastMediaStatus? mediaStatus;
  List<GoogleCastDevice> devices = const [];
  Duration position = Duration.zero;
  Duration castingDuration = Duration.zero;
  String castingTitle = '';
  String castingSubtitle = '';
  Uri? castingPoster;

  EmbyClient? _emby;
  PlaybackPlan? _plan;
  LoonaItem? _item;
  bool _reportedStart = false;
  int _lastReport = -10;
  bool get connected =>
      session?.connectionState == GoogleCastConnectState.connected;

  bool get isPlaying =>
      mediaStatus?.playerState == CastMediaPlayerState.playing;

  String get deviceName =>
      session?.device?.friendlyName ?? device?.friendlyName ?? 'TV';

  Future<void> initialize({required bool tv}) async {
    if (initialized) return;
    initialized = true;
    if (tv || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    if (Platform.environment['FLUTTER_TEST'] == 'true') return;
    try {
      await GoogleCastContext.instance
          .setSharedInstanceWithOptions(
            GoogleCastOptionsAndroid(
              appId: GoogleCastDiscoveryCriteria.kDefaultApplicationId,
              stopCastingOnAppTerminated: false,
            ),
          )
          .timeout(const Duration(seconds: 8));
      GoogleCastDiscoveryManager.instance.devicesStream.listen((list) {
        devices = list;
        notifyListeners();
      });
      session = GoogleCastSessionManager.instance.currentSession;
      GoogleCastSessionManager.instance.currentSessionStream.listen(_onSession);
      GoogleCastRemoteMediaClient.instance.mediaStatusStream.listen(_onStatus);
      GoogleCastRemoteMediaClient.instance.playerPositionStream.listen((value) {
        position = value;
        _reportProgress();
        notifyListeners();
      });
      available = true;
      notifyListeners();
    } catch (_) {
      available = false;
      notifyListeners();
    }
  }

  Future<void> startDiscovery() async {
    if (!available) return;
    try {
      await GoogleCastDiscoveryManager.instance.startDiscovery(
        activeScan: true,
      );
    } catch (_) {}
  }

  Future<void> stopDiscovery() async {
    if (!available) return;
    try {
      await GoogleCastDiscoveryManager.instance.stopDiscovery();
    } catch (_) {}
  }

  void _onSession(GoogleCastSession? value) {
    final wasConnected = connected;
    session = value;
    final nextDevice = value?.device;
    if (nextDevice != null) device = nextDevice;
    if (wasConnected && !connected) {
      _finishCasting(reportStop: true);
    }
    notifyListeners();
  }

  void _onStatus(GoggleCastMediaStatus? status) {
    mediaStatus = status;
    if (status != null &&
        status.playerState == CastMediaPlayerState.idle &&
        _reportedStart) {
      _finishCasting(reportStop: true);
    }
    notifyListeners();
  }

  Future<bool> connect(GoogleCastDevice target) async {
    if (!available) return false;
    connecting = true;
    error = '';
    notifyListeners();
    try {
      final started = await GoogleCastSessionManager.instance
          .startSessionWithDevice(target);
      if (!started) {
        error = 'Connessione non riuscita.';
        return false;
      }
      final ok = await _waitForConnection();
      if (!ok) {
        error = 'Il dispositivo non ha risposto.';
        return false;
      }
      device = GoogleCastSessionManager.instance.currentSession?.device ?? target;
      return true;
    } catch (_) {
      error = 'Connessione non riuscita.';
      return false;
    } finally {
      connecting = false;
      notifyListeners();
    }
  }

  Future<bool> _waitForConnection() {
    if (connected) return Future<bool>.value(true);
    final completer = Completer<bool>();
    StreamSubscription<GoogleCastSession?>? sub;
    Timer? timer;
    sub = GoogleCastSessionManager.instance.currentSessionStream.listen((value) {
      if (value?.connectionState == GoogleCastConnectState.connected &&
          !completer.isCompleted) {
        completer.complete(true);
      }
    });
    timer = Timer(const Duration(seconds: 15), () {
      if (!completer.isCompleted) completer.complete(connected);
    });
    return completer.future.whenComplete(() {
      sub?.cancel();
      timer?.cancel();
    });
  }

  Future<void> playMedia({
    required EmbyClient emby,
    required LoonaItem item,
    required PlaybackPlan plan,
    String subtitle = '',
    Duration start = Duration.zero,
  }) async {
    if (!available || !connected) {
      throw Exception('Nessun dispositivo collegato.');
    }
    _emby = emby;
    _item = item;
    _plan = plan;
    castingTitle = item.title;
    castingSubtitle = subtitle;
    castingDuration = item.duration > 0
        ? Duration(seconds: item.duration.round())
        : Duration.zero;
    castingPoster = _poster(emby, item);
    position = start;
    _lastReport = -10;
    _reportedStart = false;
    error = '';
    notifyListeners();
    final hls = plan.url.path.toLowerCase().endsWith('.m3u8');
    final info = GoogleCastMediaInformation(
      contentId: item.id,
      streamType: CastMediaStreamType.buffered,
      contentType: hls ? 'application/x-mpegURL' : 'video/mp4',
      contentUrl: plan.url,
      duration: castingDuration > Duration.zero ? castingDuration : null,
      metadata: GoogleCastMovieMediaMetadata(
        title: item.title,
        subtitle: subtitle.isEmpty ? null : subtitle,
        images: castingPoster == null
            ? null
            : [
                GoogleCastImage(
                  url: castingPoster!,
                  width: 600,
                  height: 900,
                ),
              ],
      ),
    );
    try {
      await GoogleCastRemoteMediaClient.instance.loadMedia(
        info,
        autoPlay: true,
        playPosition: start,
      );
      _reportedStart = true;
      _report('Sessions/Playing');
    } catch (_) {
      _finishCasting(reportStop: false);
      rethrow;
    }
    notifyListeners();
  }

  Uri? _poster(EmbyClient emby, LoonaItem item) {
    final image = emby.image(item, 'Primary');
    if (image == null) return null;
    if (item.external || emby.token.isEmpty) return image;
    return image.replace(
      queryParameters: {...image.queryParameters, 'api_key': emby.token},
    );
  }

  Future<void> togglePlay() async {
    if (!available) return;
    final remote = GoogleCastRemoteMediaClient.instance;
    try {
      if (isPlaying) {
        await remote.pause();
      } else {
        await remote.play();
      }
      _reportProgress(force: true);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> seekTo(Duration target) async {
    if (!available) return;
    var next = target < Duration.zero ? Duration.zero : target;
    if (castingDuration > Duration.zero && next > castingDuration) {
      next = castingDuration;
    }
    try {
      await GoogleCastRemoteMediaClient.instance.seek(
        GoogleCastMediaSeekOption(position: next),
      );
      position = next;
      _reportProgress(force: true);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> stopCasting() async {
    try {
      await GoogleCastRemoteMediaClient.instance.stop();
    } catch (_) {}
    await disconnect();
  }

  Future<void> disconnect() async {
    disconnecting = true;
    notifyListeners();
    try {
      await GoogleCastSessionManager.instance.endSessionAndStopCasting();
    } catch (_) {}
    _finishCasting(reportStop: true);
    disconnecting = false;
    notifyListeners();
  }

  void _reportProgress({bool force = false}) {
    if (!_reportedStart) return;
    final seconds = position.inSeconds;
    if (!force && seconds - _lastReport < 10) return;
    _lastReport = seconds;
    _report('Sessions/Playing/Progress');
  }

  void _report(String endpoint) {
    final emby = _emby, plan = _plan, item = _item;
    if (emby == null || plan == null || item == null) return;
    unawaited(
      emby
          .post(endpoint, {
            'ItemId': item.id,
            'MediaSourceId': plan.sourceId,
            if (plan.sessionId.isNotEmpty) 'PlaySessionId': plan.sessionId,
            'PositionTicks': position.inMilliseconds * 10000,
            'PlayMethod': plan.method,
            'IsPaused': endpoint == 'Sessions/Playing/Progress' && !isPlaying,
          })
          .then((_) {})
          .catchError((_) {}),
    );
  }

  void _finishCasting({required bool reportStop}) {
    if (reportStop && _reportedStart) _report('Sessions/Playing/Stopped');
    _reportedStart = false;
    _emby = null;
    _plan = null;
    _item = null;
    mediaStatus = null;
    castingTitle = '';
    castingSubtitle = '';
    castingPoster = null;
    castingDuration = Duration.zero;
    position = Duration.zero;
    _lastReport = -10;
  }
}

Future<void> showCastPicker(
  BuildContext context, {
  Future<void> Function(GoogleCastDevice device)? onPick,
  VoidCallback? onCastCurrent,
  String? currentTitle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: castSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => CastPickerSheet(
      onPick: onPick,
      onCastCurrent: onCastCurrent,
      currentTitle: currentTitle,
    ),
  );
}

class CastPickerSheet extends StatefulWidget {
  final Future<void> Function(GoogleCastDevice device)? onPick;
  final VoidCallback? onCastCurrent;
  final String? currentTitle;
  const CastPickerSheet({
    super.key,
    this.onPick,
    this.onCastCurrent,
    this.currentTitle,
  });
  @override
  State<CastPickerSheet> createState() => _CastPickerSheetState();
}

class _CastPickerSheetState extends State<CastPickerSheet> {
  final cast = CastController.instance;

  @override
  void initState() {
    super.initState();
    cast.startDiscovery();
  }

  @override
  void dispose() {
    cast.stopDiscovery();
    super.dispose();
  }

  Future<void> pick(GoogleCastDevice device) async {
    if (cast.connecting) return;
    final ok = await cast.connect(device);
    if (!mounted) return;
    if (!ok) return;
    if (widget.onPick != null) {
      Navigator.pop(context);
      await widget.onPick!(device);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> castCurrent() async {
    final action = widget.onCastCurrent;
    if (action == null) return;
    Navigator.pop(context);
    action();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: AnimatedBuilder(
        animation: cast,
        builder: (context, _) {
          final devices = cast.devices;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              16 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(Icons.cast_rounded, color: castAccent),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Trasmetti su TV',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: castText,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Chiudi',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                if (!cast.available)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Google Cast non è disponibile su questo dispositivo.',
                      style: TextStyle(color: castMuted, fontSize: 14),
                    ),
                  )
                else ...[
                  if (cast.connected) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: castSurfaceHigh,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: castAccent.withValues(alpha: .4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.cast_connected_rounded,
                                color: castMint,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      cast.deviceName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                        color: castText,
                                      ),
                                    ),
                                    const Text(
                                      'Collegato',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: castMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: cast.disconnecting
                                    ? null
                                    : () => cast.disconnect(),
                                child: const Text('Disconnetti'),
                              ),
                            ],
                          ),
                          if (widget.onCastCurrent != null &&
                              widget.currentTitle != null) ...[
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: castCurrent,
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: Text(
                                'Riproduci "${widget.currentTitle}" sul TV',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                          if (cast.castingTitle.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () {
                                final nav = Navigator.of(context);
                                Navigator.pop(context);
                                nav.push(
                                  MaterialPageRoute(
                                    builder: (_) => const CastPlayerPage(),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.play_circle_outline_rounded),
                              label: const Text('Apri controlli'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Dispositivi sulla rete',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .6,
                      color: castMuted,
                    ),
                  ),
                  if (cast.error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        cast.error,
                        style: const TextStyle(
                          color: Colors.orangeAccent,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  if (devices.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Column(
                        children: const [
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Cerco dispositivi Cast…\nControlla che telefono e TV siano sulla stessa Wi-Fi.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: castMuted, fontSize: 13),
                          ),
                        ],
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final device in devices)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Material(
                                color: castSurfaceHigh,
                                borderRadius: BorderRadius.circular(12),
                                child: ListTile(
                                  leading: Icon(
                                    cast.session?.device?.deviceID ==
                                            device.deviceID
                                        ? Icons.cast_connected_rounded
                                        : Icons.tv_rounded,
                                    color: castAccent,
                                  ),
                                  title: Text(
                                    device.friendlyName,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    device.modelName ?? 'Dispositivo Google Cast',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: castMuted,
                                    ),
                                  ),
                                  trailing: cast.connecting
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.chevron_right_rounded),
                                  onTap: cast.connecting
                                      ? null
                                      : () => pick(device),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 6),
                  Center(
                    child: TextButton.icon(
                      onPressed: () {
                        cast.startDiscovery();
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Cerca di nuovo'),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class CastPlayerPage extends StatelessWidget {
  const CastPlayerPage({super.key});

  String clock(Duration d) {
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${d.inHours}:${pad(d.inMinutes.remainder(60))}:${pad(d.inSeconds.remainder(60))}';
  }

  @override
  Widget build(BuildContext context) {
    final cast = CastController.instance;
    return Scaffold(
      backgroundColor: castInk,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: cast,
          builder: (context, _) {
            final total = cast.castingDuration;
            var current = cast.position;
            if (current > total && total > Duration.zero) current = total;
            final fraction = total > Duration.zero
                ? (current.inMilliseconds / total.inMilliseconds)
                      .clamp(0.0, 1.0)
                      .toDouble()
                : 0.0;
            final status = !cast.connected
                ? 'Trasmissione terminata'
                : cast.mediaStatus?.playerState == CastMediaPlayerState.playing
                ? 'In riproduzione su ${cast.deviceName}'
                : cast.mediaStatus?.playerState == CastMediaPlayerState.paused
                ? 'In pausa su ${cast.deviceName}'
                : 'Caricamento su ${cast.deviceName}…';
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.cast_connected_rounded, color: castMint),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          cast.deviceName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (cast.castingPoster != null)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.network(
                                cast.castingPoster.toString(),
                                width: 170,
                                height: 255,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 170,
                                  height: 255,
                                  color: castSurface,
                                  child: const Icon(
                                    Icons.movie_rounded,
                                    size: 46,
                                    color: castMuted,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 20),
                          Text(
                            cast.castingTitle.isEmpty
                                ? 'Loona'
                                : cast.castingTitle,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: castText,
                            ),
                          ),
                          if (cast.castingSubtitle.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              cast.castingSubtitle,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                color: castMuted,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Text(
                            status,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: cast.connected ? castMint : castMuted,
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (cast.connected) ...[
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                activeTrackColor: castAccent,
                                inactiveTrackColor: Colors.white24,
                                thumbColor: castAccent,
                                overlayColor: castAccent.withValues(alpha: .2),
                              ),
                              child: Slider(
                                value: fraction,
                                onChanged: (value) {
                                  if (total > Duration.zero) {
                                    cast.seekTo(
                                      Duration(
                                        milliseconds:
                                            (value * total.inMilliseconds)
                                                .round(),
                                      ),
                                    );
                                  }
                                },
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    clock(current),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: castMuted,
                                    ),
                                  ),
                                  Text(
                                    clock(total),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: castMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton.filledTonal(
                                  tooltip: 'Indietro 10 s',
                                  onPressed: () => cast.seekTo(
                                    current - const Duration(seconds: 10),
                                  ),
                                  icon: const Icon(Icons.replay_10_rounded),
                                ),
                                const SizedBox(width: 16),
                                IconButton.filled(
                                  tooltip: cast.isPlaying ? 'Pausa' : 'Riproduci',
                                  onPressed: cast.togglePlay,
                                  style: IconButton.styleFrom(
                                    backgroundColor: castAccent,
                                    foregroundColor: castInk,
                                    minimumSize: const Size(66, 66),
                                  ),
                                  icon: Icon(
                                    cast.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 34,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                IconButton.filledTonal(
                                  tooltip: 'Avanti 10 s',
                                  onPressed: () => cast.seekTo(
                                    current + const Duration(seconds: 10),
                                  ),
                                  icon: const Icon(Icons.forward_10_rounded),
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            OutlinedButton.icon(
                              onPressed: cast.stopCasting,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: castText,
                                side: const BorderSide(color: castLine),
                                minimumSize: const Size(0, 46),
                              ),
                              icon: const Icon(Icons.stop_circle_outlined),
                              label: const Text('Ferma trasmissione'),
                            ),
                          ] else
                            FilledButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Chiudi'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
