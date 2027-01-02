import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:loona/catalog.dart';

void main() {
  test('Emby artwork and resume metadata are retained', () {
    final item = LoonaItem.emby({
      'Id': '1',
      'Name': 'Film',
      'Type': 'Movie',
      'RunTimeTicks': 9000000000,
      'CommunityRating': 8.2,
      'CriticRating': 7.4,
      'DateCreated': '2026-12-01T10:00:00Z',
      'ImageTags': {'Primary': 'p', 'Logo': 'l'},
      'BackdropImageTags': ['b'],
      'UserData': {'PlaybackPositionTicks': 20000000, 'LastPlayedDate': '2026-12-20T12:00:00Z'},
      'ProviderIds': {'Imdb': 'tt123'},
      'People': [
        {'Name': 'Director', 'Type': 'Director'},
      ],
    });
    expect(item.logo, '1');
    expect(item.backdrop, '1');
    expect(item.resume, 2);
    expect(item.duration, 900);
    expect(item.communityRating, 8.2);
    expect(item.criticRating, 7.4);
    expect(item.dateCreated?.toUtc(), DateTime.utc(2026, 12, 1, 10));
    expect(item.lastPlayed?.toUtc(), DateTime.utc(2026, 12, 20, 12));
    expect(item.raw['UserData']['LastPlayedDate'], '2026-12-20T12:00:00Z');
    expect(item.directors, ['Director']);
  });
  test('Trailer metadata accepts direct URLs and YouTube ids', () {
    expect(
      trailerUrl({
        'trailerStreams': [
          {'ytId': 'abc123'},
        ],
      }),
      'https://www.youtube.com/watch?v=abc123',
    );
    expect(
      trailerUrl({
        'trailers': [
          {'url': 'https://trailers.example/video.mp4'},
        ],
      }),
      'https://trailers.example/video.mp4',
    );
    expect(trailerUrl({'trailers': ['javascript:alert(1)']}), isEmpty);
    expect(
      trailerUrl({
        'trailers': [
          {'source': '5PSNL1qE6VY', 'type': 'Trailer'},
        ],
      }),
      'https://www.youtube.com/watch?v=5PSNL1qE6VY',
    );
  });
  test('Episode artwork falls back to the parent thumbnail', () {
    final episode = LoonaItem.emby({
      'Id': 'episode',
      'Name': 'Pilot',
      'Type': 'Episode',
      'ParentThumbItemId': 'series-thumb',
      'ParentBackdropItemId': 'series-backdrop',
      'BackdropImageTags': [],
    });
    expect(episode.poster, 'series-thumb');
    expect(episode.backdrop, 'series-backdrop');
  });
  test('Series and season children follow Emby parent ids in order', () {
    final series = LoonaItem(id: 'series', title: 'Serie', type: 'Series');
    final season = LoonaItem(id: 'season', title: 'Stagione', type: 'Season');
    final firstSeason = LoonaItem.emby({
      'Id': 'season',
      'Name': 'Stagione 1',
      'Type': 'Season',
      'SeriesId': 'series',
      'IndexNumber': 1,
    });
    final episodeTwo = LoonaItem.emby({
      'Id': 'episode-2',
      'Name': 'Episodio 2',
      'Type': 'Episode',
      'SeasonId': 'season',
      'ParentId': 'season',
      'IndexNumber': 2,
    });
    final episodeOne = LoonaItem.emby({
      'Id': 'episode-1',
      'Name': 'Episodio 1',
      'Type': 'Episode',
      'ParentId': 'season',
      'IndexNumber': 1,
    });
    expect(childrenOf(series, [episodeOne, firstSeason, episodeTwo]).single.id, 'season');
    expect(childrenOf(season, [episodeTwo, episodeOne]).map((item) => item.id), [
      'episode-1',
      'episode-2',
    ]);
  });
  test('Deleting an item removes it and its children from the library', () {
    final movie = LoonaItem.emby({'Id': 'movie', 'Name': 'Film', 'Type': 'Movie'});
    final series = LoonaItem.emby({
      'Id': 'series',
      'Name': 'Serie',
      'Type': 'Series',
    });
    final season = LoonaItem.emby({
      'Id': 'season',
      'Name': 'Stagione',
      'Type': 'Season',
      'SeriesId': 'series',
    });
    final episode = LoonaItem.emby({
      'Id': 'episode',
      'Name': 'Episodio',
      'Type': 'Episode',
      'SeriesId': 'series',
      'SeasonId': 'season',
    });
    final library = [movie, series, season, episode];
    removeLibraryItem(library, movie);
    expect(library.map((item) => item.id), ['series', 'season', 'episode']);
    removeLibraryItem(library, series);
    expect(library, isEmpty);
  });
  test('Delete item calls the Emby Items endpoint', () async {
    final client = EmbyClient(
      client: MockClient((request) async {
        expect(request.method, 'DELETE');
        expect(request.url.path, '/emby/Items/movie');
        expect(request.headers['X-Emby-Token'], 'test');
        return http.Response('', 204);
      }),
    );
    client.base = Uri.parse('https://example.test/emby');
    client.token = 'test';
    client.userId = 'user';
    await client.deleteItem('movie');
    client.httpClient.close();
  });
  test('Restores a saved session without a password', () {
    final client = EmbyClient();
    expect(
      client.restore({
        'base': 'https://example.test/emby',
        'token': 'test',
        'userId': 'user',
      }),
      isTrue,
    );
    expect(client.session?['userId'], 'user');
    expect(
      client.restore({
        'base': 'file:///tmp/server',
        'token': 'test',
        'userId': 'user',
      }),
      isFalse,
    );
    client.disconnect();
    expect(client.session, isNull);
    client.httpClient.close();
  });
  test(
    'Searches subtitles for the current media source and language',
    () async {
      final client = EmbyClient(
        client: MockClient((request) async {
          expect(request.url.path, '/Items/movie/RemoteSearch/Subtitles/ita');
          expect(request.url.queryParameters['MediaSourceId'], 'source');
          return http.Response(
            jsonEncode([
              {'Id': 'sub', 'Name': 'Italiano', 'IsHashMatch': true},
            ]),
            200,
          );
        }),
      );
      client.base = Uri.parse('https://example.test');
      final results = await client.searchSubtitles('movie', 'source', 'ita');
      expect(results.single.id, 'sub');
      expect(results.single.exact, isTrue);
      client.httpClient.close();
    },
  );
  test('Finds the series theme supplied by Emby', () async {
    final client = EmbyClient(
      client: MockClient((request) async {
        expect(request.url.path, '/Items/series/ThemeSongs');
        return http.Response(
          jsonEncode({
            'Items': [
              {'Id': 'theme'},
            ],
          }),
          200,
        );
      }),
    );
    client.base = Uri.parse('https://example.test');
    final theme = await client.seriesTheme('series');
    expect(theme?.path, '/Audio/theme/stream');
    expect(theme?.queryParameters['MediaSourceId'], 'mediasource_theme');
    client.httpClient.close();
  });
  test('TV playback sends the device codec profile', () async {
    final client = EmbyClient(
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map;
        final profile = body['DeviceProfile'] as Map;
        final direct = (profile['DirectPlayProfiles'] as List).first as Map;
        expect(direct['VideoCodec'], 'h264,hevc');
        expect(direct['AudioCodec'], 'aac,ac3');
        expect(profile['MaxStreamingBitrate'], 20000000);
        final subtitles = profile['SubtitleProfiles'] as List;
        expect(subtitles.map((entry) => (entry as Map)['Format']), contains('ass'));
        return http.Response(
          jsonEncode({
            'MediaSources': [
              {'Id': 'original', 'SupportsDirectPlay': true},
            ],
          }),
          200,
        );
      }),
    );
    client.base = Uri.parse('https://example.test');
    client.tvVideoCodecs = 'h264,hevc';
    client.tvAudioCodecs = 'aac,ac3';
    await client.playback(
      LoonaItem(id: '1', title: 'Film', type: 'Movie'),
      television: true,
    );
  });
  test('Radarr lookup adds a movie with selected options', () async {
    final client = RadarrClient(
      apiKey: 'secret',
      client: MockClient((request) async {
        expect(request.headers['X-Api-Key'], 'secret');
        if (request.url.path == '/api/v3/movie/lookup') {
          expect(request.url.queryParameters['term'], 'imdb:tt1234567');
          return http.Response(
            jsonEncode([
              {'tmdbId': 42, 'imdbId': 'tt1234567', 'title': 'Film', 'year': 2024},
            ]),
            200,
          );
        }
        if (request.url.path == '/api/v3/movie' && request.method == 'GET') {
          return http.Response('[]', 200);
        }
        if (request.url.path == '/api/v3/movie' && request.method == 'POST') {
          final body = jsonDecode(request.body) as Map;
          expect(body['rootFolderPath'], '/movies');
          expect(body['qualityProfileId'], 3);
          expect((body['addOptions'] as Map)['searchForMovie'], true);
          return http.Response('{"id":1}', 200);
        }
        return http.Response('Unexpected request', 500);
      }),
    );
    client.configure('https://radarr.example', 'secret');
    expect(
      await client.addMovie(
        imdbId: 'tt1234567',
        title: 'Film',
        year: 2024,
        rootFolder: '/movies',
        qualityProfileId: 3,
      ),
      isTrue,
    );
    client.close();
  });
  test('Radarr does not POST an existing movie', () async {
    final client = RadarrClient(
      client: MockClient((request) async {
        if (request.url.path == '/api/v3/movie/lookup') {
          return http.Response(
            '[{"tmdbId":42,"imdbId":"tt1234567","title":"Film","year":2024}]',
            200,
          );
        }
        if (request.url.path == '/api/v3/movie') {
          return http.Response('[{"id":9,"tmdbId":42}]', 200);
        }
        fail('Existing movies must not be posted.');
      }),
    );
    client.configure('https://radarr.example', 'secret');
    expect(
      await client.addMovie(
        imdbId: 'tt1234567',
        title: 'Film',
        year: 2024,
        rootFolder: '/movies',
        qualityProfileId: 3,
      ),
      isFalse,
    );
    client.close();
  });
  test('Sonarr lookup adds a series and searches missing episodes', () async {
    final client = SonarrClient(
      apiKey: 'secret',
      client: MockClient((request) async {
        expect(request.headers['X-Api-Key'], 'secret');
        if (request.url.path == '/api/v3/series/lookup') {
          expect(request.url.queryParameters['term'], 'imdb:tt7654321');
          return http.Response(
            '[{"tvdbId":765,"imdbId":"tt7654321","title":"Serie","year":2024}]',
            200,
          );
        }
        if (request.url.path == '/api/v3/series' && request.method == 'GET') {
          expect(request.url.queryParameters['tvdbId'], '765');
          return http.Response('[]', 200);
        }
        if (request.url.path == '/api/v3/series' && request.method == 'POST') {
          final body = jsonDecode(request.body) as Map;
          expect(body['rootFolderPath'], '/tv');
          expect(body['qualityProfileId'], 2);
          expect(body['seasonFolder'], true);
          expect((body['addOptions'] as Map)['searchForMissingEpisodes'], true);
          return http.Response('{"id":1}', 200);
        }
        return http.Response('Unexpected request', 500);
      }),
    );
    client.configure('https://sonarr.example', 'secret');
    expect(
      await client.addSeries(
        imdbId: 'tt7654321',
        title: 'Serie',
        year: 2024,
        rootFolder: '/tv',
        qualityProfileId: 2,
      ),
      isTrue,
    );
    client.close();
  });
  test('Sonarr does not POST an existing series', () async {
    final client = SonarrClient(
      client: MockClient((request) async {
        if (request.url.path == '/api/v3/series/lookup') {
          return http.Response(
            '[{"tvdbId":765,"imdbId":"tt7654321","title":"Serie","year":2024}]',
            200,
          );
        }
        if (request.url.path == '/api/v3/series') {
          return http.Response('[{"id":9,"tvdbId":765}]', 200);
        }
        fail('Existing series must not be posted.');
      }),
    );
    client.configure('https://sonarr.example', 'secret');
    expect(
      await client.addSeries(
        imdbId: 'tt7654321',
        title: 'Serie',
        year: 2024,
        rootFolder: '/tv',
        qualityProfileId: 2,
      ),
      isFalse,
    );
    client.close();
  });
  test('Similar series use the series catalog endpoint', () async {
    final client = CinemaCatalog(
      MockClient((request) async {
        expect(request.url.path, '/catalog/series/top/genre=Drama.json');
        return http.Response(
          jsonEncode({
            'metas': [
              {'id': 'tt7654322', 'name': 'Altra serie', 'type': 'series'},
            ],
          }),
          200,
        );
      }),
    );
    final suggestions = await client.similar(
      LoonaItem(
        id: 'tt7654321',
        title: 'Serie',
        type: 'Series',
        external: true,
        genres: ['Drama'],
      ),
    );
    expect(suggestions.single.title, 'Altra serie');
    client.client.close();
  });
  test(
    'Playback chooses original source before higher bitrate conversion',
    () async {
      final client = EmbyClient(
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map;
          expect(body['EnableDirectPlay'], true);
          return http.Response(
            jsonEncode({
              'MediaSources': [
                {
                  'Id': 'converted',
                  'SupportsDirectPlay': false,
                  'Bitrate': 90000000,
                },
                {
                  'Id': 'original',
                  'SupportsDirectPlay': true,
                  'Bitrate': 40000000,
                },
              ],
            }),
            200,
          );
        }),
      );
      client.base = Uri.parse('https://example.test/emby');
      client.token = 'test';
      client.userId = 'user';
      final plan = await client.playback(
        LoonaItem(id: '1', title: 'Film', type: 'Movie'),
      );
      expect(plan.method, 'DirectPlay');
      expect(plan.url.queryParameters['MediaSourceId'], 'original');
    },
  );
  test(
    'Audio selection keeps the source and overrides the server stream index',
    () async {
      final client = EmbyClient(
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map;
          expect(body['MediaSourceId'], 'original');
          expect(body['AudioStreamIndex'], 3);
          expect(body['EnableDirectPlay'], false);
          expect(body['EnableDirectStream'], false);
          return http.Response(
            jsonEncode({
              'MediaSources': [
                {'Id': 'other', 'SupportsDirectPlay': true},
                {
                  'Id': 'original',
                  'TranscodingUrl':
                      '/emby/video.m3u8?audioStreamIndex=1&Static=true',
                  'MediaStreams': [
                    {
                      'Type': 'Audio',
                      'Index': 1,
                      'DisplayTitle': 'Italiano',
                      'IsDefault': true,
                    },
                    {'Type': 'Audio', 'Index': 3, 'DisplayTitle': 'Inglese'},
                  ],
                },
              ],
            }),
            200,
          );
        }),
      );
      client.base = Uri.parse('https://example.test/emby');
      client.token = 'test';
      client.userId = 'user';
      final plan = await client.playback(
        LoonaItem(id: '1', title: 'Film', type: 'Movie'),
        audioIndex: 3,
        sourceId: 'original',
      );
      expect(plan.sourceId, 'original');
      expect(plan.url.queryParameters['AudioStreamIndex'], '3');
      expect(plan.url.queryParameters.containsKey('audioStreamIndex'), false);
      expect(plan.url.queryParameters.containsKey('Static'), false);
      expect(plan.audioTracks.map((t) => t.index), [1, 3]);
      client.httpClient.close();
    },
  );
  test('Playback selection preserves source and all Emby subtitle streams', () async {
    final client = EmbyClient(
      client: MockClient((request) async {
        expect(request.url.path, '/emby/Items/1/PlaybackInfo');
        final body = jsonDecode(request.body) as Map;
        expect(body['MediaSourceId'], 'original');
        expect(body['AudioStreamIndex'], 3);
        expect(body['SubtitleStreamIndex'], 5);
        expect(body['EnableDirectPlay'], false);
        return http.Response(
          jsonEncode({
            'PlaySessionId': 'session',
            'MediaSources': [
              {
                'Id': 'original',
                'TranscodingUrl':
                    '/emby/videos/1/master.m3u8?AudioStreamIndex=3&SubtitleStreamIndex=5&Static=true',
                'MediaStreams': [
                  {'Type': 'Audio', 'Index': 3, 'Language': 'ita', 'DisplayTitle': 'Italiano'},
                  {'Type': 'Subtitle', 'Index': 4, 'Language': 'eng', 'DisplayTitle': 'English CC'},
                  {'Type': 'Subtitle', 'Index': 5, 'Language': 'ita', 'DisplayTitle': 'Italiano'},
                ],
              },
            ],
          }),
          200,
        );
      }),
    );
    client.base = Uri.parse('https://example.test/emby');
    client.token = 'test';
    client.userId = 'user';
    final plan = await client.playback(
      LoonaItem(id: '1', title: 'Film', type: 'Movie'),
      audioIndex: 3,
      subtitleIndex: 5,
      sourceId: 'original',
    );
    expect(plan.sourceId, 'original');
    expect(plan.subtitleTracks.map((track) => track.index), [4, 5]);
    expect(plan.subtitleTracks.last.language, 'ita');
    expect(plan.url.queryParameters['AudioStreamIndex'], '3');
    expect(plan.url.queryParameters['SubtitleStreamIndex'], '5');
    expect(plan.url.queryParameters.containsKey('Static'), false);
    client.httpClient.close();
  });
  test('TV playback transcodes sources above the selected bitrate limit', () async {
    final client = EmbyClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'MediaSources': [
              {
                'Id': 'original',
                'SupportsDirectPlay': true,
                'Bitrate': 50000000,
                'TranscodingUrl': '/emby/videos/1/master.m3u8',
              },
            ],
          }),
          200,
        );
      }),
    );
    client.base = Uri.parse('https://example.test/emby');
    client.token = 'test';
    client.userId = 'user';
    final plan = await client.playback(
      LoonaItem(id: '1', title: 'Film', type: 'Movie'),
      television: true,
      maxStreamingBitrate: 20000000,
    );
    expect(plan.method, 'Transcode');
    expect(plan.url.path, '/emby/videos/1/master.m3u8');
    client.httpClient.close();
  });
}
