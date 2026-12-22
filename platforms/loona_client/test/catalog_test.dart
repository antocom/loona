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
