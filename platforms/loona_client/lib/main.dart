import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'catalog.dart';

const ink = Color(0xff10121c);
const panel = Color(0xff191c2b);
const accent = Color(0xffb3a0ff);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const LoonaApp());
}

class LoonaApp extends StatelessWidget {
  const LoonaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Loona',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: ink,
      colorScheme: const ColorScheme.dark(primary: accent, surface: panel),
      focusColor: accent.withValues(alpha: .25),
    ),
    home: const LibraryPage(),
  );
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final emby = EmbyClient();
  final address = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  List<LoonaItem> items = [];
  String section = 'Home', error = '';
  bool busy = false, connected = false;
  bool tv = false;
  @override
  void initState() {
    super.initState();
    loadPreferences();
  }

  Future<void> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    address.text = prefs.getString('server') ?? '';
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
    if (tv) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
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
      final result = await emby.items();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('server', address.text.trim());
      password.clear();
      if (mounted) {
        setState(() {
          items = result;
          connected = true;
          section = 'Home';
        });
      }
    } catch (e) {
      emby.disconnect();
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

  void open(LoonaItem item) {
    final local = item.external
        ? items
              .where((e) => e.imdb.isNotEmpty && e.imdb == item.imdb)
              .firstOrNull
        : null;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            DetailPage(item: local ?? item, emby: emby, library: items),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!connected) {
      return Scaffold(
        body: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset('assets/branding/loona-icon.png', width: 72, height: 72),
                    const SizedBox(height: 12),
                    const Text(
                      'Loona',
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.bold,
                        color: accent,
                      ),
                    ),
                    const Text('Connetti il tuo server Emby'),
                    const SizedBox(height: 24),
                    TextField(
                      controller: address,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Indirizzo server',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: username,
                      decoration: const InputDecoration(
                        labelText: 'Nome utente',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: password,
                      obscureText: true,
                      onSubmitted: (_) => connect(),
                      decoration: const InputDecoration(labelText: 'Password'),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: busy ? null : connect,
                      child: Text(busy ? 'Connessione…' : 'Connetti'),
                    ),
                    if (error.isNotEmpty)
                      Text(
                        error,
                        style: const TextStyle(color: Colors.orangeAccent),
                      ),
                  ],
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
          final side = constraints.maxWidth >= 850;
          final nav = ['Home', 'Film', 'Serie TV'];
          Widget navButton(String name, IconData icon) => FocusTile(
            selected: section == name,
            onTap: () => setState(() => section = name),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22),
                const SizedBox(width: 12),
                Text(name),
              ],
            ),
          );
          final navigation = Flex(
            direction: side ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: side
                ? CrossAxisAlignment.stretch
                : CrossAxisAlignment.center,
            children: [
              if (side)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Image(image: AssetImage('assets/branding/loona-icon.png'), width: 38, height: 38),
                      SizedBox(width: 10),
                      Text('Loona', style: TextStyle(fontSize: 30, color: accent, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              for (int i = 0; i < nav.length; i++)
                navButton(nav[i], [Icons.home, Icons.movie, Icons.tv][i]),
              if (side) const Spacer(),
              IconButton(
                tooltip: 'Disconnetti',
                onPressed: () {
                  emby.disconnect();
                  setState(() {
                    connected = false;
                    items = [];
                  });
                },
                icon: const Icon(Icons.logout),
              ),
            ],
          );
          final content = LibraryGrid(
            items: visible,
            title: section,
            emby: emby,
            open: open,
            tv: tv,
          );
          return side
              ? Row(
                  children: [
                    SizedBox(
                      width: 210,
                      child: ColoredBox(color: panel, child: navigation),
                    ),
                    Expanded(child: content),
                  ],
                )
              : Column(
                  children: [
                    SafeArea(
                      bottom: false,
                      child: ColoredBox(color: panel, child: navigation),
                    ),
                    Expanded(child: content),
                  ],
                );
        },
      ),
    );
  }
}

class FocusTile extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool selected, autofocus;
  const FocusTile({
    super.key,
    required this.child,
    required this.onTap,
    this.selected = false,
    this.autofocus = false,
  });
  @override
  State<FocusTile> createState() => _FocusTileState();
}

class _FocusTileState extends State<FocusTile> {
  bool focused = false;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(3),
    child: Material(
      color: widget.selected
          ? accent.withValues(alpha: .22)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        autofocus: widget.autofocus,
        borderRadius: BorderRadius.circular(12),
        onFocusChange: (v) => setState(() => focused = v),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: focused ? accent : Colors.transparent,
              width: 3,
            ),
          ),
          padding: const EdgeInsets.all(8),
          child: widget.child,
        ),
      ),
    ),
  );
}

class LibraryGrid extends StatelessWidget {
  final List<LoonaItem> items;
  final String title;
  final EmbyClient emby;
  final ValueChanged<LoonaItem> open;
  final bool tv;
  const LibraryGrid({
    super.key,
    required this.items,
    required this.title,
    required this.emby,
    required this.open,
    required this.tv,
  });
  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Text(
            title,
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: tv ? 230 : 190,
            childAspectRatio: .62,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => TitleTile(
              item: items[i],
              emby: emby,
              onTap: () => open(items[i]),
              autofocus: tv && i == 0,
            ),
            childCount: items.length,
          ),
        ),
      ),
    ],
  );
}

class Artwork extends StatelessWidget {
  final Uri? url;
  final Uri? alternate;
  final Map<String, String>? headers;
  final BoxFit fit;
  final Widget fallback;
  const Artwork({
    super.key,
    required this.url,
    this.alternate,
    this.headers,
    this.fit = BoxFit.cover,
    this.fallback = const ColoredBox(
      color: panel,
      child: Center(child: Icon(Icons.movie)),
    ),
  });
  @override
  Widget build(BuildContext context) {
    Widget backup() => alternate == null
        ? fallback
        : Image.network(
            alternate.toString(),
            fit: fit,
            alignment: Alignment.center,
            errorBuilder: (_, __, ___) => fallback,
          );
    if (url == null) return backup();
    return Image.network(
      url.toString(),
      headers: headers,
      fit: fit,
      alignment: Alignment.center,
      errorBuilder: (_, __, ___) => backup(),
      loadingBuilder: (c, child, progress) =>
          progress == null ? child : fallback,
    );
  }
}

class TitleTile extends StatelessWidget {
  final LoonaItem item;
  final EmbyClient emby;
  final VoidCallback onTap;
  final bool autofocus;
  const TitleTile({
    super.key,
    required this.item,
    required this.emby,
    required this.onTap,
    this.autofocus = false,
  });
  @override
  Widget build(BuildContext context) => FocusTile(
    onTap: onTap,
    autofocus: autofocus,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: SizedBox.expand(
              child: Artwork(
                url: emby.image(item, 'Primary'),
                alternate: catalogArtwork(item.imdb, 'poster'),
                headers: item.external ? null : emby.headers,
              ),
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class DetailPage extends StatefulWidget {
  final LoonaItem item;
  final EmbyClient emby;
  final List<LoonaItem> library;
  const DetailPage({
    super.key,
    required this.item,
    required this.emby,
    required this.library,
  });
  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  late LoonaItem item = widget.item;
  final cinema = CinemaCatalog(http.Client());
  List<LoonaItem> similar = [];
  List<LoonaItem> directed = [];
  List<String> cast = [];
  Uri? externalLogo;
  String notice = '';
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    cinema.client.close();
    super.dispose();
  }

  Future<void> load() async {
    try {
      if (!item.external) {
        final details = await widget.emby.get(
          'Users/${widget.emby.userId}/Items/${item.id}',
          {'Fields': 'Overview,People,ProviderIds,Genres'},
        );
        if (!mounted) return;
        item = LoonaItem.emby(details);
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
        cast = item.cast.isNotEmpty ? item.cast : (external?.cast ?? []);
        if (!item.external && external != null) {
          externalLogo = Uri.tryParse(external.logo);
          if (externalLogo?.hasScheme != true) externalLogo = null;
        }
      });
      if (external != null && item.type == 'Movie') {
        final title = external;
        await Future.wait([
          () async {
            try {
              final result = await cinema.similar(title);
              if (mounted) setState(() => similar = result);
            } catch (_) {}
          }(),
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
          cast = item.cast;
          notice = 'Catalogo esterno non disponibile.';
        });
      }
    }
  }

  void open(LoonaItem title) {
    final local = widget.library
        .where((e) => e.imdb.isNotEmpty && e.imdb == title.imdb)
        .firstOrNull;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailPage(
          item: local ?? title,
          emby: widget.emby,
          library: widget.library,
        ),
      ),
    );
  }

  void play() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PlaybackPage(item: item, emby: widget.emby),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final emby = widget.emby;
    final backdrop =
        emby.image(item, 'Backdrop') ?? emby.image(item, 'Primary');
    final logo = emby.image(item, 'Logo');
    final headers = item.external ? null : emby.headers;
    final children =
        widget.library
            .where(
              (e) => e.type == 'Episode' && text(e.raw['SeriesId']) == item.id,
            )
            .toList()
          ..sort((a, b) {
            final season = ((a.raw['ParentIndexNumber'] as num?) ?? 0)
                .compareTo((b.raw['ParentIndexNumber'] as num?) ?? 0);
            return season != 0
                ? season
                : ((a.raw['IndexNumber'] as num?) ?? 0).compareTo(
                    (b.raw['IndexNumber'] as num?) ?? 0,
                  );
          });
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: 440,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Artwork(
                    url: backdrop,
                    alternate: catalogArtwork(item.imdb, 'background'),
                    headers: headers,
                    fallback: const ColoredBox(color: ink),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x33000000), Color(0x0010121c), ink],
                        stops: [0, .5, 1],
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: BackButton(
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (logo != null || externalLogo != null)
                            SizedBox(
                              width: 350,
                              height: 100,
                              child: Artwork(
                                url: logo,
                                alternate: externalLogo,
                                headers: headers,
                                fit: BoxFit.contain,
                                fallback: Text(
                                  item.title,
                                  style: const TextStyle(
                                    fontSize: 38,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            )
                          else
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontSize: 38,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          Text(
                            [
                              if (item.year > 0) '${item.year}',
                              item.type == 'Series' ? 'Serie TV' : 'Film',
                            ].join(' · '),
                          ),
                          if (!item.external && item.type != 'Series')
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: FilledButton.icon(
                                onPressed: play,
                                icon: const Icon(Icons.play_arrow),
                                label: Text(
                                  item.resume > 0 ? 'Riprendi' : 'Riproduci',
                                ),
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
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.overview.isNotEmpty) ...[
                    const Text(
                      'Trama',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(item.overview),
                  ],
                  if (cast.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text(
                      'Cast e regia',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(
                      height: 175,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: cast.length,
                        itemBuilder: (_, i) => SizedBox(
                          width: 112,
                          child: PersonTile(
                            name: cast[i],
                            item: item,
                            emby: emby,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => PersonPage(
                                  name: cast[i],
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
                    const SizedBox(height: 24),
                    const Text(
                      'Episodi',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    for (final episode in children)
                      FocusTile(
                        onTap: () => open(episode),
                        child: Text(episode.title),
                      ),
                  ],
                  if (similar.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text(
                      'Film simili',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(
                      height: 175,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: similar.length,
                        itemBuilder: (_, i) => SizedBox(
                          width: 190,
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
                    const SizedBox(height: 24),
                    const Text(
                      'Dallo stesso regista',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(
                      height: 175,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: directed.length,
                        itemBuilder: (_, i) => SizedBox(
                          width: 190,
                          child: TitleTile(
                            item: directed[i],
                            emby: emby,
                            onTap: () => open(directed[i]),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (notice.isNotEmpty) Text(notice),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PersonTile extends StatefulWidget {
  final String name;
  final LoonaItem item;
  final EmbyClient emby;
  final VoidCallback onTap;
  const PersonTile({
    super.key,
    required this.name,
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
      onTap: widget.onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox.expand(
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
          ),
          Text(widget.name, maxLines: 2, overflow: TextOverflow.ellipsis),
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

class PlaybackPage extends StatefulWidget {
  final LoonaItem item;
  final EmbyClient emby;
  const PlaybackPage({super.key, required this.item, required this.emby});
  @override
  State<PlaybackPage> createState() => _PlaybackPageState();
}

class _PlaybackPageState extends State<PlaybackPage> {
  late final Player player = Player(
    configuration: const PlayerConfiguration(
      title: 'Loona',
      bufferSize: 64 * 1024 * 1024,
    ),
  );
  late final VideoController video = VideoController(
    player,
    configuration: const VideoControllerConfiguration(
      hwdec: 'auto-safe',
      enableHardwareAcceleration: true,
    ),
  );
  StreamSubscription<String>? errors;
  StreamSubscription<Duration>? positions;
  PlaybackPlan? plan;
  Duration position = Duration.zero;
  int lastReport = -10;
  bool retried = false, recovering = false, controls = true;
  bool passthrough = false;
  Timer? hideTimer;
  String error = '';
  void reveal() {
    if (!mounted) return;
    setState(() => controls = true);
    hideTimer?.cancel();
    hideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && error.isEmpty) setState(() => controls = false);
    });
  }

  @override
  void initState() {
    super.initState();
    errors = player.stream.error.listen((_) => recover());
    positions = player.stream.position.listen((p) {
      position = p;
      if (p.inSeconds - lastReport >= 10) {
        lastReport = p.inSeconds;
        report('Sessions/Playing/Progress');
      }
    });
    start();
  }

  Future<void> start() async {
    try {
      final native = player.platform;
      if (native is NativePlayer) {
        await native.setProperty('audio-channels', 'auto');
      }
      plan = await widget.emby.playback(widget.item);
      if (!mounted) return;
      position = Duration(seconds: widget.item.resume.floor());
      await player.open(
        Media(
          plan!.url.toString(),
          httpHeaders: widget.emby.headers,
          start: position,
        ),
      );
      report('Sessions/Playing');
      reveal();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> recover() async {
    if (!mounted || recovering) return;
    if (retried || plan?.method == 'Transcode') {
      setState(
        () => error =
            'Riproduzione non riuscita. Verifica il server e il formato.',
      );
      return;
    }
    retried = true;
    recovering = true;
    try {
      final next = await widget.emby.playback(widget.item, transcode: true);
      if (!mounted) return;
      plan = next;
      await player.open(
        Media(
          next.url.toString(),
          httpHeaders: widget.emby.headers,
          start: position,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      recovering = false;
    }
  }

  void report(String endpoint) {
    final current = plan;
    if (current == null) return;
    unawaited(
      widget.emby
          .post(endpoint, {
            'ItemId': widget.item.id,
            'MediaSourceId': current.sourceId,
            if (current.sessionId.isNotEmpty)
              'PlaySessionId': current.sessionId,
            'PositionTicks': position.inMilliseconds * 10000,
            'PlayMethod': current.method,
            'IsPaused': !player.state.playing,
          })
          .then((_) {})
          .catchError((_) {}),
    );
  }

  @override
  void dispose() {
    report('Sessions/Playing/Stopped');
    errors?.cancel();
    positions?.cancel();
    hideTimer?.cancel();
    player.dispose();
    super.dispose();
  }

  Future<void> tracks(bool audio) async {
    final tracks = player.state.tracks;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(audio ? 'Traccia audio' : 'Sottotitoli'),
          content: SizedBox(
            width: 350,
            child: ListView(
              shrinkWrap: true,
              children: [
                if (audio)
                  SwitchListTile(
                    title: const Text('Pass-through audio'),
                    subtitle: const Text('Richiede un’uscita compatibile.'),
                    value: passthrough,
                    onChanged: (value) async {
                      final native = player.platform;
                      if (native is NativePlayer) {
                        await native.setProperty(
                          'audio-spdif',
                          value ? 'ac3,eac3,dts,dts-hd,truehd' : '',
                        );
                        if (mounted) setState(() => passthrough = value);
                        update(() {});
                      }
                    },
                  ),
                if (audio)
                  for (final t in tracks.audio)
                    ListTile(
                      title: Text(
                        [t.title, t.language, t.codec, t.id]
                            .whereType<String>()
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                      ),
                      onTap: () {
                        player.setAudioTrack(t);
                        Navigator.pop(context);
                      },
                    )
                else
                  for (final t in tracks.subtitle)
                    ListTile(
                      title: Text(
                        [t.title, t.language, t.id]
                            .whereType<String>()
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                      ),
                      onTap: () {
                        player.setSubtitleTrack(t);
                        Navigator.pop(context);
                      },
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String clock(Duration d) {
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${d.inHours}:${pad(d.inMinutes.remainder(60))}:${pad(d.inSeconds.remainder(60))}';
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (node, event) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      final wasHidden = !controls;
      reveal();
      return wasHidden ? KeyEventResult.handled : KeyEventResult.ignored;
    },
    child: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Video(
            controller: video,
            controls: NoVideoControls,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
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
            ),
          ),
          if (controls || error.isNotEmpty)
            SafeArea(
              child: Column(
                children: [
                  Container(
                    color: Colors.black54,
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back),
                        ),
                        Expanded(
                          child: Text(
                            widget.item.title,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (error.isNotEmpty)
                    Center(
                      child: Text(
                        error,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  Container(
                    color: Colors.black54,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        StreamBuilder<Duration>(
                          stream: player.stream.duration,
                          initialData: Duration.zero,
                          builder: (context, duration) =>
                              StreamBuilder<Duration>(
                                stream: player.stream.position,
                                initialData: position,
                                builder: (context, pos) {
                                  final total = duration.data ?? Duration.zero,
                                      current = pos.data ?? Duration.zero;
                                  final max = total.inMilliseconds
                                      .toDouble()
                                      .clamp(1.0, double.infinity);
                                  return Column(
                                    children: [
                                      Slider(
                                        value: current.inMilliseconds
                                            .toDouble()
                                            .clamp(0.0, max),
                                        max: max,
                                        onChanged: total == Duration.zero
                                            ? null
                                            : (v) => player.seek(
                                                Duration(
                                                  milliseconds: v.round(),
                                                ),
                                              ),
                                      ),
                                      Text(
                                        '${clock(current)} / ${clock(total)}',
                                      ),
                                    ],
                                  );
                                },
                              ),
                        ),
                        Wrap(
                          alignment: WrapAlignment.center,
                          children: [
                            IconButton(
                              tooltip: 'Indietro 10 s',
                              onPressed: () => player.seek(
                                position - const Duration(seconds: 10),
                              ),
                              icon: const Icon(Icons.replay_10),
                            ),
                            StreamBuilder<bool>(
                              stream: player.stream.playing,
                              initialData: false,
                              builder: (_, state) => IconButton(
                                tooltip: 'Play / pausa',
                                onPressed: player.playOrPause,
                                icon: Icon(
                                  state.data == true
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Avanti 10 s',
                              onPressed: () => player.seek(
                                position + const Duration(seconds: 10),
                              ),
                              icon: const Icon(Icons.forward_10),
                            ),
                            IconButton(
                              tooltip: 'Audio',
                              onPressed: () => tracks(true),
                              icon: const Icon(Icons.audiotrack),
                            ),
                            IconButton(
                              tooltip: 'Sottotitoli',
                              onPressed: () => tracks(false),
                              icon: const Icon(Icons.subtitles),
                            ),
                          ],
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
}
