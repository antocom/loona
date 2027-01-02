import 'dart:convert';
import 'package:http/http.dart' as http;
import 'smart_playback.dart';

Map<String, dynamic> object(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : {};
List<dynamic> array(dynamic value) => value is List ? value : [];
String text(dynamic value) => value?.toString() ?? '';

String trailerUrl(Map<String, dynamic> data) {
  final candidates = array(
    data['trailerStreams'] ?? data['trailers'] ?? data['videos'],
  );
  for (final candidate in candidates) {
    if (candidate is! Map) {
      final direct = directTrailer(text(candidate));
      if (direct.isNotEmpty) return direct;
      continue;
    }
    final entry = object(candidate);
    final explicit = text(entry['url'] ?? entry['Url'] ?? entry['link']);
    final youtubeId = text(
      entry['ytId'] ?? entry['youtubeId'] ?? entry['key'] ?? entry['source'],
    );
    final value = explicit.isNotEmpty ? explicit : youtubeTrailer(youtubeId);
    final direct = directTrailer(value);
    if (direct.isNotEmpty) return direct;
  }
  return '';
}

String youtubeTrailer(String value) {
  final id = value.trim();
  if (id.isEmpty) return '';
  if (id.startsWith('http://') || id.startsWith('https://')) return id;
  if (RegExp(r'^[A-Za-z0-9_-]{6,}$').hasMatch(id)) {
    return 'https://www.youtube.com/watch?v=$id';
  }
  return '';
}

String directTrailer(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri != null &&
      ['http', 'https'].contains(uri.scheme) &&
      uri.host.isNotEmpty) {
    return uri.toString();
  }
  return '';
}

DateTime? parseDate(dynamic value) {
  final raw = text(value).trim();
  if (raw.isEmpty) return null;
  var normalized = raw;
  final match = RegExp(r'^(.*\.)(\d+)(.*)$').firstMatch(raw);
  if (match != null) {
    final digits = match.group(2)!;
    normalized =
        '${match.group(1)}${digits.padRight(3, '0').substring(0, 3)}${match.group(3)}';
  }
  return DateTime.tryParse(normalized)?.toLocal();
}

/// A person linked to a title: an actor with the character name, or a crew
/// member such as the director or the writer.
class LoonaPerson {
  final String id, name, role, type, imageTag;
  const LoonaPerson({
    this.id = '',
    required this.name,
    this.role = '',
    this.type = '',
    this.imageTag = '',
  });
  factory LoonaPerson.emby(Map<String, dynamic> m) => LoonaPerson(
    id: text(m['Id']),
    name: text(m['Name']),
    role: text(m['Role']),
    type: text(m['Type']),
    imageTag: text(m['PrimaryImageTag']),
  );
  String get roleLabel => personRoleLabel(type, role);
}

/// Turns an Emby person type and role into the short Italian credit label:
/// the character name for actors, the job for the crew.
String personRoleLabel(String type, String role) {
  final normalized = type.toLowerCase().replaceAll(' ', '');
  final value = role.trim();
  final acting =
      normalized == 'actor' ||
      normalized == 'gueststar' ||
      normalized == 'guest' ||
      normalized == 'voice';
  if (acting) return value.isEmpty ? 'Cast' : value;
  final mapped = switch (normalized) {
    'director' => 'Regia',
    'writer' || 'screenplay' || 'novel' || 'author' => 'Sceneggiatura',
    'producer' || 'coproducer' => 'Produzione',
    'executiveproducer' => 'Produzione esecutiva',
    'composer' || 'music' => 'Colonna sonora',
    'cinematography' || 'directorofphotography' => 'Fotografia',
    'editor' => 'Montaggio',
    'productiondesigner' || 'artdirector' => 'Scenografia',
    'costumedesigner' => 'Costumi',
    'makeup' || 'makeupartist' => 'Trucco',
    'sound' || 'sounddesigner' || 'soundeditor' => 'Suono',
    'visualeffects' => 'Effetti visivi',
    'choreographer' => 'Coreografia',
    'creator' => 'Creazione',
    'consultant' => 'Consulenza',
    _ => '',
  };
  if (mapped.isNotEmpty) return mapped;
  if (value.isNotEmpty) return value;
  if (type.trim().isEmpty) return '';
  return type[0].toUpperCase() + type.substring(1);
}

class LoonaItem {
  final String id, title, type, overview, imdb, logo, backdrop, poster, trailer;
  final int year;
  final bool external;
  bool watched;
  double resume;
  final double duration;
  final double? communityRating, criticRating, imdbRating;
  final DateTime? dateCreated, lastPlayed;
  final List<String> cast, directors, genres;
  final List<LoonaPerson> people;
  final Map<String, dynamic> raw;
  LoonaItem({
    required this.id,
    required this.title,
    required this.type,
    this.overview = '',
    this.imdb = '',
    this.logo = '',
    this.backdrop = '',
    this.poster = '',
    this.trailer = '',
    this.year = 0,
    this.external = false,
    this.watched = false,
    this.resume = 0,
    this.duration = 0,
    this.communityRating,
    this.criticRating,
    this.imdbRating,
    this.dateCreated,
    this.lastPlayed,
    this.cast = const [],
    this.directors = const [],
    this.genres = const [],
    this.people = const [],
    this.raw = const {},
  });

  factory LoonaItem.emby(Map<String, dynamic> m) {
    final tags = object(m['ImageTags']);
    final providers = object(m['ProviderIds']);
    final user = object(m['UserData']);
    final people = array(m['People'])
        .map(object)
        .map(LoonaPerson.emby)
        .where((person) => person.name.isNotEmpty)
        .toList();
    return LoonaItem(
      id: text(m['Id']),
      title: text(m['Name']),
      type: text(m['Type']),
      overview: text(m['Overview']),
      year: (m['ProductionYear'] as num?)?.toInt() ?? 0,
      imdb: text(providers['Imdb'] ?? providers['IMDb']),
      logo: tags.containsKey('Logo')
          ? text(m['Id'])
          : text(m['ParentLogoItemId']),
      backdrop: array(m['BackdropImageTags']).isNotEmpty
          ? text(m['Id'])
          : text(m['ParentBackdropItemId']),
      poster: tags.containsKey('Primary')
          ? text(m['Id'])
          : text(m['ParentThumbItemId']),
      watched: user['Played'] == true,
      resume: ((user['PlaybackPositionTicks'] as num?) ?? 0) / 10000000,
      duration: ((m['RunTimeTicks'] as num?) ?? 0) / 10000000,
      communityRating: (m['CommunityRating'] as num?)?.toDouble(),
      criticRating: (m['CriticRating'] as num?)?.toDouble(),
      imdbRating: double.tryParse(text(m['imdbRating'])),
      dateCreated: parseDate(m['DateCreated']),
      lastPlayed: parseDate(user['LastPlayedDate']),
      people: people,
      cast: people.map((p) => p.name).toList(),
      directors: people
          .where((p) => p.type == 'Director')
          .map((p) => p.name)
          .toList(),
      genres: array(m['Genres']).map(text).toList(),
      trailer: trailerUrl(m),
      raw: m,
    );
  }

  factory LoonaItem.cinema(Map<String, dynamic> m) => LoonaItem(
    id: text(m['id']),
    imdb: text(m['id']),
    title: text(m['name']),
    type: m['type'] == 'series' ? 'Series' : 'Movie',
    external: true,
    overview: text(m['description']),
    year: int.tryParse(text(m['releaseInfo']).split('-').first) ?? 0,
    poster: text(m['poster']),
    trailer: trailerUrl(m),
    imdbRating: double.tryParse(text(m['imdbRating'])),
    backdrop: text(m['background']),
    logo: text(m['logo']),
    cast: array(m['cast']).map(text).toList(),
    directors: array(m['director']).map(text).toList(),
    people: [
      for (final name in array(m['director']).map(text))
        if (name.isNotEmpty)
          LoonaPerson(name: name, role: 'Regia', type: 'Director'),
      for (final name in array(m['cast']).map(text))
        if (name.isNotEmpty) LoonaPerson(name: name, role: 'Cast', type: 'Actor'),
    ],
    genres: array(m['genres'] ?? m['genre']).map(text).toList(),
    raw: m,
  );
}

List<LoonaItem> childrenOf(LoonaItem parent, List<LoonaItem> library) {
  final children = library.where((entry) {
    if (parent.type == 'Series') {
      return entry.type == 'Season' &&
          (text(entry.raw['SeriesId']) == parent.id ||
              text(entry.raw['ParentId']) == parent.id);
    }
    if (parent.type == 'Season') {
      return entry.type == 'Episode' &&
          (text(entry.raw['SeasonId']) == parent.id ||
              text(entry.raw['ParentId']) == parent.id);
    }
    return false;
  }).toList();
  children.sort((a, b) {
    final first = (a.raw['IndexNumber'] as num?)?.toInt() ?? 0;
    final second = (b.raw['IndexNumber'] as num?)?.toInt() ?? 0;
    return first.compareTo(second);
  });
  return children;
}

/// Removes an item and its children (for Series and Season) from a library list.
void removeLibraryItem(List<LoonaItem> library, LoonaItem target) {
  library.removeWhere((entry) {
    if (entry.id == target.id) return true;
    if (target.type == 'Series') {
      return text(entry.raw['SeriesId']) == target.id ||
          text(entry.raw['ParentId']) == target.id;
    }
    if (target.type == 'Season') {
      return text(entry.raw['SeasonId']) == target.id ||
          text(entry.raw['ParentId']) == target.id;
    }
    return false;
  });
}

class RemoteSubtitle {
  final String id, name, provider, language;
  final bool exact, hearingImpaired;
  const RemoteSubtitle(
    this.id,
    this.name,
    this.provider,
    this.language,
    this.exact,
    this.hearingImpaired,
  );
  factory RemoteSubtitle.fromJson(Map<String, dynamic> data) => RemoteSubtitle(
    text(data['Id']),
    text(data['Name']),
    text(data['ProviderName']),
    text(data['Language']),
    data['IsHashMatch'] == true,
    data['IsHearingImpaired'] == true,
  );
}

class EmbyHttpError implements Exception {
  final int status;
  const EmbyHttpError(this.status);
  @override
  String toString() => status == 401
      ? 'La sessione Emby è scaduta. Accedi nuovamente.'
      : 'Emby ha risposto con errore $status.';
}

class ServerAudioTrack {
  final int index;
  final String label, language;
  final bool isDefault;
  const ServerAudioTrack(
    this.index,
    this.label,
    this.isDefault, [
    this.language = '',
  ]);
}

class ServerSubtitleTrack {
  final int index;
  final String label, language;
  final bool isDefault, external;
  const ServerSubtitleTrack({
    required this.index,
    required this.label,
    required this.language,
    required this.isDefault,
    required this.external,
  });
}

class PlaybackPlan {
  final Uri url;
  final String method;
  final String sourceId, sessionId;
  final List<ServerAudioTrack> audioTracks;
  final List<ServerSubtitleTrack> subtitleTracks;
  const PlaybackPlan(
    this.url,
    this.method,
    this.sourceId,
    this.sessionId, [
    this.audioTracks = const [],
    this.subtitleTracks = const [],
  ]);
}

class ItemTracks {
  final List<ServerAudioTrack> audio;
  final List<ServerSubtitleTrack> subtitles;
  final int? defaultAudio;
  const ItemTracks(this.audio, this.subtitles, this.defaultAudio);
}

class EmbyClient {
  final http.Client httpClient;
  EmbyClient({http.Client? client}) : httpClient = client ?? http.Client();
  Uri? base;
  String tvVideoCodecs = 'h264', tvAudioCodecs = 'aac';
  int backdropImageWidth = 1920;
  String token = '', userId = '';
  final String deviceId = 'loona-cross-platform';

  Uri endpoint(String path, [Map<String, String> query = const {}]) {
    final root = base!;
    final prefix = root.path.replaceFirst(RegExp(r'/+$'), '');
    return root.replace(
      path: '$prefix/$path',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  Map<String, String> get headers => {
    'X-Emby-Authorization':
        'Emby Client="Loona", Device="Loona", DeviceId="$deviceId", Version="0.9.6"',
    if (token.isNotEmpty) 'X-Emby-Token': token,
  };

  Future<Map<String, dynamic>> get(
    String path, [
    Map<String, String> query = const {},
  ]) async {
    final response = await httpClient
        .get(endpoint(path, query), headers: headers)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw EmbyHttpError(response.statusCode);
    }
    return object(jsonDecode(response.body));
  }

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, [
    Map<String, String> query = const {},
  ]) async {
    final response = await httpClient
        .post(
          endpoint(path, query),
          headers: {...headers, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 45));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw EmbyHttpError(response.statusCode);
    }
    return response.body.isEmpty ? {} : object(jsonDecode(response.body));
  }

  Future<void> delete(String path) async {
    final response = await httpClient
        .delete(endpoint(path), headers: headers)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw EmbyHttpError(response.statusCode);
    }
  }

  /// Marks an item as watched (POST PlayedItems) or not watched (DELETE).
  Future<void> setWatched(String itemId, bool watched) async {
    if (userId.isEmpty || itemId.isEmpty) return;
    final path = 'Users/$userId/PlayedItems/$itemId';
    if (watched) {
      await post(path, {});
    } else {
      await delete(path);
    }
  }

  /// Deletes an item from the Emby library, including its file on the server.
  Future<void> deleteItem(String itemId) async {
    if (itemId.isEmpty) throw const EmbyHttpError(400);
    await delete('Items/$itemId');
  }

  Future<void> login(String address, String username, String password) async {
    var value = address.trim();
    if (!value.contains('://')) value = 'https://$value';
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.hasQuery ||
        uri.userInfo.isNotEmpty) {
      throw Exception('Inserisci un indirizzo HTTP o HTTPS valido.');
    }
    base = uri;
    token = '';
    userId = '';
    try {
      final result = await post('Users/AuthenticateByName', {
        'Username': username,
        'Pw': password,
      });
      token = text(result['AccessToken']);
      userId = text(object(result['User'])['Id']);
      if (token.isEmpty || userId.isEmpty) {
        throw Exception('Accesso non riuscito.');
      }
    } catch (_) {
      disconnect();
      rethrow;
    }
  }

  Map<String, String>? get session =>
      base == null || token.isEmpty || userId.isEmpty
      ? null
      : {'base': base.toString(), 'token': token, 'userId': userId};

  bool restore(Map<String, dynamic> session) {
    final uri = Uri.tryParse(text(session['base']));
    final savedToken = text(session['token']),
        savedUser = text(session['userId']);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        savedToken.isEmpty ||
        savedUser.isEmpty) {
      return false;
    }
    base = uri;
    token = savedToken;
    userId = savedUser;
    return true;
  }

  void disconnect() {
    base = null;
    token = '';
    userId = '';
  }

  Future<List<LoonaItem>> items() async {
    final result = <LoonaItem>[];
    while (true) {
      final page = await get('Users/$userId/Items', {
        'Recursive': 'true',
        'IncludeItemTypes': 'Movie,Series,Season,Episode',
        'Fields':
            'Overview,ProviderIds,People,Genres,RunTimeTicks,CommunityRating,CriticRating,DateCreated',
        'EnableImages': 'true',
        'EnableImageTypes': 'Primary,Backdrop,Logo',
        'EnableUserData': 'true',
        'SortBy': 'SortName',
        'StartIndex': '${result.length}',
        'Limit': '200',
      });
      final entries = array(page['Items']);
      result.addAll(entries.map((e) => LoonaItem.emby(object(e))));
      if (entries.length < 200 ||
          result.length >= ((page['TotalRecordCount'] as num?) ?? 1 << 30)) {
        break;
      }
    }
    return result;
  }

  Uri? image(LoonaItem item, String kind) {
    if (item.external) {
      final value = switch (kind) {
        'Logo' => item.logo,
        'Backdrop' => item.backdrop,
        _ => item.poster,
      };
      return Uri.tryParse(value)?.hasScheme == true ? Uri.parse(value) : null;
    }
    final id = switch (kind) {
      'Logo' => item.logo,
      'Backdrop' => item.backdrop,
      _ => item.poster,
    };
    if (base == null || id.isEmpty) return null;
    return endpoint(
      'Items/$id/Images/${kind == 'Backdrop' ? 'Backdrop/0' : kind}',
      {'maxWidth': kind == 'Backdrop' ? '$backdropImageWidth' : '700'},
    );
  }

  Future<List<RemoteSubtitle>> searchSubtitles(
    String item,
    String source,
    String language,
  ) async {
    final response = await httpClient
        .get(
          endpoint('Items/$item/RemoteSearch/Subtitles/$language', {
            'MediaSourceId': source,
          }),
          headers: headers,
        )
        .timeout(const Duration(seconds: 45));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw EmbyHttpError(response.statusCode);
    }
    return array(jsonDecode(response.body))
        .map((e) => RemoteSubtitle.fromJson(object(e)))
        .where((e) => e.id.isNotEmpty)
        .toList();
  }

  Future<Map<int, String>> subtitleIndexes(String item, String source) async {
    final info = await post(
      'Items/$item/PlaybackInfo',
      {'UserId': userId, 'IsPlayback': false},
      {'UserId': userId},
    );
    final media = array(
      info['MediaSources'],
    ).map(object).where((m) => text(m['Id']) == source).firstOrNull;
    final streams = array(media?['MediaStreams']).map(object);
    return {
      for (final stream in streams)
        if (stream['Type'] == 'Subtitle' &&
            stream['IsExternal'] == true &&
            stream['IsTextSubtitleStream'] != false &&
            stream['Index'] is num)
          (stream['Index'] as num).toInt(): text(
            stream['Language'],
          ).toLowerCase(),
    };
  }

  Future<Uri> downloadSubtitle(
    String item,
    String source,
    RemoteSubtitle subtitle,
  ) async {
    Map<int, String> before = {};
    try {
      before = await subtitleIndexes(item, source);
    } catch (_) {}
    final root = endpoint('Items/$item/RemoteSearch/Subtitles');
    final url = root.replace(pathSegments: [...root.pathSegments, subtitle.id]);
    final response = await httpClient
        .post(url, headers: headers)
        .timeout(const Duration(seconds: 60));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw EmbyHttpError(response.statusCode);
    }
    for (int attempt = 0; attempt < 4; attempt++) {
      Map<int, String> indexes = {};
      try {
        indexes = await subtitleIndexes(item, source);
      } catch (_) {}
      final language = subtitle.language.toLowerCase();
      final fresh = indexes.keys.where((i) => !before.containsKey(i)).toList();
      final index =
          fresh
              .where((i) => language.isEmpty || indexes[i] == language)
              .firstOrNull ??
          fresh.firstOrNull ??
          (attempt == 3 && language.isNotEmpty
              ? indexes.keys.where((i) => indexes[i] == language).firstOrNull
              : null);
      if (index != null) {
        return endpoint('Videos/$item/$source/Subtitles/$index/Stream.vtt', {
          'api_key': token,
        });
      }
      if (attempt < 3) await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw Exception(
      'Sottotitolo scaricato su Emby ma non ancora disponibile. Riprova.',
    );
  }

  Future<List<MediaChapter>> chapters(LoonaItem item) async {
    if (item.external || item.id.isEmpty) return const [];
    final result = await get('Users/$userId/Items/${item.id}', {
      'Fields': 'Chapters',
    });
    return parseChapters(
      result['Chapters'],
      duration: Duration(seconds: item.duration.round()),
    );
  }

  /// Downloads a text subtitle as WebVTT, used for the resume context.
  /// WebVTT address of an Emby subtitle track. The URL carries the token, so
  /// the player can load it as an external subtitle without extra headers.
  Uri subtitleVttUri(String item, String source, int index) => endpoint(
    'Videos/$item/$source/Subtitles/$index/Stream.vtt',
    {'api_key': token},
  );

  Future<List<SubtitleCue>> subtitleVtt(
    String item,
    String source,
    int index,
  ) async {
    final response = await httpClient
        .get(subtitleVttUri(item, source, index), headers: headers)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return const [];
    }
    return parseSubtitleCues(decodeSubtitleBytes(response.bodyBytes));
  }

  Future<Uri?> seriesTheme(String id) async {
    final result = await get('Items/$id/ThemeSongs', {
      'UserId': userId,
      'Limit': '1',
    });
    final songs = array(result['Items']);
    if (songs.isEmpty) return null;
    final song = text(object(songs.first)['Id']);
    if (song.isEmpty) return null;
    return endpoint('Audio/$song/stream', {
      'Static': 'true',
      'MediaSourceId': 'mediasource_$song',
      'api_key': token,
    });
  }

  Future<PlaybackPlan> playback(
    LoonaItem item, {
    bool transcode = false,
    bool television = false,
    bool cast = false,
    int? audioIndex,
    int? subtitleIndex,
    String? sourceId,
    int? maxStreamingBitrate,
    int? maxWidth,
    int? maxHeight,
  }) async {
    // Let the server preserve the original streams whenever the player can decode them.
    final defaultBitrate = transcode
        ? (television ? 40000000 : 80000000)
        : (television ? 20000000 : 1000000000);
    final bitrate = maxStreamingBitrate ?? defaultBitrate;
    final profile = {
      'Name': 'Loona',
      'MaxStreamingBitrate': bitrate,
      'MaxStaticBitrate': bitrate,
      'DirectPlayProfiles': [
        {
          'Type': 'Video',
          'Container': 'mp4,m4v,mov,mkv,webm,ts,m2ts,avi',
          'VideoCodec': television
              ? tvVideoCodecs
              : 'h264,hevc,av1,vp9,vp8,mpeg2video,mpeg4',
          'AudioCodec': television
              ? tvAudioCodecs
              : 'aac,ac3,eac3,dts,flac,alac,mp3,opus,truehd,pcm_s16le',
        },
      ],
      'TranscodingProfiles': [
        {
          'Type': 'Video',
          'Container': 'ts',
          'Protocol': 'hls',
          'Context': 'Streaming',
          'VideoCodec': 'h264',
          'AudioCodec': cast
              ? 'aac'
              : television
              ? tvAudioCodecs
                    .split(',')
                    .where((c) => ['eac3', 'ac3', 'aac'].contains(c))
                    .join(',')
              : 'eac3,ac3,aac',
          'MaxAudioChannels': cast ? '2' : '8',
          if (maxWidth != null) 'MaxWidth': maxWidth,
          if (maxHeight != null) 'MaxHeight': maxHeight,
        },
      ],
      'SubtitleProfiles': [
        {'Format': 'vtt', 'Method': 'External'},
        {'Format': 'webvtt', 'Method': 'External'},
        {'Format': 'srt', 'Method': 'External'},
        {'Format': 'subrip', 'Method': 'External'},
        {'Format': 'ass', 'Method': 'External'},
        {'Format': 'ssa', 'Method': 'External'},
        {'Format': 'ttml', 'Method': 'External'},
        {'Format': 'smi', 'Method': 'External'},
        {'Format': 'mov_text', 'Method': 'External'},
      ],
    };
    // -1 means "subtitles off": it must not force a stream selection.
    final hasSubtitleSelection = subtitleIndex != null && subtitleIndex != -1;
    final selecting = audioIndex != null || hasSubtitleSelection;
    final response = await post(
      'Items/${item.id}/PlaybackInfo',
      {
        'UserId': userId,
        if (sourceId != null) 'MediaSourceId': sourceId,
        if (audioIndex != null) 'AudioStreamIndex': audioIndex,
        if (hasSubtitleSelection) 'SubtitleStreamIndex': subtitleIndex,
        'IsPlayback': true,
        'EnableDirectPlay': !transcode && !selecting,
        'EnableDirectStream': !transcode && !selecting,
        'EnableTranscoding': true,
        'MaxStreamingBitrate': bitrate,
        'DeviceProfile': profile,
      },
      {'UserId': userId},
    );
    final sources = array(response['MediaSources']).map(object).toList();
    bool withinBitrate(Map<String, dynamic> source) =>
        ((source['Bitrate'] as num?)?.toInt() ?? 0) <= bitrate;
    int rank(Map<String, dynamic> source) {
      if (withinBitrate(source) && source['SupportsDirectPlay'] == true) {
        return 3;
      }
      if (withinBitrate(source) && source['SupportsDirectStream'] == true) {
        return 2;
      }
      if (text(source['TranscodingUrl']).isNotEmpty) return 1;
      return 0;
    }

    sources.sort((a, b) {
      final order = rank(b).compareTo(rank(a));
      return order != 0
          ? order
          : ((b['Bitrate'] as num?) ?? 0).compareTo(
              (a['Bitrate'] as num?) ?? 0,
            );
    });
    if (sources.isEmpty) {
      throw Exception('Nessuna sorgente di riproduzione disponibile.');
    }
    final source = sourceId == null
        ? sources.first
        : sources.firstWhere(
            (s) => text(s['Id']) == sourceId,
            orElse: () => throw Exception('Sorgente non disponibile.'),
          );
    final id = text(source['Id']);
    final session = text(response['PlaySessionId']);
    Uri url;
    String method;
    if (selecting) {
      final provided = text(source['TranscodingUrl']).isNotEmpty
          ? text(source['TranscodingUrl'])
          : text(source['DirectStreamUrl']);
      if (provided.isEmpty) throw Exception('Traccia audio non disponibile.');
      url = base!.resolve(provided);
      if (url.scheme != base!.scheme ||
          url.host != base!.host ||
          url.port != base!.port) {
        throw Exception('Indirizzo dello stream non valido.');
      }
      final query = Map<String, String>.from(url.queryParameters)
        ..removeWhere(
          (key, _) =>
              key.toLowerCase() == 'audiostreamindex' ||
              key.toLowerCase() == 'subtitlestreamindex' ||
              key.toLowerCase() == 'static',
        );
      if (audioIndex != null) query['AudioStreamIndex'] = '$audioIndex';
      if (hasSubtitleSelection) {
        query['SubtitleStreamIndex'] = '$subtitleIndex';
      }
      url = url.replace(queryParameters: query);
      method = text(source['TranscodingUrl']).isNotEmpty
          ? 'Transcode'
          : 'DirectStream';
    } else if (!transcode &&
        withinBitrate(source) &&
        source['SupportsDirectPlay'] == true) {
      url = endpoint('Videos/${item.id}/stream', {
        'Static': 'true',
        'MediaSourceId': id,
        if (session.isNotEmpty) 'PlaySessionId': session,
      });
      method = 'DirectPlay';
    } else {
      final direct =
          !transcode &&
              withinBitrate(source) &&
              source['SupportsDirectStream'] == true
          ? text(source['DirectStreamUrl'])
          : '';
      final provided = direct.isNotEmpty
          ? direct
          : text(source['TranscodingUrl']);
      if (provided.isEmpty) {
        throw Exception('Emby non ha fornito uno stream compatibile.');
      }
      url = base!.resolve(provided);
      if (url.scheme != base!.scheme ||
          url.host != base!.host ||
          url.port != base!.port) {
        throw Exception('Indirizzo dello stream non valido.');
      }
      method = direct.isNotEmpty ? 'DirectStream' : 'Transcode';
    }
    return PlaybackPlan(
      url.replace(queryParameters: {...url.queryParameters, 'api_key': token}),
      method,
      id,
      session,
      [
        for (final raw in array(source['MediaStreams']))
          if (object(raw)['Type'] == 'Audio' && object(raw)['Index'] is int)
            ServerAudioTrack(
              object(raw)['Index'] as int,
              [
                text(object(raw)['DisplayTitle']),
                text(object(raw)['Language']),
                text(object(raw)['Codec']),
              ].where((s) => s.isNotEmpty).join(' · '),
              object(raw)['IsDefault'] == true,
              text(object(raw)['Language']).toLowerCase(),
            ),
      ],
      [
        for (final raw in array(source['MediaStreams']))
          if (object(raw)['Type'] == 'Subtitle' && object(raw)['Index'] is int)
            ServerSubtitleTrack(
              index: object(raw)['Index'] as int,
              label: [
                text(object(raw)['DisplayTitle']),
                text(object(raw)['Language']),
                text(object(raw)['Codec']).toUpperCase(),
              ].where((value) => value.isNotEmpty).join(' · '),
              language: text(object(raw)['Language']).toLowerCase(),
              isDefault: object(raw)['IsDefault'] == true,
              external: object(raw)['IsExternal'] == true,
            ),
      ],
    );
  }

  // Read audio and subtitle tracks before playback, without opening a session.
  Future<ItemTracks> trackOptions(LoonaItem item) async {
    final response = await post(
      'Items/${item.id}/PlaybackInfo',
      {'UserId': userId, 'IsPlayback': false},
      {'UserId': userId},
    );
    final sources = array(response['MediaSources']).map(object).toList();
    final source =
        sources.where((s) => s['SupportsDirectPlay'] == true).firstOrNull ??
        sources.where((s) => s['SupportsDirectStream'] == true).firstOrNull ??
        sources.firstOrNull;
    final streams = array(source?['MediaStreams']).map(object);
    final audio = [
      for (final raw in streams)
        if (raw['Type'] == 'Audio' && raw['Index'] is num)
          ServerAudioTrack(
            (raw['Index'] as num).toInt(),
            [
              text(raw['DisplayTitle']),
              text(raw['Language']),
              text(raw['Codec']),
            ].where((s) => s.isNotEmpty).join(' · '),
            raw['IsDefault'] == true,
            text(raw['Language']).toLowerCase(),
          ),
    ];
    final subtitles = [
      for (final raw in streams)
        if (raw['Type'] == 'Subtitle' && raw['Index'] is num)
          ServerSubtitleTrack(
            index: (raw['Index'] as num).toInt(),
            label: [
              text(raw['DisplayTitle']),
              text(raw['Language']),
              text(raw['Codec']).toUpperCase(),
            ].where((value) => value.isNotEmpty).join(' · '),
            language: text(raw['Language']).toLowerCase(),
            isDefault: raw['IsDefault'] == true,
            external: raw['IsExternal'] == true,
          ),
    ];
    return ItemTracks(
      audio,
      subtitles,
      audio.where((t) => t.isDefault).firstOrNull?.index ??
          audio.firstOrNull?.index,
    );
  }
}

class RadarrRootFolder {
  final String path;
  const RadarrRootFolder(this.path);
  factory RadarrRootFolder.fromJson(Map<String, dynamic> json) =>
      RadarrRootFolder(text(json['path']));
}

class RadarrQualityProfile {
  final int id;
  final String name;
  const RadarrQualityProfile(this.id, this.name);
  factory RadarrQualityProfile.fromJson(Map<String, dynamic> json) =>
      RadarrQualityProfile((json['id'] as num).toInt(), text(json['name']));
}

class RadarrOptions {
  final List<RadarrRootFolder> folders;
  final List<RadarrQualityProfile> profiles;
  const RadarrOptions(this.folders, this.profiles);
}

class RadarrClient {
  final http.Client client;
  Uri? base;
  String apiKey;
  RadarrClient({http.Client? client, this.apiKey = ''})
    : client = client ?? http.Client();

  void configure(String address, String key) {
    final value = address.trim();
    final normalized = value.contains('://') ? value : 'https://$value';
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.hasQuery ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Indirizzo Radarr non valido.');
    }
    base = uri;
    apiKey = key.trim();
  }

  Uri endpoint(String path, [Map<String, String> query = const {}]) {
    final root = base!;
    final prefix = root.path.replaceFirst(RegExp(r'/+$'), '');
    final apiRoot = prefix.toLowerCase().endsWith('/api/v3')
        ? prefix
        : '$prefix/api/v3';
    return root.replace(
      path: '$apiRoot/$path',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  Map<String, String> get headers => {'X-Api-Key': apiKey};

  Future<http.Response> _request(
    String path, {
    String method = 'GET',
    Map<String, String> query = const {},
    Map<String, dynamic>? body,
  }) async {
    final uri = endpoint(path, query);
    final response = switch (method) {
      'POST' =>
        await client
            .post(
              uri,
              headers: {...headers, 'Content-Type': 'application/json'},
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 30)),
      _ =>
        await client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 30)),
    };
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw Exception('Radarr non ha accettato la chiave API.');
      }
      throw Exception('Radarr ha risposto con errore ${response.statusCode}.');
    }
    return response;
  }

  Future<RadarrOptions> testConnection() async {
    final results = await Future.wait([
      _request('rootfolder'),
      _request('qualityprofile'),
    ]);
    final folders = array(jsonDecode(results[0].body))
        .map((value) => RadarrRootFolder.fromJson(object(value)))
        .where((folder) => folder.path.isNotEmpty)
        .toList();
    final profiles = array(
      jsonDecode(results[1].body),
    ).map((value) => RadarrQualityProfile.fromJson(object(value))).toList();
    return RadarrOptions(folders, profiles);
  }

  Future<bool> addMovie({
    required String imdbId,
    required String title,
    required int year,
    required String rootFolder,
    required int qualityProfileId,
  }) async {
    if (rootFolder.isEmpty || qualityProfileId <= 0) {
      throw Exception(
        'Seleziona cartella e profilo qualità nelle impostazioni.',
      );
    }
    if (!RegExp(r'^tt[0-9]+$').hasMatch(imdbId)) {
      throw Exception('Radarr richiede un identificatore IMDb valido.');
    }
    final lookup = await _request(
      'movie/lookup',
      query: {'term': 'imdb:$imdbId'},
    );
    final candidates = array(jsonDecode(lookup.body)).map(object);
    final match = candidates.where((candidate) {
      if (text(candidate['imdbId']) == imdbId) return true;
      final sameTitle =
          text(candidate['title']).toLowerCase() == title.toLowerCase();
      return sameTitle &&
          (year == 0 || (candidate['year'] as num?)?.toInt() == year);
    }).firstOrNull;
    if (match == null || match['tmdbId'] is! num) {
      throw Exception(
        'Radarr non ha trovato una corrispondenza certa per questo film.',
      );
    }
    final tmdbId = (match['tmdbId'] as num).toInt();
    final existing = await _request('movie', query: {'tmdbId': '$tmdbId'});
    if (array(jsonDecode(existing.body)).isNotEmpty) return false;
    await _request(
      'movie',
      method: 'POST',
      body: {
        ...match,
        'rootFolderPath': rootFolder,
        'qualityProfileId': qualityProfileId,
        'monitored': true,
        'addOptions': {'searchForMovie': true},
      },
    );
    return true;
  }

  void close() => client.close();
}

class SonarrClient {
  final http.Client client;
  Uri? base;
  String apiKey;
  SonarrClient({http.Client? client, this.apiKey = ''})
    : client = client ?? http.Client();

  void configure(String address, String key) {
    final value = address.trim();
    final normalized = value.contains('://') ? value : 'https://$value';
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.hasQuery ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Indirizzo Sonarr non valido.');
    }
    base = uri;
    apiKey = key.trim();
  }

  Uri endpoint(String path, [Map<String, String> query = const {}]) {
    final root = base!;
    final prefix = root.path.replaceFirst(RegExp(r'/+$'), '');
    final apiRoot = prefix.toLowerCase().endsWith('/api/v3')
        ? prefix
        : '$prefix/api/v3';
    return root.replace(
      path: '$apiRoot/$path',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  Map<String, String> get headers => {'X-Api-Key': apiKey};

  Future<http.Response> _request(
    String path, {
    String method = 'GET',
    Map<String, String> query = const {},
    Map<String, dynamic>? body,
  }) async {
    final uri = endpoint(path, query);
    final response = switch (method) {
      'POST' =>
        await client
            .post(
              uri,
              headers: {...headers, 'Content-Type': 'application/json'},
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 30)),
      _ =>
        await client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 30)),
    };
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw Exception('Sonarr non ha accettato la chiave API.');
      }
      throw Exception('Sonarr ha risposto con errore ${response.statusCode}.');
    }
    return response;
  }

  Future<RadarrOptions> testConnection() async {
    final results = await Future.wait([
      _request('rootfolder'),
      _request('qualityprofile'),
    ]);
    final folders = array(jsonDecode(results[0].body))
        .map((value) => RadarrRootFolder.fromJson(object(value)))
        .where((folder) => folder.path.isNotEmpty)
        .toList();
    final profiles = array(
      jsonDecode(results[1].body),
    ).map((value) => RadarrQualityProfile.fromJson(object(value))).toList();
    return RadarrOptions(folders, profiles);
  }

  Future<bool> addSeries({
    required String imdbId,
    required String title,
    required int year,
    required String rootFolder,
    required int qualityProfileId,
  }) async {
    if (rootFolder.isEmpty || qualityProfileId <= 0) {
      throw Exception(
        'Seleziona cartella e profilo qualità nelle impostazioni.',
      );
    }
    if (!RegExp(r'^tt[0-9]+$').hasMatch(imdbId)) {
      throw Exception('Sonarr richiede un identificatore IMDb valido.');
    }
    final lookup = await _request(
      'series/lookup',
      query: {'term': 'imdb:$imdbId'},
    );
    final candidates = array(jsonDecode(lookup.body)).map(object);
    final match = candidates.where((candidate) {
      if (text(candidate['imdbId']) == imdbId) return true;
      final sameTitle =
          text(candidate['title']).toLowerCase() == title.toLowerCase();
      return sameTitle &&
          (year == 0 || (candidate['year'] as num?)?.toInt() == year);
    }).firstOrNull;
    if (match == null || (match['tvdbId'] as num?) == null) {
      throw Exception(
        'Sonarr non ha trovato una corrispondenza certa per questa serie.',
      );
    }
    final tvdbId = (match['tvdbId'] as num).toInt();
    final existing = await _request('series', query: {'tvdbId': '$tvdbId'});
    if (array(jsonDecode(existing.body)).isNotEmpty) return false;
    await _request(
      'series',
      method: 'POST',
      body: {
        ...match,
        'rootFolderPath': rootFolder,
        'qualityProfileId': qualityProfileId,
        'monitored': true,
        'seasonFolder': true,
        'addOptions': {'searchForMissingEpisodes': true},
      },
    );
    return true;
  }

  void close() => client.close();
}

class CinemaCatalog {
  final http.Client client;
  CinemaCatalog(this.client);
  Future<Map<String, dynamic>> fetch(String path) async {
    final r = await client
        .get(Uri.parse('https://v3-cinemeta.strem.io/$path'))
        .timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) {
      throw Exception('Catalogo esterno non disponibile.');
    }
    return object(jsonDecode(r.body));
  }

  Future<LoonaItem> title(String id, String type) async {
    final data = await fetch(
      'meta/${type == 'Series' ? 'series' : 'movie'}/$id.json',
    );
    return LoonaItem.cinema(object(data['meta']));
  }

  Future<List<LoonaItem>> similar(LoonaItem item) async {
    if (item.genres.isEmpty) return [];
    final catalog = item.type == 'Series' ? 'series' : 'movie';
    final data = await fetch(
      'catalog/$catalog/top/genre=${Uri.encodeComponent(item.genres.first)}.json',
    );
    return array(data['metas'])
        .map((m) => LoonaItem.cinema(object(m)))
        .where((m) => m.id != item.imdb)
        .take(24)
        .toList();
  }
}

Uri? catalogArtwork(String imdb, String kind) {
  if (!RegExp(r'^tt[0-9]+$').hasMatch(imdb)) return null;
  return Uri.https('images.metahub.space', '/$kind/medium/$imdb/img');
}

extension CinemaPeople on CinemaCatalog {
  Future<List<LoonaItem>> directed(List<String> names, String excluding) async {
    final found = <String, LoonaItem>{};
    for (final name in names) {
      final page = await fetch(
        'catalog/movie/top/search=${Uri.encodeComponent(name)}.json',
      );
      final candidates = array(
        page['metas'],
      ).take(20).map((e) => LoonaItem.cinema(object(e))).toList();
      for (var start = 0; start < candidates.length; start += 4) {
        final full = await Future.wait(
          candidates.skip(start).take(4).map((item) async {
            try {
              return await title(item.id, item.type);
            } catch (_) {
              return null;
            }
          }),
        );
        for (final item in full.whereType<LoonaItem>()) {
          if (item.id != excluding &&
              item.directors.any(
                (n) => n.toLowerCase() == name.toLowerCase(),
              )) {
            found[item.id] = item;
          }
        }
      }
    }
    return found.values.toList();
  }

  Future<List<LoonaItem>> personWorks(String name) async {
    final results = <LoonaItem>[];
    for (final kind in ['movie', 'series']) {
      final page = await fetch(
        'catalog/$kind/top/search=${Uri.encodeComponent(name)}.json',
      );
      final candidates = array(
        page['metas'],
      ).take(20).map((e) => LoonaItem.cinema(object(e))).toList();
      for (var start = 0; start < candidates.length; start += 4) {
        final batch = candidates.skip(start).take(4);
        final full = await Future.wait(
          batch.map((item) async {
            try {
              return await title(item.id, item.type);
            } catch (_) {
              return null;
            }
          }),
        );
        for (final item in full.whereType<LoonaItem>()) {
          if ([
            ...item.cast,
            ...item.directors,
          ].any((n) => n.toLowerCase() == name.toLowerCase())) {
            results.add(item);
          }
        }
      }
    }
    return results;
  }
}
