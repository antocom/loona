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
      'ImageTags': {'Primary': 'p', 'Logo': 'l'},
      'BackdropImageTags': ['b'],
      'UserData': {'PlaybackPositionTicks': 20000000},
      'ProviderIds': {'Imdb': 'tt123'},
      'People': [
        {'Name': 'Director', 'Type': 'Director'},
      ],
    });
    expect(item.logo, '1');
    expect(item.backdrop, '1');
    expect(item.resume, 2);
    expect(item.directors, ['Director']);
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
        expect(profile['MaxStreamingBitrate'], 80000000);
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
      const LoonaItem(id: '1', title: 'Film', type: 'Movie'),
      television: true,
    );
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
        const LoonaItem(id: '1', title: 'Film', type: 'Movie'),
      );
      expect(plan.method, 'DirectPlay');
      expect(plan.url.queryParameters['MediaSourceId'], 'original');
    },
  );
}
