import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'cast_support.dart';
import 'tv_playback_page.dart';
import 'loona_brand.dart';
import 'catalog.dart';
import 'release_updates.dart';
import 'subtitle_timing.dart';
import 'subtitle_appearance.dart';
import 'video_look.dart';
import 'dialogue_boost.dart';
import 'subtitle_analysis.dart';
import 'subtitle_sync.dart';
import 'smart_playback.dart';
import 'shared_settings.dart';
import 'handoff.dart';
import 'package:url_launcher/url_launcher.dart';

const ink = Color(0xff07080f);
const panel = Color(0xff10121f);
const surface = Color(0xff181b2e);
const surfaceHigh = Color(0xff242843);
const accent = Color(0xffb6a2ff);
const mint = Color(0xff6fe3d8);
const textMain = Color(0xfff5f3ff);
const textMuted = Color(0xff9aa2b8);
const line = Color(0x24ffffff);
const accentGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xffe6ddff), accent, Color(0xff8d79ff)],
);
const glowShadow = BoxShadow(
  color: Color(0x66b6a2ff),
  blurRadius: 26,
  spreadRadius: 1,
  offset: Offset(0, 8),
);
final loonaRoutes = RouteObserver<PageRoute<dynamic>>();

ThemeData loonaTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  const scheme = ColorScheme.dark(
    primary: accent,
    onPrimary: ink,
    secondary: mint,
    onSecondary: ink,
    surface: panel,
    onSurface: textMain,
    outline: Color(0x33ffffff),
  );
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  return base.copyWith(
    scaffoldBackgroundColor: ink,
    colorScheme: scheme,
    canvasColor: panel,
    focusColor: accent.withValues(alpha: .25),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textTheme: base.textTheme
        .apply(bodyColor: textMain, displayColor: textMain)
        .copyWith(
          bodyMedium: const TextStyle(
            fontSize: 14,
            height: 1.35,
            color: textMain,
          ),
          titleLarge: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -.2,
            color: textMain,
          ),
        ),
    iconTheme: const IconThemeData(color: textMain),
    appBarTheme: const AppBarTheme(
      backgroundColor: ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -.2,
        color: textMain,
      ),
    ),
    dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: accent,
      linearTrackColor: Color(0x22b3a0ff),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(Colors.white.withValues(alpha: .22)),
      thickness: const WidgetStatePropertyAll(5),
      radius: const Radius.circular(4),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 24,
      shadowColor: Colors.black,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: line),
      ),
      titleTextStyle: const TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w800,
        letterSpacing: -.3,
        color: textMain,
      ),
      contentTextStyle: const TextStyle(
        fontSize: 14,
        height: 1.5,
        color: textMuted,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: line),
      ),
      textStyle: const TextStyle(
        color: textMain,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: ink,
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
        shape: rounded,
        textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: textMain,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: panel,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      labelStyle: const TextStyle(color: textMuted),
      floatingLabelStyle: const TextStyle(color: accent),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: accent, width: 1.6),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: surfaceHigh,
      contentTextStyle: const TextStyle(color: textMain, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

const tvCanvasWidth = 1280.0;
const tvCanvasHeight = 720.0;

/// True while the native TV video surface is on screen: the player draws the
/// video at the real screen size and scales only its Flutter controls.
final ValueNotifier<bool> tvFullscreenVideo = ValueNotifier(false);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  var tv = false;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      tv =
          await const MethodChannel(
            'com.antocom.loona/device',
          ).invokeMethod<bool>('isTelevision') ??
          false;
    } catch (_) {
      tv = false;
    }
  }
  runApp(LoonaApp(tv: tv));
}

class LoonaApp extends StatelessWidget {
  final bool tv;
  const LoonaApp({super.key, this.tv = false});
  @override
  Widget build(BuildContext context) => MaterialApp(
    shortcuts: {
      ...WidgetsApp.defaultShortcuts,
      const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
      const SingleActivator(LogicalKeyboardKey.gameButtonA):
          const ActivateIntent(),
    },
    title: 'Loona',
    navigatorObservers: [loonaRoutes],
    debugShowCheckedModeBanner: false,
    theme: loonaTheme(),
    builder: (context, child) {
      if (!tv || child == null) return child ?? const SizedBox.shrink();
      // TV screens report different logical sizes (960x540 on 1080p sets,
      // 1920x1080 on 4K sets). Always lay out on the same 1280x720 canvas
      // and scale it uniformly, so every TV gets the same proportions.
      // The native video player runs on the real screen and scales its own
      // Flutter controls instead.
      return ValueListenableBuilder<bool>(
        valueListenable: tvFullscreenVideo,
        builder: (context, fullscreen, _) {
          if (fullscreen) return child;
          return ColoredBox(
            color: ink,
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: tvCanvasWidth,
                height: tvCanvasHeight,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: const Size(tvCanvasWidth, tvCanvasHeight),
                  ),
                  child: child,
                ),
              ),
            ),
          );
        },
      );
    },
    home: const LibraryPage(),
  );
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> with WidgetsBindingObserver {
  final emby = EmbyClient();
  final address = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  List<LoonaItem> items = [];
  String section = 'Home', error = '';
  bool busy = false, connected = false, restoring = true;
  static const sessionStorage = FlutterSecureStorage();
  static const sessionKey = 'emby.session';
  bool tv = false;
  bool themeEnabled = true;
  double themeVolume = 0.6;
  String navigationLayout = 'automatic';
  List<String> savedServers = [];
  final updates = ReleaseUpdates();
  Timer? updateTimer;
  String? notifiedTag;
  String? pendingApkPath;
  Uri? pendingApkUrl;
  Uri? pendingPageUrl;
  bool checkingUpdates = false;
  HandoffState? handoff;
  String handoffDeviceIdValue = '';
  int? dismissedHandoff;
  Timer? handoffTimer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    loadPreferences();
    WidgetsBinding.instance.addPostFrameCallback((_) => checkUpdates());
    updateTimer = Timer.periodic(
      const Duration(hours: 6),
      (_) => checkUpdates(),
    );
    handoffTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => pollHandoff(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      checkUpdates();
      retryPendingInstall();
      unawaited(pollHandoff());
      if (connected && items.isEmpty && !busy) refreshLibrary();
    }
  }

  Future<void> retryPendingInstall() async {
    final path = pendingApkPath;
    if (path == null || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final outcome = await const MethodChannel('com.antocom.loona/device')
          .invokeMethod<String>('installApk', {
            'path': path,
            'requestPermission': false,
          });
      if (outcome == 'started') pendingApkPath = null;
      if (outcome == 'signature_mismatch') {
        pendingApkPath = null;
        await showSignatureMismatchDialog(
          pendingApkUrl ??
              Uri.parse('https://github.com/antocom/loona/releases/latest'),
          pendingPageUrl ??
              Uri.parse('https://github.com/antocom/loona/releases/latest'),
        );
      }
    } catch (_) {
      // The install dialog stays available from the update notice.
    }
  }

  Future<void> showSignatureMismatchDialog(Uri apkUrl, Uri pageUrl) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Serve una reinstallazione'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: Text(
              'Questa versione ha una firma diversa da quella installata, quindi Android non la può sostituire da solo.\n\n'
              'Su Fire TV o Sony Bravia disinstalla Loona, poi installa di nuovo $loonaApkAsset con Downloader usando questo link:\n\n'
              '$apkUrl\n\n'
              'Da questa versione in poi gli aggiornamenti interni funzionano.',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: apkUrl.toString()));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('Copia link'),
          ),
          FilledButton(
            onPressed: () async {
              await launchUrl(apkUrl, mode: LaunchMode.externalApplication);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('Apri download'),
          ),
        ],
      ),
    );
  }

  Future<void> checkUpdates({bool manual = false}) async {
    if (checkingUpdates) return;
    checkingUpdates = true;
    try {
      final release = await updates.check(manual: manual);
      if (!mounted) return;
      if (release != null && (manual || notifiedTag != release.tag)) {
        notifiedTag = release.tag;
        if (ModalRoute.of(context)?.isCurrent != true && !manual) {
          notifiedTag = null;
          return;
        }
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text('Loona ${release.version} disponibile'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480, maxHeight: 350),
              child: SingleChildScrollView(
                child: Text(
                  release.notes.isEmpty
                      ? 'È disponibile una nuova versione di Loona.'
                      : release.notes,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Più tardi'),
              ),
              if ((defaultTargetPlatform == TargetPlatform.android &&
                      (tv
                          ? release.androidBraviaApk != null
                          : release.androidPhoneApk != null)) ||
                  (defaultTargetPlatform == TargetPlatform.windows &&
                      release.windowsZip != null))
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    installUpdate(release);
                  },
                  child: const Text('Aggiorna ora'),
                )
              else ...[
                TextButton(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: release.page.toString()),
                    );
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                  },
                  child: const Text('Copia link'),
                ),
                FilledButton(
                  onPressed: () async {
                    final opened = await launchUrl(
                      release.page,
                      mode: LaunchMode.externalApplication,
                    );
                    if (!opened && dialogContext.mounted) {
                      await Clipboard.setData(
                        ClipboardData(text: release.page.toString()),
                      );
                      if (dialogContext.mounted) Navigator.pop(dialogContext);
                    }
                  },
                  child: const Text('Apri aggiornamento'),
                ),
              ],
            ],
          ),
        );
      } else if (manual) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Loona è aggiornato.')));
      }
    } catch (_) {
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Impossibile verificare gli aggiornamenti. Riprova più tardi.',
            ),
          ),
        );
      }
    } finally {
      checkingUpdates = false;
    }
  }

  Future<void> installUpdate(LoonaRelease release) async {
    final androidAsset = tv
        ? release.androidBraviaApk
        : release.androidPhoneApk;
    final androidUrl = defaultTargetPlatform == TargetPlatform.android
        ? androidAsset
        : null;
    final windowsUrl = release.windowsZip;
    final isAndroid =
        defaultTargetPlatform == TargetPlatform.android && androidUrl != null;
    final isWindows =
        defaultTargetPlatform == TargetPlatform.windows && windowsUrl != null;
    final url = isAndroid ? androidUrl : windowsUrl;
    if (url == null) return;
    const channel = MethodChannel('com.antocom.loona/device');
    final progress = ValueNotifier<double?>(null);
    final status = ValueNotifier<String>('Scarico Loona ${release.version}…');
    var cancelled = false, dialogOpen = true;
    final client = http.Client();
    IOSink? sink;
    if (!mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Aggiornamento a Loona ${release.version}'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ValueListenableBuilder<double?>(
                  valueListenable: progress,
                  builder: (context, value, _) =>
                      LinearProgressIndicator(value: value),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<String>(
                  valueListenable: status,
                  builder: (context, value, _) => Text(value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                cancelled = true;
                dialogOpen = false;
                Navigator.pop(dialogContext);
              },
              child: const Text('Annulla'),
            ),
          ],
        ),
      ),
    );
    try {
      final dir = isAndroid
          ? await channel.invokeMethod<String>('updateCacheDirectory')
          : (await Directory.systemTemp.createTemp('loona-update')).path;
      if (dir == null || dir.isEmpty) {
        throw Exception('Cartella non disponibile');
      }
      final file = File(
        '$dir${Platform.pathSeparator}loona-${release.version}${isAndroid ? '.apk' : '.zip'}',
      );
      if (await file.exists()) await file.delete();
      final response = await client.send(http.Request('GET', url));
      if (response.statusCode != 200) {
        throw Exception('Errore ${response.statusCode}');
      }
      final total = response.contentLength;
      var received = 0;
      sink = file.openWrite();
      await for (final chunk in response.stream) {
        if (cancelled) break;
        sink.add(chunk);
        received += chunk.length;
        if (total != null && total > 0) progress.value = received / total;
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (cancelled) {
        if (await file.exists()) await file.delete();
        return;
      }
      if (isWindows) {
        progress.value = 1;
        status.value = 'Installo Loona ${release.version}…';
        await installWindowsUpdate(dir, file);
        return;
      }
      if (dialogOpen && mounted) {
        dialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      pendingApkPath = file.path;
      pendingApkUrl = url;
      pendingPageUrl = release.page;
      final outcome = await channel.invokeMethod<String>('installApk', {
        'path': file.path,
        'requestPermission': true,
      });
      if (outcome == 'started') pendingApkPath = null;
      if (outcome == 'signature_mismatch') {
        pendingApkPath = null;
        await showSignatureMismatchDialog(url, release.page);
      }
      if (outcome == 'permission' && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Consenti le installazioni da Loona e tocca di nuovo Aggiorna ora.',
            ),
          ),
        );
      }
    } catch (_) {
      if (dialogOpen && mounted) {
        dialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Aggiornamento non riuscito. Controlla la connessione e riprova.',
            ),
          ),
        );
      }
    } finally {
      client.close();
      try {
        await sink?.close();
      } catch (_) {}
    }
  }

  Future<void> installWindowsUpdate(String dir, File archive) async {
    final sep = Platform.pathSeparator;
    final extracted = Directory('$dir${sep}extracted');
    if (await extracted.exists()) await extracted.delete(recursive: true);
    String q(String value) => value.replaceAll("'", "''");
    final command =
        "Expand-Archive -LiteralPath '${q(archive.path)}' "
        "-DestinationPath '${q(extracted.path)}' -Force";
    final result = await Process.run('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-ExecutionPolicy',
      'Bypass',
      '-Command',
      command,
    ]);
    if (result.exitCode != 0) {
      throw Exception('Estrazione non riuscita');
    }
    final currentExe = File(Platform.resolvedExecutable);
    final name = currentExe.uri.pathSegments.last;
    File? nextExe;
    await for (final entity in extracted.list(recursive: true)) {
      if (entity is File && entity.uri.pathSegments.last == name) {
        nextExe = entity;
        break;
      }
    }
    if (nextExe == null) {
      throw Exception('Eseguibile di Loona non trovato nel pacchetto');
    }
    final source = '${nextExe.parent.path}$sep*';
    final script = File('$dir${sep}loona-update.ps1');
    await script.writeAsString(
      "\$ErrorActionPreference = 'Stop'\n"
      'try { Wait-Process -Id $pid -Timeout 60 -ErrorAction SilentlyContinue } catch {}\n'
      'Start-Sleep -Milliseconds 800\n'
      "Copy-Item -Path '${q(source)}' -Destination '${q(currentExe.parent.path)}' -Recurse -Force\n"
      "Start-Process -FilePath '${q(currentExe.path)}'\n"
      "Remove-Item -LiteralPath '${q(dir)}' -Recurse -Force -ErrorAction SilentlyContinue\n",
      flush: true,
    );
    await Process.start('powershell', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-WindowStyle',
      'Hidden',
      '-File',
      script.path,
    ], mode: ProcessStartMode.detached);
    exit(0);
  }

  Future<void> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    themeEnabled = prefs.getBool('seriesThemeEnabled') ?? true;
    themeVolume = prefs.getDouble('seriesThemeVolume') ?? 0.6;
    navigationLayout = prefs.getString('navigationLayout') ?? 'automatic';
    address.text = prefs.getString('server') ?? '';
    savedServers =
        prefs.getStringList('servers') ??
        [if (address.text.isNotEmpty) address.text];
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        tv =
            await const MethodChannel(
              'com.antocom.loona/device',
            ).invokeMethod<bool>('isTelevision') ??
            false;
      } on MissingPluginException {
        /* A non-TV Flutter host. */
      }
    }
    await CastController.instance.initialize(tv: tv);
    if (tv) {
      try {
        final codecs = await const MethodChannel(
          'com.antocom.loona/device',
        ).invokeMapMethod<String, String>('playbackCodecs');
        emby.tvVideoCodecs = codecs?['video'] ?? 'h264';
        emby.tvAudioCodecs = codecs?['audio'] ?? 'aac';
      } on MissingPluginException {
        // Use the conservative default codecs.
      }
      try {
        // Ask the server for sharper backdrops on 4K and 1440p screens.
        final width =
            WidgetsBinding.instance.platformDispatcher.views.first.physicalSize.width;
        emby.backdropImageWidth = width >= 3200
            ? 3840
            : width >= 2000
            ? 2560
            : 1920;
      } catch (_) {
        emby.backdropImageWidth = 1920;
      }
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    handoffDeviceIdValue = await handoffDeviceId();
    await restoreSession();
  }

  Future<void> restoreSession() async {
    try {
      final saved = await sessionStorage.read(key: sessionKey);
      if (saved != null && emby.restore(object(jsonDecode(saved)))) {
        if (!mounted) return;
        SharedSettings.attach(emby);
        unawaited(SharedSettings.sync(emby));
        setState(() {
          connected = true;
          restoring = false;
        });
        await refreshLibrary();
        unawaited(pollHandoff());
        return;
      }
    } catch (_) {
      // The connection form remains available if local storage cannot be read.
    }
    if (mounted) setState(() => restoring = false);
  }

  Future<void> refreshLibrary() async {
    if (!connected) return;
    if (mounted) {
      setState(() {
        busy = true;
        error = '';
      });
    }
    try {
      final result = await emby.items();
      if (mounted) setState(() => items = result);
    } on EmbyHttpError catch (e) {
      if (e.status == 401) {
        try {
          await sessionStorage.delete(key: sessionKey);
        } catch (_) {
          // Continue with the expired session cleared in memory.
        }
        SharedSettings.detach();
        emby.disconnect();
        if (mounted) {
          setState(() {
            connected = false;
            items = [];
            error = e.toString();
          });
        }
      } else if (mounted) {
        setState(() => error = e.toString());
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Server non disponibile. Riprova.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> disconnect() async {
    try {
      await sessionStorage.delete(key: sessionKey);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Impossibile rimuovere la sessione salvata. Riprova.',
            ),
          ),
        );
      }
      return;
    }
    SharedSettings.detach();
    emby.disconnect();
    if (mounted) {
      setState(() {
        connected = false;
        items = [];
        error = '';
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    updateTimer?.cancel();
    handoffTimer?.cancel();
    address.dispose();
    username.dispose();
    password.dispose();
    emby.httpClient.close();
    super.dispose();
  }

  Future<void> connect() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await emby.login(address.text, username.text, password.text);
      SharedSettings.attach(emby);
      final session = emby.session;
      if (session != null) {
        try {
          await sessionStorage.write(
            key: sessionKey,
            value: jsonEncode(session),
          );
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Impossibile ricordare la sessione su questo dispositivo.',
                ),
              ),
            );
          }
        }
      }
      final prefs = await SharedPreferences.getInstance();
      final server = address.text.trim();
      await prefs.setString('server', server);
      savedServers = [
        server,
        ...savedServers.where((s) => s != server),
      ].take(10).toList();
      await prefs.setStringList('servers', savedServers);
      password.clear();
      unawaited(SharedSettings.sync(emby));
      if (mounted) {
        setState(() {
          connected = true;
          section = 'Home';
        });
      }
      await refreshLibrary();
      unawaited(pollHandoff());
    } catch (e) {
      if (!connected) {
        SharedSettings.detach();
        emby.disconnect();
      }
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<LoonaItem> get visible {
    if (section == 'Film') {
      return items.where((e) => e.type == 'Movie').toList();
    }
    if (section == 'Serie TV') {
      return items.where((e) => e.type == 'Series').toList();
    }
    return items.where((e) => e.type == 'Movie' || e.type == 'Series').toList();
  }

  List<LoonaItem> get continueWatching =>
      items
          .where(
            (item) =>
                item.resume > 0 &&
                !item.watched &&
                (item.type == 'Movie' || item.type == 'Episode'),
          )
          .toList()
        ..sort((a, b) {
          final aDate =
              DateTime.tryParse(
                text(object(a.raw['UserData'])['LastPlayedDate']),
              ) ??
              DateTime(0);
          final bDate =
              DateTime.tryParse(
                text(object(b.raw['UserData'])['LastPlayedDate']),
              ) ??
              DateTime(0);
          return bDate.compareTo(aDate);
        });

  List<LoonaItem> get latestMovies => _latestAdded('Movie');

  List<LoonaItem> get latestSeries => _latestAdded('Series');

  List<LoonaItem> _latestAdded(String type) =>
      items.where((item) => item.type == type).toList()..sort(
        (a, b) => (b.dateCreated ?? DateTime(0)).compareTo(
          a.dateCreated ?? DateTime(0),
        ),
      );

  Future<void> pollHandoff() async {
    if (!connected || emby.base == null || emby.token.isEmpty) return;
    try {
      final data = await emby.get(handoffPath, {
        'userId': emby.userId,
        'client': 'Loona',
      });
      final prefs = <String, String>{};
      final raw = data['CustomPrefs'];
      if (raw is Map) {
        for (final entry in raw.entries) {
          final value = '${entry.value ?? ''}';
          if (value.isNotEmpty) prefs['${entry.key}'] = value;
        }
      }
      if (handoffDeviceIdValue.isEmpty) {
        handoffDeviceIdValue = await handoffDeviceId();
      }
      final state = HandoffState.fromPrefs(prefs);
      final active =
          state != null &&
              state.activeFor(
                currentDeviceId: handoffDeviceIdValue,
                now: DateTime.now(),
              ) &&
              !state.isFinished()
          ? state
          : null;
      if (!mounted) return;
      final current = handoff;
      if (active?.itemId != current?.itemId ||
          active?.updatedAt != current?.updatedAt ||
          active?.position != current?.position ||
          active?.playing != current?.playing) {
        setState(() => handoff = active);
      }
    } catch (_) {
      // Handoff is best effort and never blocks the library.
    }
  }

  Future<void> resumeHandoff(HandoffState state) async {
    try {
      final raw = await emby.get('Users/${emby.userId}/Items/${state.itemId}');
      final item = LoonaItem.emby(object(raw));
      if (!mounted) return;
      setState(() {
        handoff = null;
        dismissedHandoff = state.updatedAt.millisecondsSinceEpoch;
      });
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => playbackScreen(
            item: item,
            emby: emby,
            tv: tv,
            startAt: state.position,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Titolo non disponibile sulla tua libreria.'),
          ),
        );
      }
    }
  }

  Widget handoffBanner(HandoffState state) {
    final stamp = state.updatedAt.millisecondsSinceEpoch;
    final label = [
      state.title,
      if (state.subtitle.isNotEmpty) state.subtitle,
    ].where((part) => part.isNotEmpty).join(' · ');
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: .35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                state.playing
                    ? Icons.cast_connected_rounded
                    : Icons.devices_rounded,
                color: accent,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.playing
                          ? 'In riproduzione su ${state.deviceName}'
                          : 'In pausa su ${state.deviceName}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${handoffClock(state.position)}'
                      '${state.duration > 0 ? ' / ${handoffClock(state.duration)}' : ''}',
                      style: const TextStyle(fontSize: 12, color: textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => setState(() => dismissedHandoff = stamp),
                child: const Text('Chiudi'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: () => unawaited(resumeHandoff(state)),
                child: const Text('Riprendi qui'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// TV handoff card shown inside the Home list: it never covers the hero
  /// and its buttons are reachable with the remote through normal traversal.
  Widget tvHandoffBanner(HandoffState state) {
    final stamp = state.updatedAt.millisecondsSinceEpoch;
    final label = [
      state.title,
      if (state.subtitle.isNotEmpty) state.subtitle,
    ].where((part) => part.isNotEmpty).join(' · ');
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: .35)),
      ),
      child: Row(
        children: [
          Icon(
            state.playing
                ? Icons.cast_connected_rounded
                : Icons.devices_rounded,
            color: accent,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  state.playing
                      ? 'In riproduzione su ${state.deviceName}'
                      : 'In pausa su ${state.deviceName}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${handoffClock(state.position)}'
                  '${state.duration > 0 ? ' / ${handoffClock(state.duration)}' : ''}',
                  style: const TextStyle(fontSize: 12, color: textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          FocusTile(
            radius: 10,
            ringColor: Colors.white,
            onTap: () => setState(() => dismissedHandoff = stamp),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                'Chiudi',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          FocusTile(
            radius: 10,
            ringColor: Colors.white,
            onTap: () => unawaited(resumeHandoff(state)),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                gradient: accentGradient,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withValues(alpha: .35),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.play_arrow_rounded, size: 18, color: ink),
                  SizedBox(width: 4),
                  Text(
                    'Riprendi qui',
                    style: TextStyle(
                      color: ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> openLink() async {
    final input = await showDialog<String>(
      context: context,
      builder: (_) => const RemoteTextEditor(
        label: 'Link video diretto (MP4, HLS, WebDAV)',
        initial: '',
        secret: false,
      ),
    );
    final value = input?.trim() ?? '';
    if (!mounted || value.isEmpty) return;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inserisci un link HTTP o HTTPS valido.')),
      );
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final recent = prefs.getStringList('recentLinks') ?? const <String>[];
    await prefs.setStringList(
      'recentLinks',
      [value, ...recent.where((entry) => entry != value)].take(10).toList(),
    );
    if (!mounted) return;
    final name = uri.pathSegments.isNotEmpty && uri.pathSegments.last.isNotEmpty
        ? Uri.decodeComponent(uri.pathSegments.last)
        : uri.host;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => playbackScreen(
          item: LoonaItem(
            id: 'link:${uri.host}',
            title: name,
            type: 'Video',
            external: true,
            raw: {'streamUrl': value},
          ),
          emby: emby,
          tv: tv,
        ),
      ),
    );
  }

  Future<void> showPhoneMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (label, icon, value) in [
              ('Aggiornamenti', Icons.system_update_alt_rounded, 'updates'),
              ('Apri link', Icons.link_rounded, 'link'),
              ('Cataloghi', Icons.movie_edit, 'catalogs'),
              ('Preferenze', Icons.settings_rounded, 'preferences'),
              ('Aggiorna libreria', Icons.refresh_rounded, 'refresh'),
              ('Disconnetti', Icons.logout_rounded, 'disconnect'),
            ])
              ListTile(
                leading: Icon(icon, size: 22, color: accent),
                title: Text(label, style: const TextStyle(fontSize: 15)),
                onTap: () => Navigator.pop(sheetContext, value),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Text(
                'Loona v$loonaVersion',
                style: TextStyle(fontSize: 11, color: Color(0x80a1a7b8)),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'updates':
        await checkUpdates(manual: true);
      case 'link':
        await openLink();
      case 'catalogs':
        await showCatalogs();
      case 'preferences':
        await showPreferences();
      case 'refresh':
        if (!busy) await refreshLibrary();
      case 'disconnect':
        await disconnect();
    }
  }

  Future<void> showTvMenu() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Altro'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (label, icon, value) in [
                ('Aggiornamenti', Icons.system_update_alt_rounded, 'updates'),
                ('Apri link', Icons.link_rounded, 'link'),
                ('Cataloghi', Icons.movie_edit, 'catalogs'),
                ('Aggiorna libreria', Icons.refresh_rounded, 'refresh'),
                ('Disconnetti', Icons.logout_rounded, 'disconnect'),
              ])
                FocusTile(
                  radius: 10,
                  onTap: () => Navigator.pop(dialogContext, value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        Icon(icon, size: 20, color: textMuted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            label,
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'updates':
        await checkUpdates(manual: true);
      case 'link':
        await openLink();
      case 'catalogs':
        await showCatalogs();
      case 'refresh':
        if (!busy) await refreshLibrary();
      case 'disconnect':
        await disconnect();
    }
  }

  Future<void> showPreferences() async {
    var selectedLayout = navigationLayout;
    var selectedTheme = themeEnabled;
    var selectedVolume = themeVolume;
    Widget dialogButton(
      String label,
      VoidCallback onTap, {
      bool primary = false,
    }) => FocusTile(
      radius: 12,
      ringColor: primary ? Colors.white : accent,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: primary ? accent : surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: primary ? Colors.transparent : line),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: primary ? ink : textMain,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
    );
    final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
        title: const Text('Preferenze'),
        content: SizedBox(
          width: 480,
          height: 400,
          child: StatefulBuilder(
            builder: (context, refresh) => ListView(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text(
                    'Layout navigazione',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .6,
                      color: textMuted,
                    ),
                  ),
                ),
                for (final (value, label) in [
                  ('automatic', 'Automatico'),
                  ('sidebar', 'Menu laterale'),
                  ('top', 'Menu superiore'),
                ])
                  FocusTile(
                    autofocus: value == selectedLayout,
                    selected: value == selectedLayout,
                    radius: 11,
                    focusScale: 1.015,
                    onTap: () => refresh(() => selectedLayout = value),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            value == selectedLayout
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 20,
                            color: value == selectedLayout ? accent : textMuted,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontWeight: value == selectedLayout
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text(
                    'Audio',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .6,
                      color: textMuted,
                    ),
                  ),
                ),
                FocusTile(
                  selected: selectedTheme,
                  radius: 11,
                  focusScale: 1.015,
                  onTap: () => refresh(() => selectedTheme = !selectedTheme),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selectedTheme
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          size: 20,
                          color: selectedTheme ? accent : textMuted,
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text('Riproduci temi delle serie'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.volume_up_rounded,
                        size: 20,
                        color: textMuted,
                      ),
                      Expanded(
                        child: Slider(
                          value: selectedVolume.clamp(0.0, 1.0),
                          label: '${(selectedVolume * 100).round()}%',
                          onChanged: (value) =>
                              refresh(() => selectedVolume = value),
                        ),
                      ),
                      Text(
                        '${(selectedVolume * 100).round()}%',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text(
                    'Volume del tema musicale',
                    style: TextStyle(fontSize: 12, color: textMuted),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    dialogButton('Annulla', () => Navigator.pop(dialogContext)),
                    const SizedBox(width: 8),
                    dialogButton(
                      'Salva',
                      () => Navigator.pop(dialogContext, {
                        'layout': selectedLayout,
                        'theme': selectedTheme,
                        'volume': selectedVolume,
                      }),
                      primary: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('navigationLayout', selectedLayout);
    await prefs.setBool('seriesThemeEnabled', result['theme']! as bool);
    await prefs.setDouble('seriesThemeVolume', result['volume']! as double);
    setState(() {
      navigationLayout = selectedLayout;
      themeEnabled = result['theme']! as bool;
      themeVolume = result['volume']! as double;
    });
    unawaited(SharedSettings.publish());
  }

  Future<void> showCatalogs() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cataloghi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FocusTile(
              autofocus: true,
              radius: 11,
              focusScale: 1.015,
              onTap: () => Navigator.pop(dialogContext, 'radarr'),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                child: Row(
                  children: [
                    Icon(Icons.movie_rounded, size: 20, color: accent),
                    SizedBox(width: 12),
                    Expanded(child: Text('Configura Radarr')),
                    Icon(Icons.chevron_right_rounded, color: textMuted),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            FocusTile(
              radius: 11,
              focusScale: 1.015,
              onTap: () => Navigator.pop(dialogContext, 'sonarr'),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                child: Row(
                  children: [
                    Icon(Icons.tv_rounded, size: 20, color: accent),
                    SizedBox(width: 12),
                    Expanded(child: Text('Configura Sonarr')),
                    Icon(Icons.chevron_right_rounded, color: textMuted),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'radarr') {
      await showRadarrSettings(context);
    } else {
      await showSonarrSettings(context);
    }
  }

  void open(LoonaItem item) {
    final local = item.external
        ? items
              .where((e) => e.imdb.isNotEmpty && e.imdb == item.imdb)
              .firstOrNull
        : null;
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => DetailPage(
              item: local ?? item,
              emby: emby,
              library: items,
              tv: tv,
              themeEnabled: themeEnabled,
              themeVolume: themeVolume,
            ),
          ),
        )
        .then((_) {
          if (mounted) setState(() {});
        });
  }

  @override
  Widget build(BuildContext context) {
    if (restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!connected) {
      return Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -.65),
              radius: 1.3,
              colors: [Color(0xff231f52), Color(0xff0d0e1e), ink],
              stops: [0, .55, 1],
            ),
          ),
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(28, 26, 28, 20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        surface.withValues(alpha: .96),
                        panel.withValues(alpha: .96),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .12),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .5),
                        blurRadius: 40,
                        offset: const Offset(0, 18),
                      ),
                      BoxShadow(
                        color: accent.withValues(alpha: .14),
                        blurRadius: 70,
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: LoonaBrand(markSize: 54, fontSize: 34),
                      ),
                      const SizedBox(height: 8),
                      const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Text(
                          'Connetti il tuo server Emby',
                          style: TextStyle(fontSize: 13, color: textMuted),
                        ),
                      ),
                      const SizedBox(height: 26),
                      if (savedServers.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
                          child: Text(
                            'Server salvati',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .4,
                              color: textMuted,
                            ),
                          ),
                        ),
                        for (final server in savedServers)
                          FocusTile(
                            radius: 11,
                            selected: address.text == server,
                            onTap: () => setState(() => address.text = server),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 9,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.dns_rounded,
                                    size: 19,
                                    color: address.text == server
                                        ? accent
                                        : textMuted,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      server,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 12),
                      ],
                      if (tv) ...[
                        RemoteLoginField(
                          label: 'Indirizzo server',
                          controller: address,
                          autofocus: true,
                        ),
                        const SizedBox(height: 8),
                        RemoteLoginField(
                          label: 'Nome utente',
                          controller: username,
                        ),
                        const SizedBox(height: 8),
                        RemoteLoginField(
                          label: 'Password',
                          controller: password,
                          secret: true,
                        ),
                      ] else ...[
                        TextField(
                          controller: address,
                          autofocus: true,
                          decoration: const InputDecoration(
                            labelText: 'Indirizzo server',
                            prefixIcon: Icon(Icons.dns_rounded, size: 20),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: username,
                          decoration: const InputDecoration(
                            labelText: 'Nome utente',
                            prefixIcon: Icon(Icons.person_outline, size: 20),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: password,
                          obscureText: true,
                          onSubmitted: (_) => connect(),
                          decoration: const InputDecoration(
                            labelText: 'Password',
                            prefixIcon: Icon(Icons.lock_outline, size: 20),
                          ),
                        ),
                      ],
                      if (error.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orangeAccent.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.orangeAccent.withValues(alpha: .35),
                            ),
                          ),
                          child: Text(
                            error,
                            style: const TextStyle(
                              color: Colors.orangeAccent,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: busy ? null : connect,
                          child: Text(
                            busy ? 'Connessione…' : 'Connetti',
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Center(
                        child: TextButton(
                          onPressed: () => checkUpdates(manual: true),
                          child: const Text(
                            'Controlla aggiornamenti',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final phone = !tv && constraints.maxWidth < 700;
          final side =
              !tv &&
              !phone &&
              (navigationLayout == 'sidebar' ||
                  (navigationLayout == 'automatic' &&
                      constraints.maxWidth >= 850));
          final nav = ['Home', 'Film', 'Serie TV'];
          Widget navButton(String name, IconData icon) {
            final active = section == name;
            return FocusTile(
              selected: active,
              radius: 14,
              focusScale: 1.02,
              onTap: () => setState(() => section = name),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.symmetric(
                  horizontal: side ? 12 : 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: active
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            accent.withValues(alpha: .24),
                            accent.withValues(alpha: .06),
                          ],
                        )
                      : null,
                  border: Border.all(
                    color: active
                        ? accent.withValues(alpha: .36)
                        : Colors.transparent,
                  ),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: accent.withValues(alpha: .22),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                                    child: Row(
                      mainAxisSize: side ? MainAxisSize.max : MainAxisSize.min,
                      children: [
                        Icon(icon, size: 20, color: active ? accent : textMuted),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: active ? textMain : textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
              ),
            );
          }

          Widget actionButton(
            String name,
            IconData icon,
            VoidCallback action,
          ) => side
              ? FocusTile(
                  radius: 10,
                  focusScale: 1.02,
                  onTap: action,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Icon(icon, size: 19, color: textMuted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            name,
                            style: const TextStyle(
                              fontSize: 14,
                              color: textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Tooltip(
                  message: name,
                  child: FocusTile(
                    radius: 10,
                    focusScale: 1.06,
                    onTap: action,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(icon, size: 20, color: textMuted),
                    ),
                  ),
                );
          final navigation = side
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(18, 20, 18, 18),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: LoonaBrand(markSize: 36, fontSize: 28),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (int i = 0; i < nav.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: navButton(
                                nav[i],
                                [
                                  Icons.home_rounded,
                                  Icons.movie_rounded,
                                  Icons.tv_rounded,
                                ][i],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Divider(),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          actionButton(
                            'Aggiornamenti',
                            Icons.system_update_alt_rounded,
                            () => checkUpdates(manual: true),
                          ),
                          actionButton(
                            'Cataloghi',
                            Icons.movie_edit,
                            showCatalogs,
                          ),
                          actionButton(
                            'Preferenze',
                            Icons.settings_rounded,
                            showPreferences,
                          ),
                          actionButton(
                            'Aggiorna libreria',
                            Icons.refresh_rounded,
                            () {
                              if (!busy) refreshLibrary();
                            },
                          ),
                          actionButton(
                            'Disconnetti',
                            Icons.logout_rounded,
                            disconnect,
                          ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: Text(
                        'Loona v$loonaVersion',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0x80a1a7b8),
                        ),
                      ),
                    ),
                  ],
                )
              : tv
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: SizedBox(
                    height: 56,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const LoonaBrand(markSize: 30, fontSize: 21),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (int i = 0; i < nav.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: navButton(
                                  nav[i],
                                  [
                                    Icons.home_rounded,
                                    Icons.movie_rounded,
                                    Icons.tv_rounded,
                                  ][i],
                                ),
                              ),
                          ],
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              actionButton(
                                'Preferenze',
                                Icons.settings_rounded,
                                showPreferences,
                              ),
                              actionButton(
                                'Altro',
                                Icons.more_horiz_rounded,
                                showTvMenu,
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'v$loonaVersion',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Color(0x80a1a7b8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : phone
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    color: panel.withValues(alpha: .92),
                    border: Border(bottom: BorderSide(color: line)),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                      child: Row(
                        children: [
                          const LoonaBrand(markSize: 32, fontSize: 24),
                          const Spacer(),
                          AnimatedBuilder(
                            animation: CastController.instance,
                            builder: (context, _) {
                              final cast = CastController.instance;
                              if (!cast.available) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: IconButton(
                                  tooltip: 'Trasmetti su TV',
                                  onPressed: () => showCastPicker(
                                    context,
                                    onPick: (device) async {
                                      if (!mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Collegato a ${device.friendlyName}',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.white.withValues(
                                      alpha: .07,
                                    ),
                                    shape: const CircleBorder(),
                                    side: BorderSide(
                                      color: Colors.white.withValues(
                                        alpha: .12,
                                      ),
                                    ),
                                  ),
                                  icon: Icon(
                                    cast.connected
                                        ? Icons.cast_connected_rounded
                                        : Icons.cast_rounded,
                                    size: 21,
                                    color: cast.connected ? accent : textMain,
                                  ),
                                ),
                              );
                            },
                          ),
                          IconButton(
                            tooltip: 'Altro',
                            onPressed: showPhoneMenu,
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white.withValues(
                                alpha: .07,
                              ),
                              shape: const CircleBorder(),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: .12),
                              ),
                            ),
                            icon: const Icon(
                              Icons.more_horiz_rounded,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const LoonaBrand(markSize: 30, fontSize: 21),
                      const SizedBox(width: 14),
                      for (int i = 0; i < nav.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: navButton(
                            nav[i],
                            [
                              Icons.home_rounded,
                              Icons.movie_rounded,
                              Icons.tv_rounded,
                            ][i],
                          ),
                        ),
                      const Spacer(),
                      ...[
                        actionButton(
                          'Aggiornamenti',
                          Icons.system_update_alt_rounded,
                          () => checkUpdates(manual: true),
                        ),
                        actionButton(
                          'Cataloghi',
                          Icons.movie_edit,
                          showCatalogs,
                        ),
                        actionButton(
                          'Preferenze',
                          Icons.settings_rounded,
                          showPreferences,
                        ),
                        actionButton(
                          'Aggiorna libreria',
                          Icons.refresh_rounded,
                          () {
                            if (!busy) refreshLibrary();
                          },
                        ),
                        actionButton(
                          'Disconnetti',
                          Icons.logout_rounded,
                          disconnect,
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'v$loonaVersion',
                          style: TextStyle(
                            fontSize: 10,
                            color: Color(0x80a1a7b8),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
          final handoffVisible =
              section == 'Home' &&
              handoff != null &&
              dismissedHandoff !=
                  handoff!.updatedAt.millisecondsSinceEpoch;
          final grid = LibraryGrid(
            items: visible,
            title: section,
            emby: emby,
            open: open,
            tv: tv,
            loading: busy,
            header: tv && handoffVisible
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: tvHandoffBanner(handoff!),
                    ),
                  )
                : null,
            continueWatching: section == 'Home' ? continueWatching : const [],
            latestMovies: section == 'Home' ? latestMovies : const [],
            latestSeries: section == 'Home' ? latestSeries : const [],
          );
          final content = Column(
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 10,
                  ),
                  color: Colors.orangeAccent.withValues(alpha: .12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 18,
                        color: Colors.orangeAccent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          error,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.orangeAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (section == 'Home' &&
                  handoff != null &&
                  dismissedHandoff != handoff!.updatedAt.millisecondsSinceEpoch)
                handoffBanner(handoff!),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  child: KeyedSubtree(
                    key: ValueKey('section-$section'),
                    child: grid,
                  ),
                ),
              ),
            ],
          );
          if (tv) {
            final topPad = MediaQuery.paddingOf(context).top;
            return Stack(
              children: [
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: KeyedSubtree(
                      key: ValueKey('section-$section'),
                      child: grid,
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xf20b0d16),
                          Color(0xb30b0d16),
                          Color(0x000b0d16),
                        ],
                        stops: [0, .72, 1],
                      ),
                    ),
                    child: SafeArea(bottom: false, child: navigation),
                  ),
                ),
                if (busy)
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                if (error.isNotEmpty)
                  Positioned(
                    top: topPad + 62,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 720),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xe61b1f30),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.orangeAccent.withValues(alpha: .4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline,
                              size: 18,
                              color: Colors.orangeAccent,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                error,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.orangeAccent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }
          if (phone) {
            final phoneNav = SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.15,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          surface.withValues(alpha: .94),
                          panel.withValues(alpha: .97),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: line),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .55),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                        BoxShadow(
                          color: accent.withValues(alpha: .12),
                          blurRadius: 36,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        for (int i = 0; i < nav.length; i++)
                          Expanded(
                            child: FocusTile(
                              radius: 20,
                              focusScale: 1.0,
                              onTap: () => setState(() => section = nav[i]),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOutCubic,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  gradient: section == nav[i]
                                      ? LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            accent.withValues(alpha: .30),
                                            accent.withValues(alpha: .10),
                                          ],
                                        )
                                      : null,
                                  border: Border.all(
                                    color: section == nav[i]
                                        ? accent.withValues(alpha: .46)
                                        : Colors.transparent,
                                  ),
                                  boxShadow: section == nav[i]
                                      ? [
                                          BoxShadow(
                                            color: accent.withValues(
                                              alpha: .26,
                                            ),
                                            blurRadius: 18,
                                            offset: const Offset(0, 4),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        [
                                          Icons.home_rounded,
                                          Icons.movie_rounded,
                                          Icons.tv_rounded,
                                        ][i],
                                        size: 22,
                                        color: section == nav[i]
                                            ? accent
                                            : textMuted,
                                      ),
                                      const SizedBox(height: 3),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          nav[i],
                                          maxLines: 1,
                                          softWrap: false,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            height: 1.1,
                                            fontWeight: section == nav[i]
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: section == nav[i]
                                                ? textMain
                                                : textMuted,
                                          ),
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
                ),
              ),
            );
            return DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xff13152a), ink],
                ),
              ),
              child: Column(
                children: [
                  navigation,
                  Expanded(child: content),
                  phoneNav,
                ],
              ),
            );
          }
          return side
              ? Row(
                  children: [
                    Container(
                      width: 232,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [panel, Color(0xff0a0b15)],
                        ),
                        border: Border(right: BorderSide(color: line)),
                      ),
                      child: navigation,
                    ),
                    Expanded(child: content),
                  ],
                )
              : Column(
                  children: [
                    DecoratedBox(
                      decoration: const BoxDecoration(
                        color: panel,
                        border: Border(bottom: BorderSide(color: line)),
                      ),
                      child: SafeArea(bottom: false, child: navigation),
                    ),
                    Expanded(child: content),
                  ],
                );
        },
      ),
    );
  }
}

class RemoteLoginField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool secret, autofocus;
  const RemoteLoginField({
    super.key,
    required this.label,
    required this.controller,
    this.secret = false,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => FocusTile(
          autofocus: autofocus,
          onTap: () async {
            final result = await showDialog<String>(
              context: context,
              builder: (_) => RemoteTextEditor(
                label: label,
                initial: controller.text,
                secret: secret,
              ),
            );
            if (result != null) controller.text = result;
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    secret ? Icons.lock_outline : Icons.edit_rounded,
                    size: 18,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(fontSize: 12, color: textMuted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value.text.isEmpty
                            ? 'Premi OK per inserire'
                            : secret
                            ? '••••••'
                            : value.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          color: value.text.isEmpty ? textMuted : textMain,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class RemoteTextEditor extends StatefulWidget {
  final String label, initial;
  final bool secret;
  const RemoteTextEditor({
    super.key,
    required this.label,
    required this.initial,
    required this.secret,
  });
  @override
  State<RemoteTextEditor> createState() => _RemoteTextEditorState();
}

class _RemoteTextEditorState extends State<RemoteTextEditor> {
  late final TextEditingController edit = TextEditingController(
    text: widget.initial,
  );
  @override
  void dispose() {
    edit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.label),
    content: TextField(
      controller: edit,
      autofocus: true,
      obscureText: widget.secret,
      keyboardType: widget.label == 'Indirizzo server'
          ? TextInputType.url
          : TextInputType.text,
      textInputAction: TextInputAction.done,
      onSubmitted: (value) => Navigator.pop(context, value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, edit.text),
        child: const Text('Conferma'),
      ),
    ],
  );
}

class FocusTile extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onFocus;
  final bool selected, autofocus;
  final FocusNode? focusNode;
  final double radius, focusScale;
  final Color ringColor;
  const FocusTile({
    super.key,
    required this.child,
    required this.onTap,
    this.onFocus,
    this.selected = false,
    this.autofocus = false,
    this.focusNode,
    this.radius = 12,
    this.focusScale = 1.03,
    this.ringColor = accent,
  });
  @override
  State<FocusTile> createState() => _FocusTileState();
}

class _FocusTileState extends State<FocusTile> {
  bool focused = false, hovered = false;

  void focusChanged(bool value) {
    final keyboard =
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    setState(() => focused = value && keyboard);
    if (!value) return;
    widget.onFocus?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal();
    });
  }

  /// Scrolls each enclosing list only when the focused tile is outside the
  /// visible area, keeping it centered in horizontal rows and with a margin
  /// in the page.
  void _reveal() {
    final target = context.findRenderObject();
    if (target is! RenderBox || !target.attached) return;
    RenderObject? node = target.parent;
    while (node != null) {
      if (node is RenderAbstractViewport && node is RenderViewportBase) {
        final offset = node.offset;
        if (offset is ScrollPosition &&
            offset.hasViewportDimension &&
            offset.hasPixels) {
          final horizontal = offset.axis == Axis.horizontal;
          final reveal = node.getOffsetToReveal(target, 0);
          final extent = horizontal ? target.size.width : target.size.height;
          final viewport = offset.viewportDimension;
          final margin = (viewport * .1).clamp(24.0, 72.0);
          double? desired;
          if (horizontal) {
            desired = reveal.offset - (viewport - extent) / 2;
          } else {
            final start = reveal.offset, end = start + extent;
            final viewStart = offset.pixels, viewEnd = viewStart + viewport;
            if (start < viewStart + margin) {
              desired = start - margin;
            } else if (end > viewEnd - margin) {
              desired = end - viewport + margin;
            }
          }
          if (desired != null) {
            final next = desired.clamp(
              offset.minScrollExtent,
              offset.maxScrollExtent,
            );
            if ((next - offset.pixels).abs() >= 1) {
              offset.animateTo(
                next.toDouble(),
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
              );
            }
          }
        }
      }
      node = node.parent;
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(1),
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!hovered) setState(() => hovered = true);
      },
      onExit: (_) {
        if (hovered) setState(() => hovered = false);
      },
      child: AnimatedScale(
        scale: focused ? widget.focusScale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(widget.radius),
          child: InkWell(
            autofocus: widget.autofocus,
            focusNode: widget.focusNode,
            borderRadius: BorderRadius.circular(widget.radius),
            focusColor: Colors.transparent,
            hoverColor: Colors.transparent,
            highlightColor: Colors.transparent,
            splashColor: Colors.transparent,
            onFocusChange: focusChanged,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(widget.radius),
                boxShadow: [
                  if (focused)
                    BoxShadow(
                      color: widget.ringColor.withValues(alpha: .55),
                      blurRadius: 22,
                      spreadRadius: 2,
                    ),
                  if (focused)
                    BoxShadow(
                      color: widget.ringColor.withValues(alpha: .28),
                      blurRadius: 42,
                      spreadRadius: 6,
                    ),
                  if (!focused && widget.selected)
                    BoxShadow(
                      color: accent.withValues(alpha: .38),
                      blurRadius: 18,
                      spreadRadius: 1,
                    ),
                  if (!focused && !widget.selected && hovered)
                    BoxShadow(
                      color: Colors.white.withValues(alpha: .16),
                      blurRadius: 18,
                      spreadRadius: 1,
                    ),
                ],
              ),
              padding: const EdgeInsets.all(4),
              child: widget.child,
            ),
          ),
        ),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  final String title;
  final EdgeInsets padding;
  const SectionTitle(
    this.title, {
    super.key,
    this.padding = const EdgeInsets.fromLTRB(22, 26, 22, 12),
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Row(
      children: [
        Container(
          width: 3.5,
          height: 20,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [accent, mint],
            ),
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(color: accent.withValues(alpha: .55), blurRadius: 12),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -.35,
            color: textMain,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.white.withValues(alpha: .16),
                  Colors.white.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class LibraryGrid extends StatefulWidget {
  final List<LoonaItem> items;
  final String title;
  final EmbyClient emby;
  final ValueChanged<LoonaItem> open;
  final bool tv;
  final List<LoonaItem> continueWatching;
  final List<LoonaItem> latestMovies, latestSeries;
  final bool loading;
  final Widget? header;
  const LibraryGrid({
    super.key,
    required this.items,
    required this.title,
    required this.emby,
    required this.open,
    required this.tv,
    this.loading = false,
    this.header,
    this.continueWatching = const [],
    this.latestMovies = const [],
    this.latestSeries = const [],
  });
  @override
  State<LibraryGrid> createState() => _LibraryGridState();
}

class _LibraryGridState extends State<LibraryGrid> {
  LoonaItem? focused;

  EmbyClient get emby => widget.emby;
  bool get tv => widget.tv;
  void open(LoonaItem item) => widget.open(item);

  LoonaItem? get heroItem =>
      focused ??
      widget.continueWatching.firstOrNull ??
      widget.latestMovies.firstOrNull ??
      widget.latestSeries.firstOrNull ??
      widget.items.firstOrNull;

  void focusItem(LoonaItem item) {
    if (focused?.id == item.id) return;
    setState(() => focused = item);
  }

  String heroMeta(LoonaItem item) {
    final rating = item.communityRating ?? item.imdbRating;
    final minutes = (item.duration / 60).round();
    final duration = minutes <= 0
        ? ''
        : minutes >= 60
        ? '${minutes ~/ 60}h ${minutes % 60}m'
        : '$minutes min';
    return [
      if (rating != null && rating > 0) '★ ${rating.toStringAsFixed(1)}',
      if (item.year > 0) '${item.year}',
      if (duration.isNotEmpty) duration,
      item.type == 'Series' ? 'Serie TV' : 'Film',
      ...item.genres.take(2),
    ].join('  ·  ');
  }

  Widget tvHero(LoonaItem item, double height) => SizedBox(
    height: height,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Artwork(
          url: emby.image(item, 'Backdrop') ?? emby.image(item, 'Primary'),
          alternate: catalogArtwork(item.imdb, 'background'),
          headers: item.external ? null : emby.headers,
          fallback: const ColoredBox(color: panel),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xe60b0d16), Color(0x8c0b0d16), Color(0x1a0b0d16)],
              stops: [0, .5, 1],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xcc0b0d16),
                Color(0x000b0d16),
                Color(0x000b0d16),
                ink,
              ],
              stops: [0, .3, .68, 1],
            ),
          ),
        ),
        Positioned(
          left: 56,
          right: 56,
          bottom: 28,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.8,
                      height: 1.05,
                      color: textMain,
                      shadows: [
                        Shadow(color: Color(0xcc000000), blurRadius: 18),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    heroMeta(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xffd9d5f2),
                    ),
                  ),
                  if (item.overview.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      item.overview,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.42,
                        color: Color(0xffc7cad8),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  void playHero(LoonaItem item) {
    if (item.external || !['Movie', 'Episode'].contains(item.type)) {
      open(item);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlaybackPage(item: item, emby: emby, tv: false),
      ),
    );
  }

  Widget heroAction(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool primary = false,
  }) => FocusTile(
    radius: 999,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: primary ? accentGradient : null,
        color: primary ? null : Colors.white.withValues(alpha: .10),
        border: Border.all(
          color: Colors.white.withValues(alpha: primary ? .45 : .20),
        ),
        boxShadow: primary ? const [glowShadow] : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: primary ? 22 : 18, color: primary ? ink : textMain),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              fontSize: primary ? 15 : 13.5,
              fontWeight: FontWeight.w700,
              color: primary ? ink : textMain,
            ),
          ),
        ],
      ),
    ),
  );

  Widget phoneHero(LoonaItem item) => SizedBox(
    height: 340,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Artwork(
          url: emby.image(item, 'Backdrop') ?? emby.image(item, 'Primary'),
          alternate: catalogArtwork(item.imdb, 'background'),
          headers: item.external ? null : emby.headers,
          fallback: const ColoredBox(
            color: panel,
            child: Center(
              child: Icon(
                Icons.movie_rounded,
                size: 56,
                color: Color(0x33b6a2ff),
              ),
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x0007080f), Color(0x6607080f), ink],
              stops: [0, .5, 1],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xaa07080f), Color(0x0007080f)],
            ),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .16),
                  ),
                ),
                child: const Text(
                  'IN EVIDENZA',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.3,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.7,
                  height: 1.05,
                  color: textMain,
                  shadows: [Shadow(color: Color(0xcc000000), blurRadius: 16)],
                ),
              ),
              const SizedBox(height: 7),
              Text(
                heroMeta(item),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xffdcd8f5),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  heroAction(
                    Icons.play_arrow_rounded,
                    item.resume > 0 ? 'Riprendi' : 'Riproduci',
                    () => playHero(item),
                    primary: true,
                  ),
                  const SizedBox(width: 10),
                  heroAction(
                    Icons.info_outline_rounded,
                    'Dettagli',
                    () => open(item),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  List<Widget> recentShelf(
    String title,
    List<LoonaItem> values, {
    bool autofocus = false,
  }) {
    if (values.isEmpty) return [];
    final width = tv ? 178.0 : 164.0;
    return [
      SliverToBoxAdapter(
        child: SectionTitle(
          title,
          padding: tv
              ? const EdgeInsets.fromLTRB(44, 18, 44, 10)
              : const EdgeInsets.fromLTRB(22, 26, 22, 12),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: TitleTile.extentHeight(width),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: tv ? 44 : 16),
            itemCount: values.length.clamp(0, 12),
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, index) => SizedBox(
              width: width,
              child: TitleTile(
                item: values[index],
                emby: emby,
                onTap: () => open(values[index]),
                onFocus: tv ? () => focusItem(values[index]) : null,
                autofocus: autofocus && index == 0,
              ),
            ),
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final slivers = _slivers(context);
    if (!tv) return CustomScrollView(slivers: slivers);
    return LayoutBuilder(
      builder: (context, constraints) {
        final heroHeight = (constraints.maxHeight * .5).clamp(320.0, 480.0);
        final current = heroItem;
        return Column(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOut,
              child: current == null
                  ? SizedBox(height: heroHeight)
                  : KeyedSubtree(
                      key: ValueKey('hero-${current.id}'),
                      child: tvHero(current, heroHeight),
                    ),
            ),
            Expanded(child: CustomScrollView(slivers: slivers)),
          ],
        );
      },
    );
  }

  List<Widget> _slivers(BuildContext context) {
    final hero = heroItem;
    return [
      if (!tv && widget.title == 'Home' && hero != null)
        SliverToBoxAdapter(child: phoneHero(hero)),
      if (tv && widget.header != null)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(44, 16, 44, 0),
            child: widget.header,
          ),
        ),
      if (widget.continueWatching.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: SectionTitle(
            'Continua a guardare',
            padding: tv
                ? const EdgeInsets.fromLTRB(44, 18, 44, 10)
                : const EdgeInsets.fromLTRB(22, 26, 22, 12),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: tv ? 170 : 164,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: tv ? 44 : 16),
              itemCount: widget.continueWatching.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, index) => ResumeTile(
                item: widget.continueWatching[index],
                emby: emby,
                onTap: () => open(widget.continueWatching[index]),
                tv: tv,
                autofocus: tv && index == 0,
                onFocus: tv
                    ? () => focusItem(widget.continueWatching[index])
                    : null,
              ),
            ),
          ),
        ),
      ],
      ...recentShelf(
        'Ultimi film aggiunti',
        widget.latestMovies,
        autofocus: tv && widget.continueWatching.isEmpty,
      ),
      ...recentShelf('Ultime serie aggiunte', widget.latestSeries),
      if (widget.items.isEmpty && widget.loading)
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        )
      else ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: tv
                ? const EdgeInsets.fromLTRB(44, 18, 44, 10)
                : const EdgeInsets.fromLTRB(22, 28, 22, 14),
            child: Text(
              widget.title == 'Home' ? 'Esplora la libreria' : widget.title,
              style: TextStyle(
                fontSize: tv ? 21 : 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -.4,
                color: textMain,
              ),
            ),
          ),
        ),
        if (widget.items.isEmpty)
          const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.movie_filter_outlined,
                    size: 52,
                    color: Color(0x66a1a7b8),
                  ),
                  SizedBox(height: 14),
                  Text(
                    'Nessun titolo da mostrare',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: textMuted,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Aggiungi film o serie al server Emby e aggiorna la libreria.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: textMuted),
                  ),
                ],
              ),
            ),
          ),
        )
      else ...[
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: tv ? 44 : 16),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: tv ? 200 : 180,
              mainAxisExtent: TitleTile.extentHeight(tv ? 200 : 180),
              mainAxisSpacing: 6,
              crossAxisSpacing: 10,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) => TitleTile(
                item: widget.items[i],
                emby: emby,
                onTap: () => open(widget.items[i]),
                onFocus: tv ? () => focusItem(widget.items[i]) : null,
                autofocus:
                    tv &&
                    widget.continueWatching.isEmpty &&
                    widget.latestMovies.isEmpty &&
                    widget.latestSeries.isEmpty &&
                    i == 0,
              ),
              childCount: widget.items.length,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ],
    ];
  }
}

class ResumeTile extends StatelessWidget {
  final LoonaItem item;
  final EmbyClient emby;
  final VoidCallback onTap;
  final VoidCallback? onFocus;
  final bool tv, autofocus;
  const ResumeTile({
    super.key,
    required this.item,
    required this.emby,
    required this.onTap,
    required this.tv,
    this.onFocus,
    this.autofocus = false,
  });

  String get remainingLabel {
    final remaining = item.duration > item.resume
        ? item.duration - item.resume
        : 0.0;
    final minutes = (remaining / 60).round();
    if (minutes <= 0) return 'Riprendi';
    if (minutes < 60) return '$minutes min rimasti';
    final hours = minutes ~/ 60, rest = minutes % 60;
    return rest == 0 ? '${hours}h rimasti' : '${hours}h ${rest}m rimasti';
  }

  @override
  Widget build(BuildContext context) {
    final fraction = item.duration > 0
        ? (item.resume / item.duration).clamp(0.0, 1.0).toDouble()
        : 0.0;
    return SizedBox(
      width: tv ? 262 : 222,
      child: FocusTile(
        radius: 18,
        onTap: onTap,
        onFocus: onFocus,
        autofocus: autofocus,
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [surface, panel],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: line),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: SizedBox(
                  width: tv ? 88 : 74,
                  height: tv ? 124 : 110,
                  child: Artwork(
                    url: emby.image(item, 'Primary'),
                    headers: emby.headers,
                    alignment: Alignment.topCenter,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        height: 4,
                        child: LayoutBuilder(
                          builder: (_, constraints) => Stack(
                            children: [
                              Container(
                                color: Colors.white.withValues(alpha: .12),
                              ),
                              Container(
                                width: constraints.maxWidth * fraction,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [accent, mint],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.play_arrow_rounded,
                          size: 15,
                          color: accent,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            remainingLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Artwork extends StatelessWidget {
  final Uri? url;
  final Uri? alternate;
  final Map<String, String>? headers;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final Widget fallback;
  const Artwork({
    super.key,
    required this.url,
    this.alternate,
    this.headers,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.fallback = const ColoredBox(
      color: surface,
      child: Center(child: Icon(Icons.movie, color: Color(0x44a1a7b8))),
    ),
  });
  @override
  Widget build(BuildContext context) {
    Widget fade(Widget child, int? frame, bool sync) {
      if (sync) return child;
      return AnimatedOpacity(
        opacity: frame == null ? 0 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        child: child,
      );
    }

    Widget backup() => alternate == null
        ? fallback
        : Image.network(
            alternate.toString(),
            fit: fit,
            alignment: alignment,
            errorBuilder: (_, __, ___) => fallback,
            frameBuilder: (_, child, frame, sync) => fade(child, frame, sync),
          );
    if (url == null) return backup();
    return Image.network(
      url.toString(),
      headers: headers,
      fit: fit,
      alignment: alignment,
      errorBuilder: (_, __, ___) => backup(),
      frameBuilder: (_, child, frame, sync) => fade(child, frame, sync),
      loadingBuilder: (c, child, progress) =>
          progress == null ? child : fallback,
    );
  }
}

class TitleTile extends StatelessWidget {
  static const posterAspect = 2 / 3;
  static const titleHeight = 54.0;
  static const focusChrome = 14.0;

  /// Height of a tile constrained to [width], including the focus padding.
  /// The poster keeps a 2:3 frame and the title always reserves three lines,
  /// so a one-line and a two-line title produce the same card.
  static double extentHeight(double width) {
    final poster = (width - focusChrome) / posterAspect;
    return poster + 8 + titleHeight + focusChrome;
  }

  final LoonaItem item;
  final EmbyClient emby;
  final VoidCallback onTap;
  final VoidCallback? onFocus;
  final bool autofocus;
  const TitleTile({
    super.key,
    required this.item,
    required this.emby,
    required this.onTap,
    this.onFocus,
    this.autofocus = false,
  });

  int get unplayed {
    final user = object(item.raw['UserData']);
    return ((user['UnplayedItemCount'] as num?) ??
            (item.raw['RecursiveUnplayedItemCount'] as num?) ??
            0)
        .toInt();
  }

  @override
  Widget build(BuildContext context) {
    final fraction = item.duration > 0 && item.resume > 0
        ? (item.resume / item.duration).clamp(0.0, 1.0).toDouble()
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FocusTile(
          radius: 16,
          onTap: onTap,
          onFocus: onFocus,
          autofocus: autofocus,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: .10)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .42),
                  blurRadius: 16,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: AspectRatio(
                aspectRatio: posterAspect,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: Artwork(
                        url: emby.image(item, 'Primary'),
                        alternate: catalogArtwork(item.imdb, 'poster'),
                        headers: item.external ? null : emby.headers,
                      ),
                    ),
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 64,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [Color(0xb3000000), Color(0x00000000)],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (item.watched && unplayed == 0)
                      Positioned(
                        top: 7,
                        left: 7,
                        child: Container(
                          width: 25,
                          height: 25,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .58),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .28),
                            ),
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: mint,
                          ),
                        ),
                      ),
                    if (unplayed > 0)
                      Positioned(
                        top: 7,
                        right: 7,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 28),
                          height: 26,
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: accentGradient,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .55),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: accent.withValues(alpha: .45),
                                blurRadius: 12,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Text(
                            '$unplayed',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                        ),
                      ),
                    if (fraction > 0)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: SizedBox(
                          height: 4,
                          child: LayoutBuilder(
                            builder: (_, constraints) => Stack(
                              children: [
                                Container(
                                  color: Colors.black.withValues(alpha: .5),
                                ),
                                Container(
                                  width: constraints.maxWidth * fraction,
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [accent, mint],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 7),
        SizedBox(
          height: titleHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    height: 1.22,
                    letterSpacing: -.1,
                    color: textMain,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (item.year > 0) '${item.year}',
                    item.type == 'Series' ? 'Serie TV' : 'Film',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: textMuted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> showRadarrSettings(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const RadarrSettingsDialog(),
);

Future<void> showSonarrSettings(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const SonarrSettingsDialog(),
);

class RadarrSettingsDialog extends StatefulWidget {
  const RadarrSettingsDialog({super.key});

  @override
  State<RadarrSettingsDialog> createState() => _RadarrSettingsDialogState();
}

class _RadarrSettingsDialogState extends State<RadarrSettingsDialog> {
  static const secretStorage = FlutterSecureStorage();
  final address = TextEditingController();
  final apiKey = TextEditingController();
  final client = RadarrClient();
  RadarrOptions? options;
  String rootFolder = '', profileId = '', status = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    await SharedSettings.refresh();
    final prefs = await SharedPreferences.getInstance();
    address.text = prefs.getString('radarrAddress') ?? '';
    apiKey.text = await secretStorage.read(key: 'radarr.apiKey') ?? '';
    rootFolder = prefs.getString('radarrRootFolder') ?? '';
    profileId = prefs.getString('radarrQualityProfileId') ?? '';
    if (address.text.isNotEmpty && apiKey.text.isNotEmpty) await connect();
  }

  Future<void> connect() async {
    setState(() {
      busy = true;
      status = '';
    });
    try {
      client.configure(address.text, apiKey.text);
      final result = await client.testConnection();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('radarrAddress', address.text.trim());
      await secretStorage.write(
        key: 'radarr.apiKey',
        value: apiKey.text.trim(),
      );
      if (!result.folders.any((folder) => folder.path == rootFolder) &&
          result.folders.isNotEmpty) {
        rootFolder = result.folders.first.path;
      }
      if (!result.profiles.any((profile) => '${profile.id}' == profileId) &&
          result.profiles.isNotEmpty) {
        profileId = '${result.profiles.first.id}';
      }
      await prefs.setString('radarrRootFolder', rootFolder);
      await prefs.setString('radarrQualityProfileId', profileId);
      unawaited(SharedSettings.publish());
      if (!mounted) return;
      setState(() {
        options = result;
        status = result.folders.isEmpty || result.profiles.isEmpty
            ? 'Collegato, ma Radarr non ha cartelle o profili disponibili.'
            : 'Collegamento riuscito.';
      });
    } catch (error) {
      if (mounted) setState(() => status = error.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveSelection() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('radarrRootFolder', rootFolder);
    await prefs.setString('radarrQualityProfileId', profileId);
    unawaited(SharedSettings.publish());
  }

  @override
  void dispose() {
    address.dispose();
    apiKey.dispose();
    client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Radarr'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Indirizzo e chiave API di Radarr'),
            const SizedBox(height: 12),
            TextField(
              controller: address,
              decoration: const InputDecoration(labelText: 'Indirizzo Radarr'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: apiKey,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Chiave API'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : connect,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link),
              label: Text(busy ? 'Verifica…' : 'Verifica collegamento'),
            ),
            if (options case final available?) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue:
                    available.folders.any((folder) => folder.path == rootFolder)
                    ? rootFolder
                    : null,
                decoration: const InputDecoration(labelText: 'Cartella film'),
                items: [
                  for (final folder in available.folders)
                    DropdownMenuItem(
                      value: folder.path,
                      child: Text(folder.path),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => rootFolder = value);
                  unawaited(saveSelection());
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue:
                    available.profiles.any(
                      (profile) => '${profile.id}' == profileId,
                    )
                    ? profileId
                    : null,
                decoration: const InputDecoration(labelText: 'Profilo qualità'),
                items: [
                  for (final profile in available.profiles)
                    DropdownMenuItem(
                      value: '${profile.id}',
                      child: Text(profile.name),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => profileId = value);
                  unawaited(saveSelection());
                },
              ),
            ],
            if (status.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(status, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Chiudi'),
      ),
    ],
  );
}

class RadarrAddButton extends StatefulWidget {
  final LoonaItem item;
  const RadarrAddButton({super.key, required this.item});

  @override
  State<RadarrAddButton> createState() => _RadarrAddButtonState();
}

class _RadarrAddButtonState extends State<RadarrAddButton> {
  static const secretStorage = FlutterSecureStorage();
  bool busy = false;

  Future<void> add() async {
    final prefs = await SharedPreferences.getInstance();
    final key = await secretStorage.read(key: 'radarr.apiKey') ?? '';
    final address = prefs.getString('radarrAddress') ?? '';
    final root = prefs.getString('radarrRootFolder') ?? '';
    final profile = int.tryParse(
      prefs.getString('radarrQualityProfileId') ?? '',
    );
    if (address.isEmpty || key.isEmpty || root.isEmpty || profile == null) {
      if (!mounted) return;
      await showRadarrSettings(context);
      return;
    }
    setState(() => busy = true);
    final client = RadarrClient(apiKey: key);
    try {
      client.configure(address, key);
      final added = await client.addMovie(
        imdbId: widget.item.imdb,
        title: widget.item.title,
        year: widget.item.year,
        rootFolder: root,
        qualityProfileId: profile,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added
                ? 'Film aggiunto a Radarr.'
                : 'Il film è già presente in Radarr.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      client.close();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: busy ? null : add,
    icon: busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.add),
    label: Text(busy ? 'Invio a Radarr…' : 'Aggiungi a Radarr'),
  );
}

class SonarrSettingsDialog extends StatefulWidget {
  const SonarrSettingsDialog({super.key});

  @override
  State<SonarrSettingsDialog> createState() => _SonarrSettingsDialogState();
}

class _SonarrSettingsDialogState extends State<SonarrSettingsDialog> {
  static const secretStorage = FlutterSecureStorage();
  final address = TextEditingController();
  final apiKey = TextEditingController();
  final client = SonarrClient();
  RadarrOptions? options;
  String rootFolder = '', profileId = '', status = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    await SharedSettings.refresh();
    final prefs = await SharedPreferences.getInstance();
    address.text = prefs.getString('sonarrAddress') ?? '';
    apiKey.text = await secretStorage.read(key: 'sonarr.apiKey') ?? '';
    rootFolder = prefs.getString('sonarrRootFolder') ?? '';
    profileId = prefs.getString('sonarrQualityProfileId') ?? '';
    if (address.text.isNotEmpty && apiKey.text.isNotEmpty) await connect();
  }

  Future<void> connect() async {
    setState(() {
      busy = true;
      status = '';
    });
    try {
      client.configure(address.text, apiKey.text);
      final result = await client.testConnection();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('sonarrAddress', address.text.trim());
      await secretStorage.write(
        key: 'sonarr.apiKey',
        value: apiKey.text.trim(),
      );
      if (!result.folders.any((folder) => folder.path == rootFolder) &&
          result.folders.isNotEmpty) {
        rootFolder = result.folders.first.path;
      }
      if (!result.profiles.any((profile) => '${profile.id}' == profileId) &&
          result.profiles.isNotEmpty) {
        profileId = '${result.profiles.first.id}';
      }
      await prefs.setString('sonarrRootFolder', rootFolder);
      await prefs.setString('sonarrQualityProfileId', profileId);
      unawaited(SharedSettings.publish());
      if (!mounted) return;
      setState(() {
        options = result;
        status = result.folders.isEmpty || result.profiles.isEmpty
            ? 'Collegato, ma Sonarr non ha cartelle o profili disponibili.'
            : 'Collegamento riuscito.';
      });
    } catch (error) {
      if (mounted) setState(() => status = error.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveSelection() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sonarrRootFolder', rootFolder);
    await prefs.setString('sonarrQualityProfileId', profileId);
    unawaited(SharedSettings.publish());
  }

  @override
  void dispose() {
    address.dispose();
    apiKey.dispose();
    client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Sonarr'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Indirizzo e chiave API di Sonarr'),
            const SizedBox(height: 12),
            TextField(
              controller: address,
              decoration: const InputDecoration(labelText: 'Indirizzo Sonarr'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: apiKey,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Chiave API'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : connect,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link),
              label: Text(busy ? 'Verifica…' : 'Verifica collegamento'),
            ),
            if (options case final available?) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue:
                    available.folders.any((folder) => folder.path == rootFolder)
                    ? rootFolder
                    : null,
                decoration: const InputDecoration(labelText: 'Cartella serie'),
                items: [
                  for (final folder in available.folders)
                    DropdownMenuItem(
                      value: folder.path,
                      child: Text(folder.path),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => rootFolder = value);
                  unawaited(saveSelection());
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue:
                    available.profiles.any(
                      (profile) => '${profile.id}' == profileId,
                    )
                    ? profileId
                    : null,
                decoration: const InputDecoration(labelText: 'Profilo qualità'),
                items: [
                  for (final profile in available.profiles)
                    DropdownMenuItem(
                      value: '${profile.id}',
                      child: Text(profile.name),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => profileId = value);
                  unawaited(saveSelection());
                },
              ),
            ],
            if (status.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(status, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Chiudi'),
      ),
    ],
  );
}

class SonarrAddButton extends StatefulWidget {
  final LoonaItem item;
  const SonarrAddButton({super.key, required this.item});

  @override
  State<SonarrAddButton> createState() => _SonarrAddButtonState();
}

class _SonarrAddButtonState extends State<SonarrAddButton> {
  static const secretStorage = FlutterSecureStorage();
  bool busy = false;

  Future<void> add() async {
    final prefs = await SharedPreferences.getInstance();
    final key = await secretStorage.read(key: 'sonarr.apiKey') ?? '';
    final address = prefs.getString('sonarrAddress') ?? '';
    final root = prefs.getString('sonarrRootFolder') ?? '';
    final profile = int.tryParse(
      prefs.getString('sonarrQualityProfileId') ?? '',
    );
    if (address.isEmpty || key.isEmpty || root.isEmpty || profile == null) {
      if (!mounted) return;
      await showSonarrSettings(context);
      return;
    }
    setState(() => busy = true);
    final client = SonarrClient(apiKey: key);
    try {
      client.configure(address, key);
      final added = await client.addSeries(
        imdbId: widget.item.imdb,
        title: widget.item.title,
        year: widget.item.year,
        rootFolder: root,
        qualityProfileId: profile,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added
                ? 'Serie aggiunta a Sonarr.'
                : 'La serie è già presente in Sonarr.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      client.close();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: busy ? null : add,
    icon: busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.add),
    label: Text(busy ? 'Invio a Sonarr…' : 'Aggiungi a Sonarr'),
  );
}

class ThemeUnavailable implements Exception {
  final String message;
  const ThemeUnavailable(this.message);
  @override
  String toString() => message;
}

class DetailPage extends StatefulWidget {
  final LoonaItem item;
  final EmbyClient emby;
  final List<LoonaItem> library;
  final bool tv, themeEnabled;
  final double themeVolume;
  const DetailPage({
    super.key,
    required this.item,
    required this.emby,
    required this.library,
    this.tv = false,
    this.themeEnabled = true,
    this.themeVolume = 0.6,
  });
  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage>
    with RouteAware, WidgetsBindingObserver {
  late LoonaItem item = widget.item;
  final cinema = CinemaCatalog(http.Client());
  List<LoonaItem> similar = [];
  List<LoonaItem> directed = [];
  List<LoonaPerson> people = [];
  bool watched = false;
  bool watchedBusy = false;
  bool deleteBusy = false;
  double? supplementalRating;
  Uri? externalLogo;
  String notice = '';
  String themeMessage = '';
  Player? themePlayer;
  StreamSubscription<String>? themeErrors;
  int themeGeneration = 0;
  Directory? themeTempDir;
  ItemTracks? trackOptions;
  int? audioChoice;
  int subtitleChoice = -1;
  @override
  void initState() {
    super.initState();
    watched = widget.item.watched;
    WidgetsBinding.instance.addObserver(this);
    load();
    loadTracks();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic>) loonaRoutes.subscribe(this, route);
  }

  @override
  void didPush() => startTheme();
  @override
  void didPopNext() => startTheme();
  @override
  void didPushNext() => stopTheme();
  @override
  void didPop() => stopTheme();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      startTheme();
    } else if (state != AppLifecycleState.resumed) {
      stopTheme();
    }
  }

  Future<File?> _downloadTheme(Uri url, int generation) async {
    try {
      final response = await http
          .get(url, headers: widget.emby.headers)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 404 &&
          response.body.contains('Could not find a part of the path')) {
        throw const ThemeUnavailable(
          'Tema musicale non disponibile: il server Emby non trova il file sul suo disco.',
        );
      }
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          response.bodyBytes.isEmpty) {
        return null;
      }
      final type = (response.headers['content-type'] ?? '').toLowerCase();
      final extension = type.contains('flac')
          ? 'flac'
          : type.contains('mp4') || type.contains('m4a')
          ? 'm4a'
          : type.contains('ogg')
          ? 'ogg'
          : type.contains('wav')
          ? 'wav'
          : 'mp3';
      final dir = await Directory.systemTemp.createTemp('loona-theme');
      if (generation != themeGeneration) {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
        return null;
      }
      themeTempDir = dir;
      final file = File('${dir.path}/theme.$extension');
      await file.writeAsBytes(response.bodyBytes, flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  Future<void> startTheme() async {
    if (!widget.themeEnabled || item.external || item.type != 'Series') return;
    stopTheme();
    if (mounted) setState(() => themeMessage = '');
    final generation = themeGeneration;
    try {
      final url = await widget.emby.seriesTheme(item.id);
      if (!mounted || generation != themeGeneration) return;
      if (url == null) {
        setState(
          () => themeMessage =
              'Emby non ha fornito un tema musicale per questa serie.',
        );
        return;
      }
      // Download the theme first: playing a local file avoids network and
      // HTTP header failures in the audio backend.
      final file = await _downloadTheme(url, generation);
      if (!mounted || generation != themeGeneration) return;
      final next = Player();
      themePlayer = next;
      themeErrors?.cancel();
      themeErrors = next.stream.error.listen((message) {
        if (mounted && generation == themeGeneration) {
          setState(() => themeMessage = 'Tema musicale: $message');
        }
      });
      await next.setVolume(widget.themeVolume.clamp(0.0, 1.0) * 100);
      await next.setPlaylistMode(PlaylistMode.single);
      if (!mounted || generation != themeGeneration) return;
      await next.open(
        file != null
            ? Media(Uri.file(file.path).toString())
            : Media(url.toString(), httpHeaders: widget.emby.headers),
      );
    } on ThemeUnavailable catch (error) {
      if (generation == themeGeneration) {
        stopTheme();
        if (mounted) setState(() => themeMessage = error.message);
      }
    } catch (error) {
      if (generation == themeGeneration) {
        stopTheme();
        if (mounted) {
          setState(() => themeMessage = 'Tema musicale non avviato: $error');
        }
      }
    }
  }

  void stopTheme() {
    themeGeneration++;
    themeErrors?.cancel();
    themeErrors = null;
    final previous = themePlayer;
    themePlayer = null;
    final dir = themeTempDir;
    themeTempDir = null;
    if (dir != null) {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    }
    if (previous != null) unawaited(previous.dispose());
  }

  @override
  void dispose() {
    loonaRoutes.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    stopTheme();
    cinema.client.close();
    super.dispose();
  }

  Future<void> load() async {
    try {
      if (!item.external) {
        final details = await widget.emby.get(
          'Users/${widget.emby.userId}/Items/${item.id}',
          {
            'Fields':
                'Overview,People,ProviderIds,Genres,RunTimeTicks,CommunityRating,CriticRating,DateCreated',
          },
        );
        if (!mounted) return;
        final fresh = LoonaItem.emby(details);
        if (object(details['UserData']).containsKey('Played')) watched = fresh.watched;
        item = fresh;
      }
      LoonaItem? external;
      if (item.external) {
        external = await cinema.title(item.id, item.type);
      } else if (item.imdb.isNotEmpty) {
        external = await cinema.title(item.imdb, item.type);
      }
      if (!mounted) return;
      setState(() {
        if (item.external && external != null) item = external;
        supplementalRating = external?.imdbRating;
        people = item.people.isNotEmpty ? item.people : (external?.people ?? []);
        if (!item.external && external != null) {
          externalLogo = Uri.tryParse(external.logo);
          if (externalLogo?.hasScheme != true) externalLogo = null;
        }
      });
      if (external != null && ['Movie', 'Series'].contains(item.type)) {
        final title = external;
        await Future.wait([
          () async {
            try {
              final result = await cinema.similar(title);
              if (mounted) setState(() => similar = result);
            } catch (_) {}
          }(),
          if (item.type == 'Movie')
            () async {
              try {
                final result = await cinema.directed(title.directors, title.id);
                if (mounted) setState(() => directed = result);
              } catch (_) {}
            }(),
        ]);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (people.isEmpty) people = item.people;
          notice = 'Catalogo esterno non disponibile.';
        });
      }
    }
  }

  void open(LoonaItem title) {
    final local = widget.library
        .where((e) => e.imdb.isNotEmpty && e.imdb == title.imdb)
        .firstOrNull;
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => DetailPage(
              item: local ?? title,
              emby: widget.emby,
              library: widget.library,
              tv: widget.tv,
              themeEnabled: widget.themeEnabled,
            ),
          ),
        )
        .then((_) {
          if (mounted) setState(() {});
        });
  }

  Future<void> toggleWatched() async {
    if (item.external || watchedBusy) return;
    final next = !watched;
    setState(() => watchedBusy = true);
    try {
      await widget.emby.setWatched(item.id, next);
      if (!mounted) return;
      item.watched = next;
      if (next) item.resume = 0;
      for (final entry in widget.library) {
        if (entry.id == item.id) {
          entry.watched = next;
          if (next) entry.resume = 0;
        }
      }
      setState(() {
        watched = next;
        watchedBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => watchedBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Aggiornamento non riuscito: $e')),
      );
    }
  }

  Future<void> deleteFromLibrary() async {
    if (item.external || deleteBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Elimina dalla libreria'),
        content: Text(
          'Eliminare «${item.title}»? Il file viene rimosso dal server Emby e non si può recuperare.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xffd64545),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => deleteBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.emby.deleteItem(item.id);
      if (!mounted) return;
      stopTheme();
      removeLibraryItem(widget.library, item);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(content: Text('«${item.title}» eliminato dalla libreria.')),
      );
    } on EmbyHttpError catch (e) {
      if (!mounted) return;
      setState(() => deleteBusy = false);
      final message = e.status == 403
          ? 'Eliminazione non consentita per questo account Emby.'
          : e.status == 401
          ? 'Eliminazione non riuscita: sessione Emby scaduta.'
          : 'Eliminazione non riuscita. Riprova.';
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => deleteBusy = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Eliminazione non riuscita. Riprova.')),
      );
    }
  }

  void play() {
    if (CastController.instance.connected && !item.external) {
      unawaited(_castToTv());
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            playbackScreen(item: item, emby: widget.emby, tv: widget.tv),
      ),
    );
  }

  String _castSubtitle() => [
    if (item.type == 'Episode') text(item.raw['SeriesName']),
    if (item.type == 'Episode' && item.raw['ParentIndexNumber'] is num)
      'S${(item.raw['ParentIndexNumber'] as num).toInt()}',
    if (item.type == 'Episode' && item.raw['IndexNumber'] is num)
      'E${(item.raw['IndexNumber'] as num).toInt()}',
  ].where((part) => part.isNotEmpty).join(' · ');

  Future<PlaybackPlan> _castPlan() => widget.emby.playback(
    item,
    transcode: true,
    cast: true,
    television: false,
    audioIndex: audioChoice,
    subtitleIndex: subtitleChoice,
    maxStreamingBitrate: 12000000,
    maxWidth: 1920,
    maxHeight: 1080,
  );

  Future<void> _castToTv() async {
    final cast = CastController.instance;
    if (!cast.connected) {
      await _openCast();
      return;
    }
    try {
      final next = await _castPlan();
      await cast.playMedia(
        emby: widget.emby,
        item: item,
        plan: next,
        subtitle: _castSubtitle(),
        start: Duration(seconds: item.resume.floor()),
      );
      if (!mounted) return;
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const CastPlayerPage()));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Trasmissione non riuscita. Controlla la rete e riprova.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _openCast() async {
    final playable = !item.external && ['Movie', 'Episode'].contains(item.type);
    await showCastPicker(
      context,
      currentTitle: playable ? item.title : null,
      onCastCurrent: playable
          ? () {
              unawaited(_castToTv());
            }
          : null,
      onPick: playable
          ? (device) async {
              if (mounted) await _castToTv();
            }
          : null,
    );
  }

  Future<void> loadTracks() async {
    if (item.external || !['Movie', 'Episode'].contains(item.type)) return;
    try {
      final options = await widget.emby.trackOptions(item);
      final prefs = await SharedPreferences.getInstance();
      final savedAudio = int.tryParse(
        prefs.getString('audioTrack:${item.id}') ?? '',
      );
      final savedSubtitle = int.tryParse(
        prefs.getString('subtitleTrack:${item.id}') ?? '',
      );
      if (!mounted) return;
      setState(() {
        trackOptions = options;
        audioChoice =
            options.audio
                .where((t) => t.index == savedAudio)
                .firstOrNull
                ?.index ??
            options.defaultAudio;
        subtitleChoice = options.subtitles.any((t) => t.index == savedSubtitle)
            ? (savedSubtitle ?? -1)
            : -1;
      });
    } catch (_) {}
  }

  String get audioChoiceLabel {
    final options = trackOptions;
    if (options == null) return 'Predefinito';
    return options.audio
            .where((t) => t.index == audioChoice)
            .firstOrNull
            ?.label ??
        'Predefinito';
  }

  String get subtitleChoiceLabel {
    final options = trackOptions;
    if (options == null || subtitleChoice == -1) return 'Disattivati';
    return options.subtitles
            .where((t) => t.index == subtitleChoice)
            .firstOrNull
            ?.label ??
        'Disattivati';
  }

  Widget _trackButton(String label, IconData icon, VoidCallback onTap) =>
      LayoutBuilder(
        builder: (context, constraints) => FocusTile(
          radius: 999,
          ringColor: accent,
          focusScale: 1.04,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: .09),
                  Colors.white.withValues(alpha: .03),
                ],
              ),
              color: surface.withValues(alpha: .55),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: .13)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: textMuted),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.expand_more_rounded,
                  size: 18,
                  color: textMuted,
                ),
              ],
            ),
          ),
        ),
      );

  Widget _choiceRow(String label, bool selected) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
    child: Row(
      children: [
        SizedBox(
          width: 24,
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

  Future<void> _chooseAudio() async {
    final options = trackOptions;
    if (options == null) return;
    final choice = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Traccia audio'),
        content: SizedBox(
          width: 460,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final track in options.audio)
                FocusTile(
                  autofocus: track.index == audioChoice,
                  selected: track.index == audioChoice,
                  radius: 10,
                  onTap: () => Navigator.pop(dialogContext, track.index),
                  child: _choiceRow(
                    track.label.isEmpty ? 'Audio ${track.index}' : track.label,
                    track.index == audioChoice,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annulla'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('audioTrack:${item.id}', '$choice');
    if (!mounted) return;
    setState(() => audioChoice = choice);
  }

  Future<void> _chooseSubtitle() async {
    final options = trackOptions;
    if (options == null) return;
    final choice = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sottotitoli'),
        content: SizedBox(
          width: 460,
          child: ListView(
            shrinkWrap: true,
            children: [
              FocusTile(
                autofocus: subtitleChoice == -1,
                selected: subtitleChoice == -1,
                radius: 10,
                onTap: () => Navigator.pop(dialogContext, -1),
                child: _choiceRow('Disattivati', subtitleChoice == -1),
              ),
              for (final track in options.subtitles)
                FocusTile(
                  selected: subtitleChoice == track.index,
                  radius: 10,
                  onTap: () => Navigator.pop(dialogContext, track.index),
                  child: _choiceRow(
                    track.label.isEmpty
                        ? 'Sottotitolo ${track.index}'
                        : track.label,
                    subtitleChoice == track.index,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annulla'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('subtitleTrack:${item.id}', '$choice');
    if (choice == -1) {
      await prefs.setString('preferredSubtitleLanguage', '__off');
    } else {
      final language =
          options.subtitles
              .where((track) => track.index == choice)
              .firstOrNull
              ?.language ??
          '';
      if (language.isNotEmpty) {
        await prefs.setString('preferredSubtitleLanguage', language);
      }
    }
    if (!mounted) return;
    setState(() => subtitleChoice = choice);
  }

  Widget _ratingBadge(
    IconData icon,
    String label,
    double? rating, {
    bool critic = false,
  }) {
    final missing = rating == null || rating <= 0;
    final value = missing
        ? '$label · n/d'
        : critic || rating > 10
        ? '$label · ${rating.toStringAsFixed(0)}%'
        : '$label · ${rating.toStringAsFixed(1)}/10';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .09),
            Colors.white.withValues(alpha: .03),
          ],
        ),
        color: surface.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: .13)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: critic ? mint : const Color(0xffffc857)),
          const SizedBox(width: 6),
          Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _ratings(LoonaItem item) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      _ratingBadge(
        Icons.star_rounded,
        'Valutazione',
        item.communityRating ?? item.imdbRating ?? supplementalRating,
      ),
      if (item.criticRating != null && item.criticRating! > 0)
        _ratingBadge(
          Icons.local_fire_department_rounded,
          'Critica',
          item.criticRating,
          critic: true,
        ),
    ],
  );

  Widget _sectionTitle(String value) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 12),
    child: Row(
      children: [
        Container(
          width: 3.5,
          height: 20,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [accent, mint],
            ),
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(color: accent.withValues(alpha: .55), blurRadius: 12),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -.35,
            color: textMain,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.white.withValues(alpha: .16),
                  Colors.white.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _openTrailer() async {
    final target = Uri.tryParse(item.trailer);
    if (target == null) return;
    final opened = await launchUrl(
      target,
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      setState(() => notice = 'Impossibile aprire il trailer.');
    }
  }

  String _formatDuration(double seconds) {
    final minutes = seconds.round() ~/ 60;
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    return hours > 0 ? '${hours}h ${remainder}m' : '$minutes min';
  }

  Widget _actionButton(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool primary = false,
    bool autofocus = false,
  }) => FocusTile(
    autofocus: autofocus,
    radius: 13,
    focusScale: 1.05,
    ringColor: primary ? Colors.white : accent,
    onTap: onTap,
    child: Container(
      padding: widget.tv
          ? const EdgeInsets.symmetric(horizontal: 18, vertical: 12)
          : const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
      constraints: widget.tv ? const BoxConstraints(minWidth: 104) : null,
      decoration: BoxDecoration(
        gradient: primary ? accentGradient : null,
        color: primary ? null : Colors.white.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: primary ? .45 : .14),
        ),
        boxShadow: primary ? const [glowShadow] : null,
      ),
      child: widget.tv
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 28, color: primary ? ink : textMain),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(
                    color: primary ? ink : textMain,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 21, color: primary ? ink : textMain),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    color: primary ? ink : textMain,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final emby = widget.emby;
    final backdrop =
        emby.image(item, 'Backdrop') ?? emby.image(item, 'Primary');
    final logo = emby.image(item, 'Logo');
    final headers = item.external ? null : emby.headers;
    final children = childrenOf(item, widget.library);
    final meta = [
      if (item.year > 0) '${item.year}',
      item.type == 'Series'
          ? 'Serie TV'
          : item.type == 'Season'
          ? 'Stagione'
          : item.type == 'Episode'
          ? 'Episodio'
          : 'Film',
      if (item.duration > 0 && item.type != 'Series' && item.type != 'Season')
        _formatDuration(item.duration),
      ...item.genres.take(3),
    ].join(' · ');
    final detailBody = CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: widget.tv ? 470 : 340,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Artwork(
                    url: backdrop,
                    alternate: catalogArtwork(item.imdb, 'background'),
                    headers: headers,
                    fallback: const ColoredBox(color: panel),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x22000000), Color(0x9910121f), ink],
                        stops: [0, .48, 1],
                      ),
                    ),
                  ),
                  if (!widget.tv)
                    Align(
                      alignment: Alignment.topLeft,
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black.withValues(
                                alpha: .42,
                              ),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(44, 44),
                              shape: const CircleBorder(),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: .22),
                              ),
                            ),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (logo != null || externalLogo != null)
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          26,
                          12,
                          26,
                          widget.tv ? 34 : 14,
                        ),
                        child: SizedBox(
                          width: widget.tv ? 300 : 320,
                          height: widget.tv ? 84 : 92,
                          child: Artwork(
                            url: logo,
                            alternate: externalLogo,
                            headers: headers,
                            fit: BoxFit.contain,
                            alignment: Alignment.centerLeft,
                            fallback: const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(26, widget.tv ? 6 : 16, 26, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: widget.tv ? 28 : 36,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.8,
                          height: 1.08,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        meta,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: textMuted,
                        ),
                      ),
                      if (item.type == 'Movie' || item.type == 'Series') ...[
                        const SizedBox(height: 12),
                        _ratings(item),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          if (!item.external &&
                              ['Movie', 'Episode'].contains(item.type))
                            _actionButton(
                              Icons.play_arrow,
                              item.resume > 0 ? 'Riprendi' : 'Riproduci',
                              play,
                              primary: true,
                              autofocus: widget.tv,
                            ),
                          if (!item.external &&
                              ['Movie', 'Episode', 'Series', 'Season']
                                  .contains(item.type))
                            _actionButton(
                              watched
                                  ? Icons.check_circle_rounded
                                  : Icons.check_circle_outline_rounded,
                              watchedBusy
                                  ? 'Aggiornamento…'
                                  : (watched
                                        ? 'Segna non visto'
                                        : 'Segna visto'),
                              toggleWatched,
                            ),
                          if (!item.external &&
                              ['Movie', 'Episode', 'Series', 'Season']
                                  .contains(item.type))
                            _actionButton(
                              Icons.delete_outline_rounded,
                              deleteBusy
                                  ? 'Eliminazione…'
                                  : 'Elimina dalla libreria',
                              deleteFromLibrary,
                            ),
                          if (!item.external &&
                              ['Movie', 'Episode'].contains(item.type))
                            AnimatedBuilder(
                              animation: CastController.instance,
                              builder: (context, _) {
                                final cast = CastController.instance;
                                if (!cast.available) {
                                  return const SizedBox.shrink();
                                }
                                return _actionButton(
                                  cast.connected
                                      ? Icons.cast_connected_rounded
                                      : Icons.cast_rounded,
                                  cast.connected
                                      ? 'Trasmetti su ${cast.deviceName}'
                                      : 'Google Cast',
                                  _openCast,
                                );
                              },
                            ),
                          if (item.external && item.trailer.isNotEmpty)
                            _actionButton(
                              Icons.play_circle_outline,
                              'Guarda trailer',
                              _openTrailer,
                              autofocus: widget.tv,
                            ),
                          if (item.external && item.type == 'Movie')
                            RadarrAddButton(item: item),
                          if (item.external && item.type == 'Series')
                            SonarrAddButton(item: item),
                        ],
                      ),
                      if (!item.external &&
                          trackOptions != null &&
                          ['Movie', 'Episode'].contains(item.type) &&
                          (trackOptions!.audio.length > 1 ||
                              trackOptions!.subtitles.isNotEmpty)) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (trackOptions!.audio.length > 1)
                              _trackButton(
                                'Audio: $audioChoiceLabel',
                                Icons.graphic_eq_rounded,
                                _chooseAudio,
                              ),
                            if (trackOptions!.subtitles.isNotEmpty)
                              _trackButton(
                                'Sottotitoli: $subtitleChoiceLabel',
                                Icons.subtitles_rounded,
                                _chooseSubtitle,
                              ),
                          ],
                        ),
                      ],
                      if (item.overview.isNotEmpty) ...[
                        _sectionTitle('Trama'),
                        Text(
                          item.overview,
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.55,
                            color: Color(0xd9f3f1fb),
                          ),
                        ),
                      ],
                      if (themeMessage.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orangeAccent.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.orangeAccent.withValues(alpha: .3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.music_note_rounded,
                                size: 16,
                                color: Colors.orangeAccent,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  themeMessage,
                                  style: const TextStyle(
                                    color: Colors.orangeAccent,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (people.isNotEmpty) ...[
                        _sectionTitle('Cast e troupe'),
                        SizedBox(
                          height: PersonTile.extentHeight(context),
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            itemCount: people.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, i) => SizedBox(
                              width: PersonTile.tileWidth,
                              child: PersonTile(
                                name: people[i].name,
                                role: people[i].roleLabel,
                                item: item,
                                emby: emby,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => PersonPage(
                                      name: people[i].name,
                                      item: item,
                                      emby: emby,
                                      open: open,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (children.isNotEmpty) ...[
                        _sectionTitle(
                          item.type == 'Season' ? 'Episodi' : 'Stagioni',
                        ),
                        for (final episode in children)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: line),
                              ),
                              child: FocusTile(
                                radius: 13,
                                onTap: () => open(episode),
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: SizedBox(
                                          width: 160,
                                          height: 90,
                                          child: Artwork(
                                            url:
                                                emby.image(
                                                  episode,
                                                  'Primary',
                                                ) ??
                                                emby.image(episode, 'Backdrop'),
                                            alternate: catalogArtwork(
                                              episode.imdb,
                                              'poster',
                                            ),
                                            headers: episode.external
                                                ? null
                                                : emby.headers,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    episode.title,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 15,
                                                      height: 1.25,
                                                    ),
                                                  ),
                                                ),
                                                if (episode.watched) ...[
                                                  const SizedBox(width: 6),
                                                  const Padding(
                                                    padding: EdgeInsets.only(
                                                      top: 2,
                                                    ),
                                                    child: Icon(
                                                      Icons.check_circle_rounded,
                                                      size: 17,
                                                      color: mint,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              [
                                                if (episode.type == 'Episode')
                                                  'E${(episode.raw['IndexNumber'] as num?)?.toInt() ?? ''}',
                                                if (episode.type == 'Season')
                                                  ((episode.raw['IndexNumber']
                                                                      as num?)
                                                                  ?.toInt() ??
                                                              0) ==
                                                          0
                                                      ? 'Speciali'
                                                      : 'Stagione ${(episode.raw['IndexNumber'] as num?)?.toInt()}',
                                                if (episode.duration > 0)
                                                  _formatDuration(
                                                    episode.duration,
                                                  ),
                                              ].where((part) => part.isNotEmpty).join(' · '),
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                color: textMuted,
                                              ),
                                            ),
                                            if (episode.resume > 0 &&
                                                episode.duration > 0) ...[
                                              const SizedBox(height: 6),
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(2),
                                                child: SizedBox(
                                                  height: 3,
                                                  width: 160,
                                                  child: LinearProgressIndicator(
                                                    value:
                                                        (episode.resume /
                                                                episode
                                                                    .duration)
                                                            .clamp(0.0, 1.0)
                                                            .toDouble(),
                                                    backgroundColor:
                                                        Colors.white12,
                                                    color: accent,
                                                  ),
                                                ),
                                              ),
                                            ],
                                            if (episode
                                                .overview
                                                .isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Text(
                                                episode.overview,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  height: 1.35,
                                                  color: textMuted,
                                                ),
                                              ),
                                            ],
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
                      if (similar.isNotEmpty) ...[
                        _sectionTitle(
                          item.type == 'Series'
                              ? 'Serie simili'
                              : 'Film simili',
                        ),
                        SizedBox(
                          height: TitleTile.extentHeight(180),
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            itemCount: similar.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, i) => SizedBox(
                              width: 180,
                              child: TitleTile(
                                item: similar[i],
                                emby: emby,
                                onTap: () => open(similar[i]),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (directed.isNotEmpty) ...[
                        _sectionTitle('Dallo stesso regista'),
                        SizedBox(
                          height: TitleTile.extentHeight(180),
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            itemCount: directed.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, i) => SizedBox(
                              width: 180,
                              child: TitleTile(
                                item: directed[i],
                                emby: emby,
                                onTap: () => open(directed[i]),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (notice.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          notice,
                          style: const TextStyle(
                            fontSize: 13,
                            color: textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return Scaffold(
      body: widget.tv
          ? Stack(
              children: [
                detailBody,
                Positioned(
                  top: 0,
                  left: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 18, 0, 0),
                      child: FocusTile(
                        radius: 999,
                        ringColor: Colors.white,
                        focusScale: 1.08,
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .52),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white24),
                          ),
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            )
          : detailBody,
    );
  }
}

class PersonTile extends StatefulWidget {
  static const tileWidth = 118.0;
  static const photoWidth = 90.0;
  static const photoHeight = 120.0;

  /// Height of the tile, growing with the system text size so names and roles
  /// are never cut.
  static double extentHeight(BuildContext context) {
    final s = MediaQuery.textScalerOf(context);
    return photoHeight +
        6 +
        s.scale(13) * 1.2 * 2 +
        2 +
        s.scale(11.5) * 1.15 * 2 +
        26;
  }

  final String name;
  final String role;
  final LoonaItem item;
  final EmbyClient emby;
  final VoidCallback onTap;
  const PersonTile({
    super.key,
    required this.name,
    this.role = '',
    required this.item,
    required this.emby,
    required this.onTap,
  });
  @override
  State<PersonTile> createState() => _PersonTileState();
}

class _PersonTileState extends State<PersonTile> {
  Uri? photo;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final person = array(
      widget.item.raw['People'],
    ).map(object).where((p) => p['Name'] == widget.name).firstOrNull;
    if (person != null &&
        text(person['PrimaryImageTag']).isNotEmpty &&
        text(person['Id']).isNotEmpty &&
        widget.emby.base != null) {
      if (mounted) {
        setState(
          () => photo = widget.emby.endpoint(
            'Items/${person['Id']}/Images/Primary',
            {'maxWidth': '300'},
          ),
        );
      }
      return;
    }
    try {
      final slug = widget.name.replaceAll(' ', '_');
      final response = await http
          .get(
            Uri.https('en.wikipedia.org', '/api/rest_v1/page/summary/$slug'),
            headers: {
              'User-Agent': 'Loona/0.5 (https://github.com/antocom/loona)',
            },
          )
          .timeout(const Duration(seconds: 15));
      final data = object(jsonDecode(response.body));
      if (response.statusCode == 200 &&
          data['type'] == 'standard' &&
          data['title'] == widget.name) {
        final url = Uri.tryParse(text(object(data['thumbnail'])['source']));
        if (mounted && url?.hasScheme == true) setState(() => photo = url);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isEmby = photo != null && photo!.host == widget.emby.base?.host;
    return FocusTile(
      radius: 12,
      focusScale: 1.04,
      onTap: widget.onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: PersonTile.photoWidth,
              height: PersonTile.photoHeight,
              child: Artwork(
                url: photo,
                headers: isEmby ? widget.emby.headers : null,
                fallback: const ColoredBox(
                  color: panel,
                  child: Center(child: Icon(Icons.person)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              height: 1.2,
              fontWeight: FontWeight.w500,
              color: Color(0xd9f3f1fb),
            ),
          ),
          if (widget.role.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              widget.role,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.15,
                color: textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class PersonPage extends StatefulWidget {
  final String name;
  final LoonaItem item;
  final EmbyClient emby;
  final ValueChanged<LoonaItem> open;
  const PersonPage({
    super.key,
    required this.name,
    required this.item,
    required this.emby,
    required this.open,
  });
  @override
  State<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<PersonPage> {
  late final CinemaCatalog cinema = CinemaCatalog(http.Client());
  late final Future<List<LoonaItem>> works = cinema.personWorks(widget.name);
  @override
  void dispose() {
    cinema.client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.name)),
    body: FutureBuilder<List<LoonaItem>>(
      future: works,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Filmografia non disponibile.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return LibraryGrid(
          items: snapshot.data!,
          title: 'Filmografia',
          emby: widget.emby,
          open: widget.open,
          tv: false,
        );
      },
    ),
  );
}

class PlayerQuality {
  final String id, label;
  final int bitrate;
  final int? width, height;
  final bool transcode;
  const PlayerQuality(
    this.id,
    this.label,
    this.bitrate, {
    this.width,
    this.height,
    this.transcode = false,
  });
}

const playerQualities = [
  PlayerQuality('auto', 'Auto · diretta, massima qualità', 100000000),
  PlayerQuality(
    '1080p',
    '1080p · 12 Mbps',
    12000000,
    width: 1920,
    height: 1080,
    transcode: true,
  ),
  PlayerQuality(
    '720p',
    '720p · 4 Mbps',
    4000000,
    width: 1280,
    height: 720,
    transcode: true,
  ),
  PlayerQuality(
    '480p',
    '480p · 1,5 Mbps',
    1500000,
    width: 854,
    height: 480,
    transcode: true,
  ),
];

class LoonaSeekBar extends StatefulWidget {
  final ValueListenable<Duration> position, duration;
  final Duration fallbackDuration;
  final ValueChanged<Duration> onSeek;
  final bool focused;
  final List<double> markers;
  const LoonaSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.fallbackDuration,
    required this.onSeek,
    this.focused = false,
    this.markers = const [],
  });
  @override
  State<LoonaSeekBar> createState() => _LoonaSeekBarState();
}

class _LoonaSeekBarState extends State<LoonaSeekBar> {
  double? drag;
  bool hovered = false;

  Duration get total => widget.duration.value > Duration.zero
      ? widget.duration.value
      : widget.fallbackDuration;

  double fractionAt(Offset local, double width) {
    const inset = _LoonaSeekPainter.inset;
    final usable = width - inset * 2;
    if (usable <= 0) return 0;
    return ((local.dx - inset) / usable).clamp(0.0, 1.0);
  }

  Duration at(double fraction) =>
      Duration(milliseconds: (total.inMilliseconds * fraction).round());

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.position, widget.duration]),
    builder: (context, _) {
      final length = total;
      final canSeek = length > Duration.zero;
      final played = widget.position.value.inMilliseconds;
      final live = canSeek
          ? (played / length.inMilliseconds).clamp(0.0, 1.0)
          : 0.0;
      final fraction = drag ?? live;
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          Widget bar = CustomPaint(
            size: Size(width, 46),
            painter: _LoonaSeekPainter(
              fraction: fraction,
              enabled: canSeek,
              dragging: drag != null,
              active: widget.focused || hovered || drag != null,
              markers: widget.markers,
            ),
          );
          if (canSeek) {
            bar = MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => hovered = true),
              onExit: (_) => setState(() => hovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) =>
                    setState(() => drag = fractionAt(d.localPosition, width)),
                onTapUp: (d) {
                  final value = fractionAt(d.localPosition, width);
                  setState(() => drag = null);
                  widget.onSeek(at(value));
                },
                onHorizontalDragStart: (d) =>
                    setState(() => drag = fractionAt(d.localPosition, width)),
                onHorizontalDragUpdate: (d) =>
                    setState(() => drag = fractionAt(d.localPosition, width)),
                onHorizontalDragEnd: (_) {
                  final value = drag;
                  setState(() => drag = null);
                  if (value != null) widget.onSeek(at(value));
                },
                onHorizontalDragCancel: () => setState(() => drag = null),
                child: bar,
              ),
            );
          }
          return SizedBox(height: 46, width: width, child: bar);
        },
      );
    },
  );
}

class _LoonaSeekPainter extends CustomPainter {
  static const double inset = 14;
  final double fraction;
  final bool enabled, dragging, active;
  final List<double> markers;
  const _LoonaSeekPainter({
    required this.fraction,
    required this.enabled,
    required this.dragging,
    this.active = false,
    this.markers = const [],
  });

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final usable = size.width - inset * 2;
    if (usable <= 0) return;
    final start = Offset(inset, midY);
    final end = Offset(inset + usable, midY);
    final p = fraction.clamp(0.0, 1.0);
    final x = inset + usable * p;
    final thumb = Offset(x, midY);

    final base = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: enabled ? .16 : .08);
    canvas.drawLine(start, end, base);

    final tick = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: enabled ? .38 : .16);
    for (final marker in markers) {
      final ratio = marker.clamp(0.0, 1.0);
      if (ratio <= 0 || ratio >= 1) continue;
      final mx = inset + usable * ratio;
      canvas.drawLine(Offset(mx, midY - 5), Offset(mx, midY + 5), tick);
    }

    if (enabled && p > 0) {
      final glow = Paint()
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round
        ..color = accent.withValues(alpha: .22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
      canvas.drawLine(start, Offset(x, midY), glow);
      final active = Paint()
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(
          colors: [Color(0xff8d7bf0), accent, Color(0xffece5ff)],
        ).createShader(Rect.fromLTRB(start.dx, midY - 2, end.dx, midY + 2));
      canvas.drawLine(start, Offset(x, midY), active);
    }

    final glowing = dragging || active;
    final radius = dragging ? 11.5 : (active ? 10.8 : 10.0);
    canvas.drawCircle(
      thumb,
      radius + (glowing ? 9 : 5),
      Paint()
        ..color = accent.withValues(
          alpha: enabled ? (glowing ? .38 : .16) : .06,
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowing ? 9 : 6),
    );
    if (enabled && glowing) {
      canvas.drawCircle(
        thumb,
        radius + 4,
        Paint()
          ..color = mint.withValues(alpha: .20)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    canvas.drawCircle(
      thumb,
      radius,
      Paint()..color = enabled ? ink : const Color(0xff151724),
    );
    canvas.drawCircle(
      thumb,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = glowing ? 1.8 : 1.4
        ..color = accent.withValues(alpha: enabled ? (glowing ? 1 : .8) : .25),
    );

    final scale = radius / 10;
    final crater = Paint()
      ..color = const Color(
        0xff3b2d73,
      ).withValues(alpha: enabled ? (glowing ? .58 : .42) : .18);
    canvas.drawCircle(
      thumb + Offset(-3.4 * scale, -2.8 * scale),
      2.2 * scale,
      crater,
    );
    canvas.drawCircle(
      thumb + Offset(2.5 * scale, 2.0 * scale),
      1.75 * scale,
      crater,
    );
    canvas.drawCircle(
      thumb + Offset(2.9 * scale, -3.4 * scale),
      1.15 * scale,
      crater,
    );
    canvas.drawCircle(
      thumb + Offset(-1.0 * scale, 4.0 * scale),
      1.25 * scale,
      crater,
    );

    final inner = radius - 1.8;
    if (!enabled || p <= 0.001) return;
    final lit = Path();
    final circleRect = Rect.fromCircle(center: thumb, radius: inner);
    if (p <= 0.5) {
      lit.moveTo(thumb.dx, thumb.dy - inner);
      lit.arcTo(circleRect, -math.pi / 2, math.pi, false);
      final rx = inner * math.cos(2 * math.pi * p);
      if (rx.abs() < 0.02) {
        lit.lineTo(thumb.dx, thumb.dy - inner);
      } else {
        lit.arcTo(
          Rect.fromCenter(
            center: thumb,
            width: 2 * rx.abs(),
            height: 2 * inner,
          ),
          math.pi / 2,
          rx > 0 ? -math.pi : math.pi,
          false,
        );
      }
    } else {
      lit.moveTo(thumb.dx, thumb.dy + inner);
      lit.arcTo(circleRect, math.pi / 2, math.pi, false);
      final rx = -inner * math.cos(2 * math.pi * p);
      if (rx.abs() < 0.02) {
        lit.lineTo(thumb.dx, thumb.dy + inner);
      } else {
        lit.arcTo(
          Rect.fromCenter(
            center: thumb,
            width: 2 * rx.abs(),
            height: 2 * inner,
          ),
          -math.pi / 2,
          rx > 0 ? math.pi : -math.pi,
          false,
        );
      }
    }
    lit.close();
    canvas.drawPath(
      lit,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfff3edff), Color(0xffc3b2ff), accent],
        ).createShader(circleRect),
    );
  }

  @override
  bool shouldRepaint(_LoonaSeekPainter old) =>
      old.fraction != fraction ||
      old.enabled != enabled ||
      old.dragging != dragging ||
      old.active != active ||
      old.markers != markers;
}

/// Explicit directional focus order for the TV player, so the remote moves
/// between the controls in a predictable way instead of following the widget
/// tree.
class PlayerTraversalPolicy extends FocusTraversalPolicy {
  final Map<FocusNode, Map<TraversalDirection, FocusNode?>> moves;
  const PlayerTraversalPolicy(this.moves);

  @override
  FocusNode? findFirstFocusInDirection(
    FocusNode currentNode,
    TraversalDirection direction,
  ) {
    final map = moves[currentNode];
    if (map != null && map.containsKey(direction)) return map[direction];
    return null;
  }

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final map = moves[currentNode];
    if (map != null && map.containsKey(direction)) {
      final target = map[direction];
      if (target == null) return true;
      if (target.canRequestFocus && target.context != null) {
        target.requestFocus();
      }
      return true;
    }
    final first = moves.values
        .expand((entry) => entry.values)
        .whereType<FocusNode>()
        .where((node) => node.canRequestFocus && node.context != null)
        .firstOrNull;
    if (first != null) {
      first.requestFocus();
      return true;
    }
    return false;
  }

  @override
  Iterable<FocusNode> sortDescendants(
    Iterable<FocusNode> descendants,
    FocusNode currentNode,
  ) => descendants;
}

/// Picks the native ExoPlayer TV player on Android TV (Fire TV, Android TV,
/// Bravia) and the media_kit player elsewhere.
Widget playbackScreen({
  required LoonaItem item,
  required EmbyClient emby,
  required bool tv,
  double? startAt,
}) {
  if (tv && Platform.isAndroid) {
    return TvPlaybackPage(item: item, emby: emby, startAt: startAt);
  }
  return PlaybackPage(item: item, emby: emby, tv: tv, startAt: startAt);
}

class PlaybackPage extends StatefulWidget {
  final LoonaItem item;
  final EmbyClient emby;
  final bool tv;
  final double? startAt;
  const PlaybackPage({
    super.key,
    required this.item,
    required this.emby,
    this.tv = false,
    this.startAt,
  });
  @override
  State<PlaybackPage> createState() => _PlaybackPageState();
}

class _PlaybackPageState extends State<PlaybackPage> {
  late Player player;
  late VideoController video;
  // Android starts with the fast hardware path used on TV devices. If the
  // device cannot open it, Loona retries with the direct TV output and
  // finally with software decoding.
  String videoMode = 'fast';
  int videoGeneration = 0;
  bool started = false;
  String nativeError = '';
  Timer? startWatchdog;
  StreamSubscription<String>? errors;
  StreamSubscription<Duration>? positions;
  StreamSubscription<bool>? buffering;
  StreamSubscription<bool>? playingSub;
  Timer? bufferingTimer;
  final FocusNode playFocus = FocusNode(debugLabel: 'Play');
  final FocusNode rootFocus = FocusNode(debugLabel: 'Player');
  final FocusNode backFocus = FocusNode(debugLabel: 'Back');
  final FocusNode seekFocus = FocusNode(debugLabel: 'Seek');
  bool seekFocused = false;
  final FocusNode rewindFocus = FocusNode(debugLabel: 'Rewind');
  final FocusNode forwardFocus = FocusNode(debugLabel: 'Forward');
  final FocusNode audioFocus = FocusNode(debugLabel: 'AudioTrack');
  final FocusNode subtitleFocus = FocusNode(debugLabel: 'Subtitles');
  final FocusNode qualityFocus = FocusNode(debugLabel: 'Quality');
  final FocusNode skipFocus = FocusNode(debugLabel: 'Skip');
  bool dialogOpen = false;
  PlaybackPlan? plan;
  int? selectedServerAudio, selectedServerSubtitle;
  Duration position = Duration.zero;
  final ValueNotifier<Duration> playhead = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> length = ValueNotifier(Duration.zero);
  StreamSubscription<Duration>? durations;
  int lastReport = -10;
  PlayerQuality quality = playerQualities.first;
  int recoveryAttempts = 0;
  bool recovering = false, controls = true;
  Timer? recoverTimer;
  DateTime? playStartedAt;
  DateTime? pausedAt;
  bool isPlaying = false;
  bool bufferingNow = false;
  bool passthrough = false;
  Offset? doubleTapPosition;
  String seekHint = '';
  IconData? seekHintIcon;
  Timer? seekHintTimer;
  Timer? progressHeartbeat;
  Timer? resumeWatchdog;
  DateTime? lastPausedReport;
  int subtitleDelay = 0;
  bool autoSubtitleSync = false;
  bool subtitleSyncBusy = false;
  String subtitleSyncStatus = '';
  double playbackRate = 1.0;
  bool fillScreen = false;
  bool autoSkip = true;
  List<MediaChapter> chapters = const [];
  final Set<int> skippedChapters = {};
  final FocusNode experienceFocus = FocusNode(debugLabel: 'Experience');
  final FocusNode infoFocus = FocusNode(debugLabel: 'Info');
  SubtitleAppearance subtitleAppearance = const SubtitleAppearance();
  VideoLook videoLook = VideoLook.standard;
  DialogueBoost dialogueBoost = DialogueBoost.off;
  bool compareLook = false;
  String handoffDeviceIdValue = '';
  bool handoffEnabled = true;
  int lastHandoffSecond = -100;
  Timer? handoffTimer;
  Timer? hideTimer;
  String error = '';
  LoonaItem? detailItem;
  static const timeStyle = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    color: Colors.white70,
    letterSpacing: .2,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  String get directLink =>
      widget.item.external ? text(widget.item.raw['streamUrl']) : '';
  String get memorySeriesId => text(widget.item.raw['SeriesId']).isNotEmpty
      ? text(widget.item.raw['SeriesId'])
      : (widget.item.type == 'Series' ? widget.item.id : '');
  String get memorySeriesName => text(widget.item.raw['SeriesName']).isNotEmpty
      ? text(widget.item.raw['SeriesName'])
      : (widget.item.type == 'Series' ? widget.item.title : '');

  void showHint(
    String message, {
    Duration duration = const Duration(milliseconds: 1600),
  }) {
    if (!mounted) return;
    seekHintTimer?.cancel();
    setState(() {
      seekHint = message;
      seekHintIcon = null;
    });
    seekHintTimer = Timer(duration, () {
      if (mounted) setState(() => seekHint = '');
    });
  }

  Future<void> rememberTrack({String? audio, String? subtitle}) async {
    final keys = <String>[
      seriesMemoryKey(seriesId: memorySeriesId, seriesName: memorySeriesName),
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

  bool languageMatches(String preferred, String available) {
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

    final wanted = code(preferred);
    final actual = code(available);
    if (wanted.isEmpty || actual.isEmpty) return false;
    return wanted == actual;
  }

  void reveal({bool focusPlay = false}) {
    if (!mounted) return;
    if (!controls) setState(() => controls = true);
    if (focusPlay && widget.tv) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && controls) playFocus.requestFocus();
      });
    }
    hideTimer?.cancel();
    hideTimer = Timer(Duration(seconds: widget.tv ? 10 : 5), () {
      if (mounted && error.isEmpty && !dialogOpen && player.state.playing) {
        setState(() => controls = false);
        if (widget.tv) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !controls) rootFocus.requestFocus();
          });
        }
      }
    });
  }

  Widget controlButton(
    IconData icon,
    String label,
    VoidCallback action, {
    FocusNode? focusNode,
    bool primary = false,
  }) {
    if (!widget.tv) {
      final size = primary ? 62.0 : 46.0;
      return Tooltip(
        message: label,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: primary
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xffe4dbff), accent],
                  )
                : LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: .17),
                      Colors.white.withValues(alpha: .05),
                    ],
                  ),
            border: Border.all(
              color: Colors.white.withValues(alpha: primary ? .60 : .18),
            ),
            boxShadow: primary
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: .50),
                      blurRadius: 24,
                      spreadRadius: 1,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: action,
              child: Center(
                child: Icon(
                  icon,
                  size: primary ? 30 : 22,
                  color: primary ? ink : Colors.white,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return FocusTile(
      focusNode: focusNode,
      radius: 999,
      focusScale: primary ? 1.1 : 1.07,
      ringColor: primary ? const Color(0xfff1ecff) : accent,
      onTap: () {
        reveal();
        action();
      },
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: primary ? 22 : 16,
          vertical: primary ? 13 : 11,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: primary
              ? const LinearGradient(
                  colors: [Color(0xffece5ff), Color(0xffc3b2ff), accent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: primary ? null : Colors.white.withValues(alpha: .07),
          border: Border.all(
            color: primary
                ? Colors.white.withValues(alpha: .55)
                : Colors.white.withValues(alpha: .11),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: primary ? 27 : 22,
              color: primary ? ink : Colors.white,
            ),
            const SizedBox(width: 9),
            Text(
              label,
              style: TextStyle(
                fontWeight: primary ? FontWeight.w800 : FontWeight.w600,
                fontSize: primary ? 15.5 : 14.5,
                color: primary ? ink : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (!widget.tv && (Platform.isAndroid || Platform.isIOS)) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    createPlayer('fast');
    bindPlayer();
    startProgressHeartbeat();
    start();
  }

  /// Emby expects progress updates even while playback is paused, otherwise
  /// the server marks the session as stale. Playing sessions report every
  /// 10 s from the position stream; this timer covers the paused state.
  void startProgressHeartbeat() {
    progressHeartbeat?.cancel();
    progressHeartbeat = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      final current = plan;
      if (current == null ||
          current.method == 'Link' ||
          widget.item.external) {
        return;
      }
      if (player.state.playing) return;
      final now = DateTime.now();
      if (lastPausedReport == null ||
          now.difference(lastPausedReport!) >= const Duration(seconds: 25)) {
        lastPausedReport = now;
        report('Sessions/Playing/Progress');
      }
    });
  }

  void createPlayer(String mode) {
    videoMode = mode;
    final next = Player(
      configuration: const PlayerConfiguration(
        title: 'Loona',
        bufferSize: 32 * 1024 * 1024,
      ),
    );
    final embed = Platform.isAndroid && mode == 'embed';
    final software = Platform.isAndroid && mode == 'software';
    player = next;
    // On Android, mediacodec with the GPU output avoids the slow copy path
    // used by auto-safe, which causes frame drops on TV devices.
    video = VideoController(
      next,
      configuration: VideoControllerConfiguration(
        vo: Platform.isAndroid ? (embed ? 'mediacodec_embed' : 'gpu') : null,
        hwdec: Platform.isAndroid
            ? (software ? 'no' : 'mediacodec')
            : 'auto-safe',
        enableHardwareAcceleration: !software,
        androidAttachSurfaceAfterVideoParameters: embed ? false : null,
      ),
    );
    videoGeneration++;
  }

  void bindPlayer() {
    errors?.cancel();
    playingSub?.cancel();
    durations?.cancel();
    positions?.cancel();
    buffering?.cancel();
    errors = player.stream.error.listen((message) {
      // A missing or slow subtitle file is not a playback failure: keep the
      // video playing and never show the stream address to the user.
      if (isSubtitleError(message)) {
        if (mounted &&
            selectedServerSubtitle != null &&
            selectedServerSubtitle! >= 0) {
          setState(() => selectedServerSubtitle = -1);
          showHint('Sottotitolo non disponibile');
        }
        return;
      }
      nativeError = cleanError(message);
      scheduleRecover();
    });
    isPlaying = player.state.playing;
    playingSub = player.stream.playing.listen((playing) {
      if (playing) {
        started = true;
        playStartedAt = DateTime.now();
        pausedAt = null;
        resumeWatchdog?.cancel();
      } else {
        pausedAt ??= DateTime.now();
        lastPausedReport = DateTime.now();
      }
      if (mounted && playing != isPlaying) {
        setState(() => isPlaying = playing);
        unawaited(_publishHandoff(playing: playing));
      }
      report('Sessions/Playing/Progress');
    });
    buffering = player.stream.buffering.listen((waiting) {
      if (mounted && waiting != bufferingNow) {
        setState(() => bufferingNow = waiting);
      }
      bufferingTimer?.cancel();
      if (waiting) {
        bufferingTimer = Timer(const Duration(seconds: 15), () {
          if (mounted && player.state.buffering) recover();
        });
      }
    });
    durations = player.stream.duration.listen((d) {
      if (d > Duration.zero) length.value = d;
    });
    positions = player.stream.position.listen((p) {
      position = p;
      playhead.value = p;
      if (p > Duration.zero) started = true;
      maybeAutoSkip(p);
      if (p > Duration.zero &&
          (p.inSeconds - lastHandoffSecond >= 15 ||
              p.inSeconds < lastHandoffSecond)) {
        lastHandoffSecond = p.inSeconds;
        unawaited(_publishHandoff());
      }
      if (p.inSeconds - lastReport >= 10) {
        lastReport = p.inSeconds;
        report('Sessions/Playing/Progress');
      }
    });
  }

  Future<void> configureNative() async {
    final native = player.platform;
    if (native is NativePlayer) {
      for (final (property, value) in [
        ('sub-delay', (subtitleDelay / 1000).toString()),
        ('sid', 'no'),
        ('sub-auto', 'no'),
        ('subs-fallback', 'no'),
        ('subs-with-matching-audio', 'no'),
        ('af', dialogueBoost.audioFilter),
        ('audio-pitch-correction', 'yes'),
        ('audio-channels', 'auto'),
        ('cache', 'yes'),
        ('cache-secs', '20'),
        (
          'stream-lavf-o',
          'reconnect=1,reconnect_streamed=1,reconnect_delay_max=2',
        ),
        ('video-sync', 'audio'),
        ('framedrop', 'vo'),
      ]) {
        try {
          await native.setProperty(property, value);
        } catch (_) {
          // Some playback backends do not support every option.
        }
      }
    }
  }

  // A stalled open (no error, no picture) must not leave a black screen.
  void watchStart() {
    startWatchdog?.cancel();
    started = false;
    startWatchdog = Timer(const Duration(seconds: 12), () {
      if (!mounted || started || player.state.playing) return;
      recover();
    });
  }

  Future<void> openMedia(Uri url, Duration at, {bool play = true}) async {
    started = false;
    await player.open(
      Media(url.toString(), httpHeaders: widget.emby.headers, start: at),
      play: play,
    );
    if (playbackRate != 1.0) unawaited(player.setRate(playbackRate));
  }

  Future<void> replacePlayer(String mode) async {
    startWatchdog?.cancel();
    bufferingTimer?.cancel();
    errors?.cancel();
    playingSub?.cancel();
    durations?.cancel();
    positions?.cancel();
    buffering?.cancel();
    final old = player;
    createPlayer(mode);
    bindPlayer();
    if (mounted) setState(() {});
    await configureNative();
    unawaited(old.dispose());
  }

  Future<PlaybackPlan> openPlan({
    int? audioIndex,
    int? subtitleIndex,
    String? sourceId,
    bool forceTranscode = false,
  }) {
    final transcode = forceTranscode || quality.transcode;
    return widget.emby.playback(
      widget.item,
      transcode: transcode,
      television: widget.tv,
      audioIndex: audioIndex,
      subtitleIndex: subtitleIndex,
      sourceId: sourceId,
      maxStreamingBitrate: transcode && !quality.transcode
          ? (widget.tv ? 40000000 : 80000000)
          : quality.bitrate,
      maxWidth: quality.width,
      maxHeight: quality.height,
    );
  }

  static bool isSubtitleError(String message) {
    final m = message.toLowerCase();
    return m.contains('.vtt') ||
        m.contains('.srt') ||
        m.contains('.ass') ||
        m.contains('sub-add') ||
        m.contains('/subtitles/');
  }

  /// Removes keys and web addresses from an error before showing it.
  static String cleanError(Object error) => error
      .toString()
      .replaceAll(RegExp(r'[?&]api_key=[^&\s)]*', caseSensitive: false), '')
      .replaceAll(
        RegExp(r'https?://[^\s)]+', caseSensitive: false),
        'server',
      );

  final Map<String, String> subtitleFiles = {};

  Future<void> start() async {
    try {
      final nativeReady = configureNative();
      final prefs = await SharedPreferences.getInstance();
      final savedQuality = prefs.getString('playerQuality') ?? 'auto';
      quality = playerQualities.firstWhere(
        (q) => q.id == savedQuality,
        orElse: () => playerQualities.first,
      );
      subtitleDelay = clampSubtitleDelay(prefs.getInt('subtitleDelayMs') ?? 0);
      handoffEnabled = prefs.getBool('handoffEnabled') ?? true;
      unawaited(
        handoffDeviceId().then((value) => handoffDeviceIdValue = value),
      );
      if (mounted) {
        setState(() {
          subtitleAppearance = SubtitleAppearance.load(prefs);
          videoLook = VideoLook.load(prefs);
          dialogueBoost = DialogueBoost.load(prefs);
        });
      }
      playbackRate = (prefs.getDouble('playbackRate') ?? 1.0)
          .clamp(0.5, 2.0)
          .toDouble();
      fillScreen = prefs.getBool('playerFillScreen') ?? false;
      autoSkip = prefs.getBool('autoSkipChapters') ?? true;
      autoSubtitleSync = prefs.getBool('autoSubtitleSync') ?? false;
      if (directLink.isNotEmpty) {
        plan = PlaybackPlan(Uri.parse(directLink), 'Link', '', '');
        if (!mounted) return;
        position = Duration.zero;
        playhead.value = position;
        await openMedia(plan!.url, position);
        watchStart();
        reveal(focusPlay: true);
        return;
      }
      final seriesKey = seriesMemoryKey(
        seriesId: memorySeriesId,
        seriesName: memorySeriesName,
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
      plan = await openPlan();
      final initialPlan = plan!;
      final preferredAudioTrack =
          initialPlan.audioTracks
              .where((track) => track.index == savedAudioIndex)
              .firstOrNull ??
          initialPlan.audioTracks
              .where((track) => languageMatches(preferredAudio, track.language))
              .firstOrNull;
      final hasSavedAudioTrack =
          savedAudioIndex != null &&
          initialPlan.audioTracks.any(
            (track) => track.index == savedAudioIndex,
          );
      selectedServerAudio =
          preferredAudioTrack != null && !preferredAudioTrack.isDefault
          ? preferredAudioTrack.index
          : null;
      final savedSubtitleTrack = initialPlan.subtitleTracks
          .where((track) => track.index == savedSubtitleIndex)
          .firstOrNull;
      final preferredSubtitleTrack = initialPlan.subtitleTracks
          .where(
            (track) =>
                preferredSubtitle != '__off' &&
                languageMatches(preferredSubtitle, track.language),
          )
          .firstOrNull;
      // An explicit choice for this item always wins, including the default
      // track and "Disattivati"; only without one the remembered language
      // decides.
      final hasSavedSubtitleTrack =
          savedSubtitleIndex == -1 || savedSubtitleTrack != null;
      selectedServerSubtitle = savedSubtitleIndex == -1
          ? -1
          : savedSubtitleTrack != null
          ? savedSubtitleTrack.index
          : preferredSubtitle == '__off'
          ? -1
          : preferredSubtitleTrack?.index;
      final chooseAudio = selectedServerAudio != null;
      // Start the subtitle lookup now so it overlaps with the rest of the
      // setup instead of delaying the first frame.
      final resumeLookup =
          widget.startAt == null &&
              widget.item.resume > 20 &&
              !widget.item.external
          ? _resumeTargetFor(widget.item.resume, initialPlan)
          : null;
      if (chooseAudio) {
        plan = await openPlan(
          audioIndex: selectedServerAudio,
          sourceId: initialPlan.sourceId,
        );
      }
      if (!mounted) return;
      var resumeAt = widget.item.resume.floor();
      if (widget.startAt != null && widget.startAt! > 0) {
        resumeAt = widget.startAt!.floor();
      } else if (resumeLookup != null) {
        final target = await resumeLookup;
        resumeAt = target.seconds.floor();
        if (target.fromCue) {
          showHint('Riprendi dal sottotitolo precedente');
        }
      }
      position = Duration(seconds: resumeAt < 0 ? 0 : resumeAt);
      playhead.value = position;
      await nativeReady;
      recoveryAttempts = 0;
      await openMedia(plan!.url, position);
      watchStart();
      if (!widget.item.external) unawaited(_loadChapters());
      if (!chooseAudio && !hasSavedAudioTrack && preferredAudio.isNotEmpty) {
        final nativeAudio = player.state.tracks.audio
            .where(
              (track) => languageMatches(preferredAudio, track.language ?? ''),
            )
            .firstOrNull;
        if (nativeAudio != null) await player.setAudioTrack(nativeAudio);
      }
      // Subtitles are loaded as separate Emby text tracks, so switching or
      // turning them off never reopens the video stream.
      if (plan!.subtitleTracks.isNotEmpty) {
        if (selectedServerSubtitle != null && selectedServerSubtitle! >= 0) {
          await applyServerSubtitle(selectedServerSubtitle, remember: false);
        } else if (selectedServerSubtitle == null &&
            !hasSavedSubtitleTrack &&
            preferredSubtitle.isNotEmpty) {
          final preferred = plan!.subtitleTracks
              .where(
                (track) => languageMatches(preferredSubtitle, track.language),
              )
              .firstOrNull;
          await applyServerSubtitle(preferred?.index, remember: false);
        } else if (selectedServerSubtitle == null && !hasSavedSubtitleTrack) {
          final fallback = plan!.subtitleTracks
              .where((track) => track.isDefault)
              .firstOrNull;
          await applyServerSubtitle(fallback?.index, remember: false);
        } else {
          await player.setSubtitleTrack(SubtitleTrack.no());
        }
      } else {
        await player.setSubtitleTrack(SubtitleTrack.no());
        if (!hasSavedSubtitleTrack && preferredSubtitle.isNotEmpty) {
          final nativeSubtitle = player.state.tracks.subtitle
              .where(
                (track) =>
                    track.id != 'no' &&
                    languageMatches(preferredSubtitle, track.language ?? ''),
              )
              .firstOrNull;
          if (nativeSubtitle != null) {
            await player.setSubtitleTrack(nativeSubtitle);
          }
        }
      }
      report('Sessions/Playing');
      reveal(focusPlay: true);
      if (autoSubtitleSync && subtitleDelay == 0) {
        unawaited(alignSubtitles(automatic: true));
      }
    } catch (e) {
      if (!mounted) return;
      if (plan == null) {
        setState(() => error = cleanError(e));
      } else {
        nativeError = cleanError(e);
        recover();
      }
    }
  }

  Future<String> playbackFailureMessage(Uri url) async {
    try {
      final response = await http
          .get(url, headers: {...widget.emby.headers, 'Range': 'bytes=0-1024'})
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 404 &&
          response.body.contains('Could not find a part of the path')) {
        return 'Il server Emby non trova il file sul suo disco. Controlla il disco del server.';
      }
    } catch (_) {}
    return 'Riproduzione non riuscita. Verifica il server e il formato.';
  }

  /// Coalesces the burst of error lines that a single network failure sends
  /// to the player before starting one recovery.
  void scheduleRecover() {
    if (!mounted || recovering) return;
    recoverTimer?.cancel();
    recoverTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) unawaited(recover());
    });
  }

  Future<void> recover() async {
    if (!mounted || recovering) return;
    recoverTimer?.cancel();
    recovering = true;
    try {
      final current = plan;
      if (current == null) {
        if (mounted) {
          setState(
            () => error =
                'Riproduzione non riuscita. Verifica il server e il formato.',
          );
        }
        return;
      }
      final at = player.state.position > Duration.zero
          ? player.state.position
          : position;
      if (current.method == 'Link') {
        await openMedia(current.url, at);
        watchStart();
        return;
      }
      final playingSince = playStartedAt;
      if (playingSince != null &&
          DateTime.now().difference(playingSince) >
              const Duration(seconds: 10)) {
        // Playback ran for a while before the error: start over with a
        // quiet retry instead of counting the old attempts.
        recoveryAttempts = 0;
      }
      // A paused stream or a dropped network connection (for example an iPad
      // read timeout) can close the stream at any point: keep asking Emby for
      // a fresh session and reopen at the same position without showing an
      // error, first with the same stream and then with a transcode.
      while (recoveryAttempts < maxPlaybackRecoveryAttempts) {
        recoveryAttempts += 1;
        final attempt = recoveryAttempts;
        await Future<void>.delayed(playbackRecoveryDelay(attempt));
        if (!mounted) return;
        try {
          final next = await openPlan(
            audioIndex: selectedServerAudio,
            sourceId: current.sourceId,
            forceTranscode: playbackRecoveryTranscodes(current.method, attempt),
          );
          if (!mounted) return;
          plan = next;
          await openMedia(next.url, at);
          watchStart();
          if (mounted && error.isNotEmpty) {
            setState(() => error = '');
          }
          await reapplySubtitle();
          return;
        } catch (_) {
          // Try again with a fresh session or a transcode stream.
        }
      }
      if (Platform.isAndroid && videoMode != 'software') {
        recoveryAttempts = 0;
        await replacePlayer(videoMode == 'fast' ? 'embed' : 'software');
        await openMedia(plan!.url, at);
        watchStart();
        await reapplySubtitle();
        return;
      }
      final message = await playbackFailureMessage(current.url);
      if (mounted) setState(() => error = message);
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e));
    } finally {
      recovering = false;
    }
  }

  Future<ResumeTarget> _resumeTargetFor(
    double resume,
    PlaybackPlan current,
  ) async {
    var index = selectedServerSubtitle;
    if ((index == null || index < 0) && current.subtitleTracks.isNotEmpty) {
      index =
          current.subtitleTracks
              .where((track) => track.external)
              .firstOrNull
              ?.index ??
          current.subtitleTracks.first.index;
    }
    if (index != null && index >= 0 && current.sourceId.isNotEmpty) {
      try {
        final cues = await widget.emby
            .subtitleVtt(widget.item.id, current.sourceId, index)
            .timeout(const Duration(milliseconds: 1200));
        if (cues.isNotEmpty) return resumeContextTarget(resume, cues);
      } catch (_) {
        // Without subtitle cues the player still rewinds five seconds.
      }
    }
    return resumeContextTarget(resume, const []);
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

  void maybeAutoSkip(Duration at) {
    if (!autoSkip || chapters.isEmpty || dialogOpen) return;
    final action = chapterActionAt(at, chapters, autoSkip: autoSkip);
    if (action == null || !action.canAutoSkip) return;
    if (action.target <= at) return;
    final key = action.chapter.start.inMilliseconds;
    if (!skippedChapters.add(key)) return;
    seekTo(action.target);
    final message = switch (action.chapter.kind) {
      ChapterKind.intro => 'Sigla saltata',
      ChapterKind.recap => 'Riepilogo saltato',
      _ => 'Titoli di coda saltati',
    };
    showHint(message);
  }

  Future<void> setPlaybackRate(double rate) async {
    final value = rate.clamp(0.5, 2.0).toDouble();
    playbackRate = value;
    await player.setRate(value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('playbackRate', value);
  }

  Future<void> toggleFillScreen(bool value) async {
    setState(() => fillScreen = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('playerFillScreen', value);
  }

  Future<void> toggleAutoSkip(bool value) async {
    setState(() => autoSkip = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('autoSkipChapters', value);
  }

  Future<void> setVideoLook(String id) async {
    final next = VideoLook.lookup(id);
    setState(() {
      videoLook = next;
      compareLook = false;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('videoLook', next.id);
    unawaited(SharedSettings.publish());
  }

  Future<void> setDialogueBoost(String id) async {
    final next = DialogueBoost.lookup(id);
    setState(() => dialogueBoost = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dialogueBoost', next.id);
    final native = player.platform;
    if (native is NativePlayer) {
      try {
        await native.setProperty('af', next.audioFilter);
      } catch (_) {
        // Some playback backends do not support audio filters.
      }
    }
  }

  Future<void> toggleHandoff(bool value) async {
    setState(() => handoffEnabled = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('handoffEnabled', value);
    if (value) unawaited(_publishHandoff());
  }

  String get handoffSubtitleLabel {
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
      subtitle: handoffSubtitleLabel,
      position: seconds,
      duration: total,
      deviceId: handoffDeviceIdValue,
      deviceName: handoffDeviceName(tv: widget.tv),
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

  String rateLabel(double value) => value == value.roundToDouble()
      ? '${value.round()}×'
      : '${value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}×';

  /// Opens a player dialog with the shared dark style, stops the hide timer
  /// and returns focus to the button that opened it.
  Future<T?> _playerDialog<T>(WidgetBuilder builder) {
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

  Future<void> experienceDialog() async {
    await _playerDialog<void>(
      (dialogContext) => StatefulBuilder(
        builder: (context, refresh) {
          void rate(double value) {
            unawaited(setPlaybackRate(value));
            refresh(() {});
          }

          void fill(bool value) {
            unawaited(toggleFillScreen(value));
            refresh(() {});
          }

          void skip(bool value) {
            unawaited(toggleAutoSkip(value));
            refresh(() {});
          }

          return AlertDialog(
            title: const Text('Esperienza'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Velocità · ${rateLabel(playbackRate)}'),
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
                            autofocus: widget.tv && index == 0,
                            label: Text(rateLabel(value)),
                            selected: playbackRate == value,
                            onSelected: (_) => rate(value),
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
                      onChanged: fill,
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
                      onChanged: skip,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Continua su un altro dispositivo'),
                      subtitle: const Text(
                        'Salva qui il punto di riproduzione per riprenderlo da un altro Loona',
                      ),
                      value: handoffEnabled,
                      onChanged: (value) {
                        unawaited(toggleHandoff(value));
                        refresh(() {});
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Allinea da solo i sottotitoli di testo',
                      ),
                      subtitle: const Text(
                        "A inizio riproduzione confronta l'audio con le battute e corregge lo scarto; scarica i primi minuti dal server",
                      ),
                      value: autoSubtitleSync,
                      onChanged: (value) {
                        unawaited(setAutoSubtitleSync(value));
                        refresh(() {});
                      },
                    ),
                    const SizedBox(height: 8),
                    const Text('Immagine'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final look in VideoLook.all)
                          ChoiceChip(
                            label: Text(look.name),
                            selected: videoLook.id == look.id,
                            onSelected: (_) {
                              unawaited(setVideoLook(look.id));
                              refresh(() {});
                            },
                          ),
                      ],
                    ),
                    if (!videoLook.isDefault)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Confronta prima/dopo'),
                        subtitle: const Text(
                          'Mostra il video originale senza effetto',
                        ),
                        value: compareLook,
                        onChanged: (value) {
                          setState(() => compareLook = value);
                          refresh(() {});
                        },
                      ),
                    const SizedBox(height: 8),
                    const Text('Voce'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final level in DialogueBoost.all)
                          ChoiceChip(
                            label: Text(level.name),
                            selected: dialogueBoost.id == level.id,
                            onSelected: (_) {
                              unawaited(setDialogueBoost(level.id));
                              refresh(() {});
                            },
                          ),
                      ],
                    ),
                    Text(
                      'Dialog Boost: ${dialogueBoost.detail}',
                      style: const TextStyle(fontSize: 12, color: textMuted),
                    ),
                    const Divider(),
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
                          unawaited(chaptersDialog());
                        },
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.monitor_heart_rounded),
                      title: const Text('Diagnostica'),
                      subtitle: const Text(
                        'Perché va a scatti o cambia colore',
                      ),
                      onTap: () {
                        Navigator.pop(dialogContext);
                        unawaited(diagnosticsDialog());
                      },
                    ),
                    if (!widget.item.external)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.timer_rounded),
                        title: const Text('Sincronizza sottotitoli'),
                        onTap: () {
                          Navigator.pop(dialogContext);
                          unawaited(subtitleSync());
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

  Future<void> chaptersDialog() async {
    await _playerDialog<void>(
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
                subtitle: Text(clock(chapter.start)),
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

  /// Loads the full Emby item so the info panel shows the plot and cast even
  /// when playback started from a light library entry.
  Future<LoonaItem> loadInfoItem() async {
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

  /// Emby-style bottom info panel: tabs "Trama" and "Cast" over the player.
  Future<void> infoDialog() async {
    final future = loadInfoItem();
    if (widget.tv) {
      await _playerDialog<void>(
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
      return;
    }
    dialogOpen = true;
    hideTimer?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final screen = MediaQuery.sizeOf(sheetContext);
        return Container(
          height: math.min(screen.height * 0.72, 520),
          padding: EdgeInsets.fromLTRB(
            18,
            10,
            18,
            18 + MediaQuery.paddingOf(sheetContext).bottom,
          ),
          decoration: const BoxDecoration(
            color: Color(0xff12141f),
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(
              top: BorderSide(color: Color(0x1fffffff)),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .28),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: FutureBuilder<LoonaItem>(
                  future: future,
                  initialData: widget.item,
                  builder: (context, snapshot) => PlayerInfoTabs(
                    item: snapshot.data ?? widget.item,
                    emby: widget.emby,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    dialogOpen = false;
    if (mounted) reveal();
  }

  Future<void> diagnosticsDialog() async {
    await _playerDialog<void>(
      (_) => _DiagnosticsDialog(
        player: player,
        plan: plan,
        quality: quality,
        videoMode: videoMode,
        nativeError: nativeError,
        rate: playbackRate,
        fillScreen: fillScreen,
        dialogueBoost: dialogueBoost,
        item: widget.item,
      ),
    );
  }

  Future<void> qualityDialog() async {
    final choice = await _playerDialog<PlayerQuality>(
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
      await applyQuality(choice);
    }
  }

  Future<void> applyQuality(PlayerQuality next) async {
    final previous = quality;
    setState(() => quality = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('playerQuality', next.id);
    final current = plan;
    if (current == null) return;
    try {
      final at = player.state.position;
      final wasPlaying = player.state.playing;
      final nextPlan = await openPlan(
        audioIndex: selectedServerAudio,
        sourceId: current.sourceId,
      );
      await player.open(
        Media(
          nextPlan.url.toString(),
          httpHeaders: widget.emby.headers,
          start: at,
        ),
        play: wasPlaying,
      );
      if (!mounted) return;
      setState(() {
        plan = nextPlan;
      });
      recoveryAttempts = 0;
      await reapplySubtitle();
    } catch (e) {
      await prefs.setString('playerQuality', previous.id);
      if (!mounted) return;
      setState(() => quality = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cambio qualità non riuscito: $e')),
      );
    }
  }

  Future<PlaybackPlan> _castPlan() => widget.emby.playback(
    widget.item,
    transcode: true,
    cast: true,
    television: false,
    audioIndex: selectedServerAudio,
    subtitleIndex: selectedServerSubtitle,
    maxStreamingBitrate: 12000000,
    maxWidth: 1920,
    maxHeight: 1080,
  );

  Future<void> _castAt(Duration at) async {
    final cast = CastController.instance;
    if (!cast.connected) return;
    try {
      final next = await _castPlan();
      await cast.playMedia(
        emby: widget.emby,
        item: widget.item,
        plan: next,
        start: at,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const CastPlayerPage()),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Trasmissione non riuscita. Controlla la rete e riprova.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _castFromPlayer() async {
    final at = player.state.position;
    await showCastPicker(
      context,
      currentTitle: widget.item.title,
      onCastCurrent: () {
        unawaited(_castAt(at));
      },
      onPick: (device) async {
        if (mounted) await _castAt(at);
      },
    );
  }

  void seekTo(Duration target) {
    final total = length.value > Duration.zero
        ? length.value
        : Duration(seconds: widget.item.duration.round());
    var next = target < Duration.zero ? Duration.zero : target;
    if (total > Duration.zero && next > total) next = total;
    position = next;
    playhead.value = next;
    player.seek(next);
    scheduleHandoff();
    reveal();
  }

  void togglePlay() {
    final next = !isPlaying;
    if (next && error.isNotEmpty) {
      unawaited(retryPlayback());
      return;
    }
    final paused = pausedAt;
    final stalePause =
        next &&
        paused != null &&
        DateTime.now().difference(paused) > const Duration(seconds: 20) &&
        plan != null &&
        plan!.method != 'Link' &&
        !recovering;
    setState(() => isPlaying = next);
    if (stalePause) {
      // Emby can close a stream paused for a long time: renew it and resume
      // at the same position instead of waiting for a network timeout.
      unawaited(recover());
    } else {
      player.playOrPause();
    }
    report('Sessions/Playing/Progress');
    scheduleHandoff();
    reveal();
    resumeWatchdog?.cancel();
    if (!next) return;
    final at = player.state.position > Duration.zero
        ? player.state.position
        : position;
    resumeWatchdog = Timer(const Duration(seconds: 8), () {
      if (!mounted || !isPlaying || error.isNotEmpty) return;
      final now = player.state.position;
      if (now <= at && (!player.state.playing || player.state.buffering)) {
        nativeError = 'Ripresa dopo la pausa non riuscita.';
        unawaited(recover());
      }
    });
  }

  /// Reopens the stream from the error banner instead of making the user
  /// leave and play the title again.
  Future<void> retryPlayback() async {
    if (plan == null) {
      if (mounted) {
        setState(() {
          error = '';
          nativeError = '';
        });
      }
      await start();
      return;
    }
    recoveryAttempts = 0;
    if (mounted) {
      setState(() {
        error = '';
        nativeError = '';
      });
    }
    await recover();
  }

  void skipBy(int seconds) {
    if (length.value <= Duration.zero) return;
    final base = player.state.position > Duration.zero
        ? player.state.position
        : position;
    seekTo(base + Duration(seconds: seconds));
    if (!mounted) return;
    seekHintTimer?.cancel();
    setState(() {
      seekHint = '';
      seekHintIcon = seconds > 0
          ? Icons.forward_10_rounded
          : Icons.replay_10_rounded;
    });
    seekHintTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => seekHintIcon = null);
    });
  }

  void report(String endpoint) {
    final current = plan;
    if (current == null || current.method == 'Link' || widget.item.id.isEmpty) {
      return;
    }
    final at = player.state.position > Duration.zero
        ? player.state.position
        : position;
    unawaited(
      widget.emby
          .post(endpoint, {
            'ItemId': widget.item.id,
            'MediaSourceId': current.sourceId,
            if (current.sessionId.isNotEmpty)
              'PlaySessionId': current.sessionId,
            'PositionTicks': at.inMilliseconds * 10000,
            'PlayMethod': current.method,
            'IsPaused': !player.state.playing,
            'CanSeek': true,
          })
          .then((_) {})
          .catchError((_) {}),
    );
  }

  @override
  void dispose() {
    recoverTimer?.cancel();
    report('Sessions/Playing/Stopped');
    handoffTimer?.cancel();
    unawaited(_publishHandoff(playing: false, at: position));
    errors?.cancel();
    positions?.cancel();
    durations?.cancel();
    playhead.dispose();
    length.dispose();
    hideTimer?.cancel();
    seekHintTimer?.cancel();
    startWatchdog?.cancel();
    progressHeartbeat?.cancel();
    resumeWatchdog?.cancel();
    bufferingTimer?.cancel();
    playingSub?.cancel();
    buffering?.cancel();
    playFocus.dispose();
    rootFocus.dispose();
    backFocus.dispose();
    seekFocus.dispose();
    rewindFocus.dispose();
    forwardFocus.dispose();
    audioFocus.dispose();
    subtitleFocus.dispose();
    qualityFocus.dispose();
    experienceFocus.dispose();
    infoFocus.dispose();
    if (!widget.tv && (Platform.isAndroid || Platform.isIOS)) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    player.dispose();
    super.dispose();
  }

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

  /// Shows an Emby text subtitle as its own WebVTT track. The video stream
  /// keeps playing, so changing or turning off subtitles is instant.
  Future<void> applyServerSubtitle(
    int? index, {
    bool remember = true,
    bool showErrors = false,
  }) async {
    final current = plan;
    if (current == null ||
        widget.item.external ||
        current.sourceId.isEmpty ||
        index == null ||
        index < 0) {
      await player.setSubtitleTrack(SubtitleTrack.no());
      if (mounted) setState(() => selectedServerSubtitle = -1);
      if (remember) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('preferredSubtitleLanguage', '__off');
        await prefs.setString('subtitleTrack:${widget.item.id}', '-1');
        await rememberTrack(subtitle: '__off');
      }
      return;
    }
    final track = current.subtitleTracks
        .where((entry) => entry.index == index)
        .firstOrNull;
    final language = track?.language ?? '';
    final label = track != null && track.label.isNotEmpty
        ? track.label
        : 'Sottotitolo';
    final uri = widget.emby.subtitleVttUri(
      widget.item.id,
      current.sourceId,
      index,
    );
    // Download the subtitle here and hand the player a local file: some
    // players cannot open the Emby subtitle address directly.
    final cacheKey = '${current.sourceId}:$index';
    var file = subtitleFiles[cacheKey];
    if (file == null) {
      try {
        final response = await widget.emby.httpClient
            .get(uri, headers: widget.emby.headers)
            .timeout(const Duration(seconds: 12));
        final body = decodeSubtitleBytes(response.bodyBytes);
        if (response.statusCode >= 200 &&
            response.statusCode < 300 &&
            body.trim().isNotEmpty) {
          final safe = '${widget.item.id}_${current.sourceId}_$index'
              .replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
          final target = File(
            '${Directory.systemTemp.path}/loona_sub_$safe.vtt',
          );
          await target.writeAsString(body, flush: true);
          file = target.path;
          subtitleFiles[cacheKey] = file;
        }
      } catch (_) {
        // Handled below as an unavailable subtitle.
      }
      if (file == null) {
        if (showErrors && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Sottotitolo non disponibile.')),
          );
        } else if (mounted) {
          showHint('Sottotitolo non disponibile');
        }
        return;
      }
    }
    try {
      await player.setSubtitleTrack(
        SubtitleTrack.uri(
          Uri.file(file).toString(),
          title: label,
          language: language.isEmpty ? null : language,
        ),
      );
    } catch (_) {
      if (showErrors && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sottotitolo non disponibile.')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => selectedServerSubtitle = index);
    if (remember) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('subtitleTrack:${widget.item.id}', '$index');
      if (language.isNotEmpty) {
        await prefs.setString('preferredSubtitleLanguage', language);
        await rememberTrack(subtitle: language);
      }
    }
    if (autoSubtitleSync && subtitleDelay == 0) {
      unawaited(alignSubtitles(automatic: true));
    }
  }

  /// Re-applies the chosen subtitle after the stream was reopened for another
  /// reason, without touching the saved preferences.
  Future<void> reapplySubtitle() async {
    final current = plan;
    if (current == null) return;
    if (current.subtitleTracks.isNotEmpty &&
        selectedServerSubtitle != null &&
        selectedServerSubtitle! >= 0) {
      await applyServerSubtitle(selectedServerSubtitle, remember: false);
    } else {
      await player.setSubtitleTrack(SubtitleTrack.no());
    }
  }

  Future<void> switchServerAudio(int index) async {
    if (plan == null || selectedServerAudio == index) return;
    await switchServerTracks(audioIndex: index);
  }

  Future<void> switchServerSubtitle(int index) async {
    if (plan == null) return;
    if (index == selectedServerSubtitle && index >= 0) return;
    await applyServerSubtitle(index < 0 ? -1 : index, showErrors: true);
  }

  Future<void> switchServerTracks({int? audioIndex}) async {
    final previous = plan;
    if (previous == null) return;
    final nextAudio = audioIndex ?? selectedServerAudio;
    final at = player.state.position;
    final wasPlaying = player.state.playing;
    final next = await openPlan(
      audioIndex: nextAudio,
      sourceId: previous.sourceId,
    );
    await player.open(
      Media(next.url.toString(), httpHeaders: widget.emby.headers, start: at),
      play: wasPlaying,
    );
    if (!mounted) return;
    setState(() {
      plan = next;
      selectedServerAudio = nextAudio;
    });
    await reapplySubtitle();
    final prefs = await SharedPreferences.getInstance();
    if (audioIndex != null) {
      final language = next.audioTracks
          .where((track) => track.index == audioIndex)
          .firstOrNull
          ?.language;
      await prefs.setString('audioTrack:${widget.item.id}', '$audioIndex');
      if (language != null && language.isNotEmpty) {
        await prefs.setString('preferredAudioLanguage', language);
        await rememberTrack(audio: language);
      }
    }
  }

  Future<void> tracks(bool audio) async {
    dialogOpen = true;
    hideTimer?.cancel();
    try {
      final action = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StreamBuilder<Track>(
          stream: player.stream.track,
          initialData: player.state.track,
          builder: (context, snapshot) {
            final selected = snapshot.data ?? player.state.track;
            final tracks = player.state.tracks;
            final serverTracks =
                plan?.audioTracks ?? const <ServerAudioTrack>[];
            final serverSubtitleTracks =
                plan?.subtitleTracks ?? const <ServerSubtitleTrack>[];
            final useServer =
                audio &&
                plan?.method != 'DirectPlay' &&
                serverTracks.length > 1;
            return AlertDialog(
              title: Text(audio ? 'Traccia audio' : 'Sottotitoli'),
              content: SizedBox(
                width: 440,
                height: 320,
                child: ListView(
                  children: [
                    if (!audio)
                      FocusTile(
                        autofocus: true,
                        selected:
                            selected.subtitle.id == 'no' ||
                            selectedServerSubtitle == -1,
                        onTap: () async {
                          if (serverSubtitleTracks.isNotEmpty) {
                            Navigator.pop(dialogContext);
                            await switchServerSubtitle(-1);
                            return;
                          }
                          await player.setSubtitleTrack(SubtitleTrack.no());
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setString(
                            'preferredSubtitleLanguage',
                            '__off',
                          );
                          await rememberTrack(subtitle: '__off');
                          await prefs.setString(
                            'subtitleTrack:${widget.item.id}',
                            '-1',
                          );
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                        },
                        child: trackLabel(
                          'Disattivati',
                          selected.subtitle.id == 'no' ||
                              selectedServerSubtitle == -1,
                        ),
                      ),
                    if (useServer)
                      for (final t in serverTracks)
                        FocusTile(
                          selected:
                              (selectedServerAudio ??
                                  serverTracks
                                      .where((s) => s.isDefault)
                                      .firstOrNull
                                      ?.index ??
                                  serverTracks.first.index) ==
                              t.index,
                          onTap: () async {
                            Navigator.pop(dialogContext);
                            try {
                              await switchServerAudio(t.index);
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Cambio audio non riuscito: $e',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                          child: trackLabel(
                            t.label.isEmpty ? 'Audio ${t.index}' : t.label,
                            (selectedServerAudio ??
                                    serverTracks
                                        .where((s) => s.isDefault)
                                        .firstOrNull
                                        ?.index ??
                                    serverTracks.first.index) ==
                                t.index,
                          ),
                        )
                    else if (audio)
                      for (final (index, t) in tracks.audio.indexed)
                        FocusTile(
                          autofocus: index == 0,
                          selected: selected.audio.id == t.id,
                          onTap: () async {
                            await player.setAudioTrack(t);
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.remove('audioTrack:${widget.item.id}');
                            if (t.language?.isNotEmpty == true) {
                              await prefs.setString(
                                'preferredAudioLanguage',
                                t.language!,
                              );
                              await rememberTrack(audio: t.language);
                            }
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                          },
                          child: trackLabel(
                            [t.title, t.language, t.codec, t.id]
                                .whereType<String>()
                                .where((s) => s.isNotEmpty)
                                .join(' · '),
                            selected.audio.id == t.id,
                          ),
                        )
                    else if (serverSubtitleTracks.isNotEmpty)
                      for (final track in serverSubtitleTracks)
                        FocusTile(
                          selected:
                              selectedServerSubtitle == track.index ||
                              (selectedServerSubtitle == null &&
                                  track.isDefault),
                          onTap: () async {
                            Navigator.pop(dialogContext);
                            try {
                              await switchServerSubtitle(track.index);
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Cambio sottotitoli non riuscito: $e',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                          child: trackLabel(
                            track.label.isEmpty
                                ? 'Sottotitolo ${track.index + 1}'
                                : track.label,
                            selectedServerSubtitle == track.index ||
                                (selectedServerSubtitle == null &&
                                    track.isDefault),
                          ),
                        )
                    else
                      for (final t in tracks.subtitle.where(
                        (t) => t.id != 'no',
                      ))
                        FocusTile(
                          selected: selected.subtitle.id == t.id,
                          onTap: () async {
                            await player.setSubtitleTrack(t);
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.remove(
                              'subtitleTrack:${widget.item.id}',
                            );
                            if (t.language?.isNotEmpty == true) {
                              await prefs.setString(
                                'preferredSubtitleLanguage',
                                t.language!,
                              );
                              await rememberTrack(subtitle: t.language);
                            }
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                          },
                          child: trackLabel(
                            [t.title, t.language, t.id]
                                .whereType<String>()
                                .where((s) => s.isNotEmpty)
                                .join(' · '),
                            selected.subtitle.id == t.id,
                          ),
                        ),
                  ],
                ),
              ),
              actions: [
                if (!audio) ...[
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, 'style'),
                    child: const Text('Aspetto'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, 'sync'),
                    child: const Text('Sincronizza'),
                  ),
                ],
                if (!audio && plan != null && widget.item.id.isNotEmpty)
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, 'online'),
                    child: const Text('Cerca online'),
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
      if (action == 'style' && mounted) await subtitleStyleDialog();
      if (action == 'sync' && mounted) {
        await subtitleSync();
      }
      if (action == 'online' && mounted && plan != null) {
        final uri = await showDialog<Uri>(
          context: context,
          builder: (_) => OnlineSubtitlesDialog(
            emby: widget.emby,
            item: widget.item.id,
            source: plan!.sourceId,
          ),
        );
        if (uri != null && mounted) {
          await player.setSubtitleTrack(
            SubtitleTrack.uri(uri.toString(), title: 'Sottotitolo scaricato'),
          );
        }
      }
    } finally {
      dialogOpen = false;
      reveal();
    }
  }

  Future<void> subtitleStyleDialog() async {
    await _playerDialog<void>(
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
                    const SizedBox(height: 12),
                    Text('Anteprima sottotitoli', style: style.textStyle),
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

  Future<void> setSubtitleDelay(int value) async {
    subtitleDelay = clampSubtitleDelay(value);
    final native = player.platform;
    if (native is NativePlayer) {
      await native.setProperty('sub-delay', (subtitleDelay / 1000).toString());
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('subtitleDelayMs', subtitleDelay);
  }

  Future<void> setAutoSubtitleSync(bool value) async {
    setState(() => autoSubtitleSync = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('autoSubtitleSync', value);
  }

  /// Compares the subtitle cue starts with the speech found in the audio and
  /// sets the delay that lines them up. The audio comes from a hidden player
  /// that writes a WAV file, so it works on Windows, Android, iOS and TV.
  /// With [automatic] it stays silent and only runs with the saved option on.
  Future<void> alignSubtitles({bool automatic = false}) async {
    if (subtitleSyncBusy || !mounted) return;
    final current = plan;
    if (current == null ||
        widget.item.external ||
        current.method == 'Link' ||
        current.sourceId.isEmpty ||
        widget.item.id.isEmpty) {
      if (!automatic) {
        setState(
          () => subtitleSyncStatus =
              'Allineamento non disponibile per questo titolo.',
        );
      }
      return;
    }
    var index = selectedServerSubtitle;
    if ((index == null || index < 0) && current.subtitleTracks.isNotEmpty) {
      index =
          current.subtitleTracks
              .where((track) => track.external)
              .firstOrNull
              ?.index ??
          current.subtitleTracks.first.index;
    }
    setState(() {
      subtitleSyncBusy = true;
      subtitleSyncStatus = automatic ? '' : 'Analisi dell\'audio in corso…';
    });
    try {
      var cues = const <SubtitleCue>[];
      if (index != null && index >= 0) {
        try {
          cues = await widget.emby
              .subtitleVtt(widget.item.id, current.sourceId, index)
              .timeout(const Duration(seconds: 10));
        } catch (_) {
          cues = const [];
        }
      }
      if (cues.length < 4) {
        if (!automatic && mounted) {
          setState(
            () => subtitleSyncStatus =
                'Serve un sottotitolo di testo di Emby. Scegli una traccia di testo.',
          );
        }
        return;
      }
      final speech = await analyzeSpeech(
        url: current.url,
        headers: widget.emby.headers,
      );
      if (!mounted) return;
      final result = subtitleOffset(
        cues.map((cue) => cue.start).toList(),
        speech,
      );
      if (result == null) {
        if (!automatic) {
          setState(
            () => subtitleSyncStatus =
                'Lo scarto non è misurabile. Regola i sottotitoli a mano.',
          );
        }
        return;
      }
      final milliseconds = (result.offset * 1000).round();
      if (milliseconds.abs() < 20) {
        if (mounted) {
          setState(
            () => subtitleSyncStatus = 'I sottotitoli sono già allineati.',
          );
        }
        if (!automatic) showHint('Sottotitoli già allineati');
      } else {
        await setSubtitleDelay(milliseconds);
        final label = '${subtitleDelay > 0 ? '+' : ''}$subtitleDelay ms';
        if (mounted) {
          setState(() {
            subtitleSyncStatus = 'Sottotitoli spostati di $label.';
          });
          showHint('Sottotitoli allineati: $label');
        }
      }
    } catch (e) {
      if (!automatic && mounted) {
        setState(() => subtitleSyncStatus = 'Allineamento non riuscito: $e');
      }
    } finally {
      if (mounted) setState(() => subtitleSyncBusy = false);
    }
  }

  Future<void> subtitleSync() async {
    await _playerDialog<void>(
      (dialogContext) => StatefulBuilder(
        builder: (context, refresh) {
          void change(int value) {
            final task = setSubtitleDelay(value);
            refresh(() {});
            unawaited(
              task.catchError((Object error) {
                if (mounted) {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Sincronizzazione non disponibile per questo flusso.',
                      ),
                    ),
                  );
                }
              }),
            );
          }

          return AlertDialog(
            title: const Text('Sincronizza sottotitoli'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Valori positivi ritardano i sottotitoli, negativi li anticipano.',
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '$subtitleDelay ms',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      FocusTile(
                        autofocus: true,
                        onTap: () => change(subtitleDelay - 10),
                        child: const Text('− 10 ms'),
                      ),
                      FocusTile(
                        onTap: () => change(subtitleDelay + 10),
                        child: const Text('+ 10 ms'),
                      ),
                      FocusTile(
                        onTap: () => change(0),
                        child: const Text('Azzera'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () async {
                      final input = await showDialog<String>(
                        context: context,
                        builder: (_) => RemoteTextEditor(
                          label: 'Millisecondi',
                          initial: subtitleDelay.toString(),
                          secret: false,
                        ),
                      );
                      final value = int.tryParse(input?.trim() ?? '');
                      if (value != null && dialogContext.mounted) change(value);
                    },
                    child: const Text('Inserisci valore'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: subtitleSyncBusy
                        ? null
                        : () async {
                            final task = alignSubtitles();
                            refresh(() {});
                            await task;
                            refresh(() {});
                          },
                    child: Text(
                      subtitleSyncBusy
                          ? 'Analisi in corso…'
                          : 'Allinea automaticamente',
                    ),
                  ),
                  if (subtitleSyncStatus.isNotEmpty)
                    Text(
                      subtitleSyncStatus,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12.5, color: textMuted),
                    ),
                  const SizedBox(height: 6),
                  const Text(
                    "Confronta l'inizio delle battute con l'audio dei primi 3 minuti e sposta i sottotitoli dello scarto trovato. Scarica l'audio dal server e funziona con i sottotitoli di testo di Emby.",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: textMuted),
                  ),
                ],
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

  String clock(Duration d) {
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${d.inHours}:${pad(d.inMinutes.remainder(60))}:${pad(d.inSeconds.remainder(60))}';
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

  @override
  Widget build(BuildContext context) {
    final logo = widget.emby.image(widget.item, 'Logo');
    final headers = widget.item.external ? null : widget.emby.headers;
    // viewPadding keeps the camera cutout inset even while the system bars
    // are hidden by the immersive player.
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final safePadding = MediaQuery.paddingOf(context);
    final edge = EdgeInsets.fromLTRB(
      math.max(viewPadding.left, safePadding.left),
      math.max(viewPadding.top, safePadding.top),
      math.max(viewPadding.right, safePadding.right),
      math.max(viewPadding.bottom, safePadding.bottom),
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
            ColorFiltered(
              colorFilter: ColorFilter.matrix(
                videoLook.isDefault || compareLook
                    ? videoLookMatrix()
                    : videoLook.matrix,
              ),
              child: Video(
                key: ValueKey(videoGeneration),
                controller: video,
                controls: NoVideoControls,
                fit: fillScreen ? BoxFit.cover : BoxFit.contain,
                filterQuality: FilterQuality.low,
                subtitleViewConfiguration: subtitleAppearance.view(
                  MediaQuery.sizeOf(context).height,
                ),
              ),
            ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  if (controls) {
                    hideTimer?.cancel();
                    setState(() => controls = false);
                  } else {
                    reveal();
                  }
                },
                onDoubleTapDown: widget.tv
                    ? null
                    : (details) => doubleTapPosition = details.localPosition,
                onDoubleTap: widget.tv
                    ? null
                    : () {
                        final width = MediaQuery.sizeOf(context).width;
                        final x = doubleTapPosition?.dx ?? width / 2;
                        if (x < width * 0.3) {
                          skipBy(-10);
                        } else if (x > width * 0.7) {
                          skipBy(10);
                        } else {
                          togglePlay();
                        }
                      },
                onVerticalDragEnd: widget.tv
                    ? null
                    : (details) {
                        final velocity = details.primaryVelocity ?? 0;
                        if (velocity < -350) {
                          reveal();
                          unawaited(infoDialog());
                        } else if (velocity > 350 && controls) {
                          hideTimer?.cancel();
                          setState(() => controls = false);
                        }
                      },
              ),
            ),
            if (chapters.isNotEmpty)
              ValueListenableBuilder<Duration>(
                valueListenable: playhead,
                builder: (context, at, _) {
                  final action = chapterActionAt(
                    at,
                    chapters,
                    autoSkip: autoSkip,
                  );
                  if (action == null) return const SizedBox.shrink();
                  return Positioned(
                    right: 20 + edge.right,
                    bottom:
                        (controls ? (widget.tv ? 196 : 222) : 36) + edge.bottom,
                    child: FocusTile(
                      focusNode: skipFocus,
                      radius: 999,
                      ringColor: Colors.white,
                      onTap: () {
                        skippedChapters.add(
                          action.chapter.start.inMilliseconds,
                        );
                        seekTo(action.target);
                        showHint(action.label);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .72),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .28),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.skip_next_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              action.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            if (bufferingNow && error.isEmpty && !dialogOpen)
              IgnorePointer(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.only(top: widget.tv ? 92 : 64),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .55),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .10),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: accent,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Caricamento…',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (seekHintIcon != null || seekHint.isNotEmpty)
              IgnorePointer(
                child: Center(
                  child: seekHintIcon != null
                      ? Container(
                          width: 74,
                          height: 74,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .52),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            seekHintIcon,
                            size: 40,
                            color: Colors.white,
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            seekHint,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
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
                  ? const SizedBox.shrink(key: ValueKey('playerHidden'))
                  : Stack(
                      key: const ValueKey('playerControls'),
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
                              Container(
                                decoration: widget.tv
                                    ? const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color(0xdd000000),
                                            Color(0x66000000),
                                            Colors.transparent,
                                          ],
                                          stops: [0, .55, 1],
                                        ),
                                      )
                                    : null,
                                padding: widget.tv
                                    ? const EdgeInsets.fromLTRB(20, 12, 24, 34)
                                    : const EdgeInsets.fromLTRB(12, 8, 14, 14),
                                child: Row(
                                  children: [
                                    if (widget.tv)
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
                                            color: Colors.white.withValues(
                                              alpha: .08,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: .12,
                                              ),
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.arrow_back_rounded,
                                            size: 24,
                                          ),
                                        ),
                                      )
                                    else
                                      controlButton(
                                        Icons.arrow_back_rounded,
                                        'Indietro',
                                        () => Navigator.pop(context),
                                      ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          if (logo != null)
                                            Flexible(
                                              child: SizedBox(
                                                height: widget.tv ? 40 : 32,
                                                child: Artwork(
                                                  url: logo,
                                                  headers: headers,
                                                  fit: BoxFit.contain,
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  fallback: Text(
                                                    widget.item.title,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 20,
                                                      fontWeight:
                                                          FontWeight.w700,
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
                                          const LoonaBrand(
                                            markSize: 28,
                                            fontSize: 18,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              if (error.isNotEmpty)
                                GestureDetector(
                                  onTap: retryPlayback,
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 14,
                                    ),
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
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 15,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        const Text(
                                          'Tocca per riprovare',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              Container(
                                margin: widget.tv
                                    ? EdgeInsets.zero
                                    : const EdgeInsets.fromLTRB(10, 0, 10, 8),
                                decoration: widget.tv
                                    ? const BoxDecoration(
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
                                      )
                                    : BoxDecoration(
                                        borderRadius: BorderRadius.circular(28),
                                        gradient: const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color(0xd91b1926),
                                            Color(0xd90c0b12),
                                          ],
                                        ),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: .14,
                                          ),
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: .45,
                                            ),
                                            blurRadius: 24,
                                            offset: const Offset(0, 10),
                                          ),
                                        ],
                                      ),
                                padding: EdgeInsets.fromLTRB(
                                  widget.tv ? 36 : 16,
                                  widget.tv ? 64 : 14,
                                  widget.tv ? 36 : 16,
                                  widget.tv ? 20 : 14,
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
                                              focusNode: widget.tv
                                                  ? seekFocus
                                                  : null,
                                              canRequestFocus: widget.tv,
                                              onFocusChange: (focused) {
                                                if (widget.tv) {
                                                  setState(
                                                    () => seekFocused = focused,
                                                  );
                                                }
                                              },
                                              onKeyEvent: (node, event) {
                                                if (!widget.tv ||
                                                    event is! KeyDownEvent) {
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
                                                focused:
                                                    widget.tv && seekFocused,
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
                                              padding: EdgeInsets.symmetric(
                                                horizontal: widget.tv ? 16 : 8,
                                                vertical: widget.tv ? 2 : 0,
                                              ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Text(
                                                    clock(current),
                                                    style: widget.tv
                                                        ? timeStyle.copyWith(
                                                            fontSize: 15,
                                                            color: Colors.white,
                                                          )
                                                        : timeStyle,
                                                  ),
                                                  Text(
                                                    clock(total),
                                                    style: widget.tv
                                                        ? timeStyle.copyWith(
                                                            fontSize: 15,
                                                            color: Colors.white
                                                                .withValues(
                                                                  alpha: .6,
                                                                ),
                                                          )
                                                        : timeStyle,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 10),
                                    if (widget.tv)
                                      SizedBox(
                                        height: 56,
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            controlButton(
                                              Icons.tune_rounded,
                                              'Esperienza',
                                              experienceDialog,
                                              focusNode: experienceFocus,
                                            ),
                                            const SizedBox(width: 12),
                                            controlButton(
                                              Icons.replay_10_rounded,
                                              'Indietro 10 s',
                                              () => seekTo(
                                                position -
                                                    const Duration(
                                                      seconds: 10,
                                                    ),
                                              ),
                                              focusNode: rewindFocus,
                                            ),
                                            const SizedBox(width: 12),
                                            controlButton(
                                              isPlaying
                                                  ? Icons.pause_rounded
                                                  : Icons.play_arrow_rounded,
                                              isPlaying
                                                  ? 'Pausa'
                                                  : 'Riproduci',
                                              togglePlay,
                                              focusNode: playFocus,
                                              primary: true,
                                            ),
                                            const SizedBox(width: 12),
                                            controlButton(
                                              Icons.forward_10_rounded,
                                              'Avanti 10 s',
                                              () => seekTo(
                                                position +
                                                    const Duration(
                                                      seconds: 10,
                                                    ),
                                              ),
                                              focusNode: forwardFocus,
                                            ),
                                            const SizedBox(width: 24),
                                            controlButton(
                                              Icons.audiotrack_rounded,
                                              'Audio',
                                              () => tracks(true),
                                              focusNode: audioFocus,
                                            ),
                                            const SizedBox(width: 12),
                                            controlButton(
                                              Icons.info_outline_rounded,
                                              'Trama e cast',
                                              infoDialog,
                                              focusNode: infoFocus,
                                            ),
                                            const SizedBox(width: 12),
                                            controlButton(
                                              Icons.subtitles_rounded,
                                              'Sottotitoli',
                                              () => tracks(false),
                                              focusNode: subtitleFocus,
                                            ),
                                            const SizedBox(width: 12),
                                            controlButton(
                                              Icons.high_quality_rounded,
                                              'Qualità',
                                              qualityDialog,
                                              focusNode: qualityFocus,
                                            ),
                                          ],
                                        ),
                                      )
                                    else
                                      SizedBox(
                                        height: 70,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              controlButton(
                                                Icons.tune_rounded,
                                                'Esperienza',
                                                experienceDialog,
                                              ),
                                              const SizedBox(width: 12),
                                              controlButton(
                                                Icons.replay_10_rounded,
                                                'Indietro 10 s',
                                                () => skipBy(-10),
                                              ),
                                              const SizedBox(width: 18),
                                              controlButton(
                                                isPlaying
                                                    ? Icons.pause_rounded
                                                    : Icons.play_arrow_rounded,
                                                isPlaying
                                                    ? 'Pausa'
                                                    : 'Riproduci',
                                                togglePlay,
                                                primary: true,
                                              ),
                                              const SizedBox(width: 18),
                                              controlButton(
                                                Icons.forward_10_rounded,
                                                'Avanti 10 s',
                                                () => skipBy(10),
                                              ),
                                              const SizedBox(width: 12),
                                              controlButton(
                                                Icons.audiotrack_rounded,
                                                'Audio',
                                                () => tracks(true),
                                              ),
                                              const SizedBox(width: 12),
                                              controlButton(
                                                Icons.info_outline_rounded,
                                                'Trama e cast',
                                                infoDialog,
                                              ),
                                              const SizedBox(width: 12),
                                              controlButton(
                                                Icons.subtitles_rounded,
                                                'Sottotitoli',
                                                () => tracks(false),
                                              ),
                                              const SizedBox(width: 12),
                                              controlButton(
                                                Icons.high_quality_rounded,
                                                'Qualità',
                                                qualityDialog,
                                              ),
                                              if (CastController
                                                  .instance
                                                  .available) ...[
                                                const SizedBox(width: 12),
                                                controlButton(
                                                  Icons.cast_rounded,
                                                  'Trasmetti',
                                                  _castFromPlayer,
                                                ),
                                              ],
                                            ],
                                          ),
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
    );
    if (!widget.tv) return screen;
    return FocusTraversalGroup(
      policy: PlayerTraversalPolicy(_tvMoves()),
      child: screen,
    );
  }
}

/// Shared Emby-style info panel with the "Trama" and "Cast" tabs, used by
/// the phone, tablet, desktop and TV players.
class PlayerInfoTabs extends StatelessWidget {
  final LoonaItem item;
  final EmbyClient emby;
  final double height;
  const PlayerInfoTabs({
    super.key,
    required this.item,
    required this.emby,
    this.height = 380,
  });

  Widget _castTile(LoonaPerson person) {
    Uri? photo;
    if (person.id.isNotEmpty && person.imageTag.isNotEmpty) {
      photo = emby.endpoint(
        'Items/${person.id}/Images/Primary',
        {'maxWidth': '160'},
      );
    }
    final role = person.roleLabel;
    return Container(
      width: 210,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
      ),
      child: Row(
        children: [
          ClipOval(
            child: SizedBox(
              width: 42,
              height: 42,
              child: Artwork(
                url: photo,
                headers: emby.headers,
                fallback: const ColoredBox(
                  color: panel,
                  child: Icon(
                    Icons.person_rounded,
                    size: 22,
                    color: textMuted,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: textMain,
                  ),
                ),
                if (role.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    role,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: textMuted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final people = item.people;
    return SizedBox(
      width: 480,
      height: height,
      child: DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .06),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: .08)),
            ),
            child: TabBar(
              dividerColor: Colors.transparent,
              indicatorSize: TabBarIndicatorSize.tab,
              indicator: BoxDecoration(
                color: accent.withValues(alpha: .26),
                borderRadius: BorderRadius.circular(999),
              ),
              labelColor: Colors.white,
              unselectedLabelColor: textMuted,
              labelStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              tabs: const [Tab(text: 'Trama'), Tab(text: 'Cast')],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: TabBarView(
              children: [
                SingleChildScrollView(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Text(
                      item.overview.isEmpty
                          ? 'Nessuna trama disponibile.'
                          : item.overview,
                      style: const TextStyle(
                        fontSize: 14.5,
                        height: 1.5,
                        color: Color(0xd9f3f1fb),
                      ),
                    ),
                  ),
                ),
                people.isEmpty
                    ? const Align(
                        alignment: Alignment.topLeft,
                        child: Text(
                          'Nessun cast disponibile.',
                          style: TextStyle(fontSize: 14, color: textMuted),
                        ),
                      )
                    : SingleChildScrollView(
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final person in people) _castTile(person),
                          ],
                        ),
                      ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class OnlineSubtitlesDialog extends StatefulWidget {
  final EmbyClient emby;
  final String item, source;
  const OnlineSubtitlesDialog({
    super.key,
    required this.emby,
    required this.item,
    required this.source,
  });
  @override
  State<OnlineSubtitlesDialog> createState() => _OnlineSubtitlesDialogState();
}

class _OnlineSubtitlesDialogState extends State<OnlineSubtitlesDialog> {
  static const languages = {
    'ita': 'Italiano',
    'eng': 'Inglese',
    'fra': 'Francese',
    'deu': 'Tedesco',
    'spa': 'Spagnolo',
    'por': 'Portoghese',
    'jpn': 'Giapponese',
    'kor': 'Coreano',
    'zho': 'Cinese',
    'ara': 'Arabo',
  };
  String language = 'ita', message = '';
  bool busy = false;
  List<RemoteSubtitle> results = [];

  Future<void> search() async {
    setState(() {
      busy = true;
      message = '';
      results = [];
    });
    try {
      final found = await widget.emby.searchSubtitles(
        widget.item,
        widget.source,
        language,
      );
      if (mounted) {
        setState(() {
          results = found;
          if (found.isEmpty) message = 'Nessun sottotitolo trovato.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => message =
              'Ricerca non riuscita. Verifica provider e permessi Emby. $e',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> download(RemoteSubtitle subtitle) async {
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final uri = await widget.emby.downloadSubtitle(
        widget.item,
        widget.source,
        subtitle,
      );
      if (mounted) Navigator.pop(context, uri);
    } catch (e) {
      if (mounted) setState(() => message = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Sottotitoli online'),
    content: SizedBox(
      width: 460,
      height: 380,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'La ricerca usa i provider Emby. Il download aggiunge il sottotitolo alla libreria del server.',
          ),
          Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  value: language,
                  autofocus: true,
                  isExpanded: true,
                  items: [
                    for (final entry in languages.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() {
                              language = value;
                              results = [];
                              message = '';
                            });
                          }
                        },
                ),
              ),
              TextButton(
                onPressed: busy ? null : search,
                child: const Text('Cerca'),
              ),
            ],
          ),
          if (busy) const LinearProgressIndicator(),
          if (message.isNotEmpty) Text(message),
          Expanded(
            child: ListView(
              children: [
                for (final result in results)
                  FocusTile(
                    onTap: busy ? () {} : () => download(result),
                    child: ListTile(
                      title: Text(
                        result.name.isEmpty ? result.language : result.name,
                      ),
                      subtitle: Text(
                        [
                          result.provider,
                          if (result.exact) 'Corrispondenza esatta',
                          if (result.hearingImpaired) 'SDH',
                        ].where((s) => s.isNotEmpty).join(' · '),
                      ),
                      trailing: const Icon(Icons.download),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Chiudi'),
      ),
    ],
  );
}

class _DiagnosticsDialog extends StatefulWidget {
  final Player player;
  final PlaybackPlan? plan;
  final PlayerQuality quality;
  final String videoMode, nativeError;
  final double rate;
  final bool fillScreen;
  final DialogueBoost dialogueBoost;
  final LoonaItem item;
  const _DiagnosticsDialog({
    required this.player,
    required this.plan,
    required this.quality,
    required this.videoMode,
    required this.nativeError,
    required this.rate,
    required this.fillScreen,
    required this.dialogueBoost,
    required this.item,
  });
  @override
  State<_DiagnosticsDialog> createState() => _DiagnosticsDialogState();
}

class _DiagnosticsDialogState extends State<_DiagnosticsDialog> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  String get sourceNote {
    final method = widget.plan?.method ?? '';
    if (method == 'DirectPlay') {
      return 'File originale dal server, nessuna conversione.';
    }
    if (method == 'DirectStream') {
      return 'Il server rimuxa il file senza ricodificare il video.';
    }
    if (method == 'Transcode') {
      return 'Il server converte il video in H.264 per questo dispositivo.';
    }
    if (method == 'Link') {
      return 'Collegamento diretto, nessun server in mezzo.';
    }
    return 'Origine non ancora disponibile.';
  }

  String get decodeNote {
    if (!Platform.isAndroid) {
      return 'Decodifica gestita dal sistema operativo.';
    }
    return switch (widget.videoMode) {
      'software' =>
        'La GPU non ha aperto il formato: uso decodifica software, più carico per la CPU.',
      'embed' => 'Uscita video diretta MediaCodec.',
      _ => 'Decodifica hardware MediaCodec con uscita GPU.',
    };
  }

  Widget row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 132,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: textMuted),
          ),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = widget.player.state;
    final video = state.videoParams;
    final audio = state.audioParams;
    final resolution = (video.w != null && video.h != null)
        ? '${video.w}×${video.h}${video.pixelformat == null ? '' : ' · ${video.pixelformat}'}'
        : (state.width != null && state.height != null
              ? '${state.width}×${state.height}'
              : 'Non ancora noto');
    final codec = [
      state.track.video.codec,
      state.track.video.title,
    ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
    final audioInfo = [
      state.track.audio.codec,
      audio.sampleRate == null ? null : '${audio.sampleRate} Hz',
      audio.channels,
    ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
    final rate = widget.rate == widget.rate.roundToDouble()
        ? '${widget.rate.round()}×'
        : '${widget.rate.toStringAsFixed(2)}×';
    return AlertDialog(
      title: const Text('Diagnostica'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              row('Origine', sourceNote),
              row('Qualità', widget.quality.label),
              row('Decoder', decodeNote),
              row('Risoluzione', resolution),
              row('Codec video', codec.isEmpty ? 'Non ancora noto' : codec),
              row('Audio', audioInfo.isEmpty ? 'Non ancora noto' : audioInfo),
              row(
                'Buffer',
                '${state.buffer.inSeconds} s${state.buffering ? ' · in attesa' : ''}',
              ),
              row('Velocità', rate),
              row(
                'Schermo',
                widget.fillScreen
                    ? 'Riempito, bande nere tagliate'
                    : 'Adattato con bande nere',
              ),
              row(
                'Voce',
                widget.dialogueBoost.isOff
                    ? 'Originale'
                    : 'Dialog Boost ${widget.dialogueBoost.name}',
              ),
              row('Stato', state.playing ? 'In riproduzione' : 'In pausa'),
              if (widget.nativeError.isNotEmpty)
                row('Ultimo errore', widget.nativeError),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Chiudi'),
        ),
      ],
    );
  }
}
