import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'catalog.dart';

/// Settings shared between devices through the Emby user profile.
class SharedSettings {
  static EmbyClient? _emby;
  static const _storage = FlutterSecureStorage();
  static const _path = 'DisplayPreferences/loona-settings';
  static const _client = 'Loona';

  static const stringPrefs = <String, String>{
    'radarr.address': 'radarrAddress',
    'radarr.rootFolder': 'radarrRootFolder',
    'radarr.qualityProfileId': 'radarrQualityProfileId',
    'sonarr.address': 'sonarrAddress',
    'sonarr.rootFolder': 'sonarrRootFolder',
    'sonarr.qualityProfileId': 'sonarrQualityProfileId',
    'tmdb.apiKey': 'tmdbApiKey',
    'navigationLayout': 'navigationLayout',
    'subtitleColor': 'subtitleColor',
    'subtitleFont': 'subtitleFont',
    'preferredAudioLanguage': 'preferredAudioLanguage',
    'preferredSubtitleLanguage': 'preferredSubtitleLanguage',
    'videoLook': 'videoLook',
  };

  static const doublePrefs = <String, String>{
    'subtitleSize': 'subtitleSize',
    'subtitleBackground': 'subtitleBackground',
    'subtitlePosition': 'subtitlePosition',
    'seriesThemeVolume': 'seriesThemeVolume',
  };

  static const boolPrefs = <String, String>{
    'subtitleOutline': 'subtitleOutline',
    'seriesThemeEnabled': 'seriesThemeEnabled',
  };

  static const secretKeys = <String, String>{
    'radarr.apiKey': 'radarr.apiKey',
    'sonarr.apiKey': 'sonarr.apiKey',
  };

  static void attach(EmbyClient? emby) {
    _emby = emby;
  }

  static void detach() {
    _emby = null;
  }

  static Future<Map<String, String>> _local() async {
    final prefs = await SharedPreferences.getInstance();
    final values = <String, String>{};
    for (final entry in stringPrefs.entries) {
      final value = prefs.getString(entry.value);
      if (value != null && value.isNotEmpty) values[entry.key] = value;
    }
    for (final entry in doublePrefs.entries) {
      final value = prefs.getDouble(entry.value);
      if (value != null) values[entry.key] = value.toString();
    }
    for (final entry in boolPrefs.entries) {
      final value = prefs.getBool(entry.value);
      if (value != null) values[entry.key] = value ? 'true' : 'false';
    }
    for (final entry in secretKeys.entries) {
      try {
        final value = await _storage.read(key: entry.value);
        if (value != null && value.isNotEmpty) values[entry.key] = value;
      } catch (_) {
        // Secure storage may be unavailable in tests or on some hosts.
      }
    }
    return values;
  }

  static Future<void> _apply(Map<String, String> remote) async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in stringPrefs.entries) {
      final value = remote[entry.key];
      if (value != null && value.isNotEmpty) {
        await prefs.setString(entry.value, value);
      }
    }
    for (final entry in doublePrefs.entries) {
      final value = double.tryParse(remote[entry.key] ?? '');
      if (value != null) await prefs.setDouble(entry.value, value);
    }
    for (final entry in boolPrefs.entries) {
      final raw = remote[entry.key];
      if (raw == 'true' || raw == 'false') {
        await prefs.setBool(entry.value, raw == 'true');
      }
    }
    for (final entry in secretKeys.entries) {
      final value = remote[entry.key];
      if (value != null && value.isNotEmpty) {
        try {
          await _storage.write(key: entry.value, value: value);
        } catch (_) {
          // Ignore secure storage errors.
        }
      }
    }
  }

  static Future<Map<String, String>> _fetch(EmbyClient emby) async {
    final data = await emby.get(_path, {
      'userId': emby.userId,
      'client': _client,
    });
    final raw = data['CustomPrefs'];
    if (raw is! Map) return {};
    return {
      for (final entry in raw.entries)
        if (entry.value != null && '${entry.value}'.isNotEmpty)
          '${entry.key}': '${entry.value}',
    };
  }

  static Future<void> _save(EmbyClient emby, Map<String, String> values) =>
      emby.post(
        _path,
        {
          'Id': 'loona-settings',
          'UserId': emby.userId,
          'Client': _client,
          'CustomPrefs': values,
        },
        {'userId': emby.userId},
      );

  /// Refreshes the shared settings from the currently connected server.
  static Future<void> refresh() async {
    final emby = _emby;
    if (emby != null) await sync(emby);
  }

  /// Loads the server copy, merges it with local values and saves the result.
  static Future<void> sync(EmbyClient emby) async {
    _emby = emby;
    try {
      final remote = await _fetch(emby);
      if (remote.isNotEmpty) await _apply(remote);
      final local = await _local();
      final merged = {...remote, ...local};
      final changed =
          merged.length != remote.length ||
          merged.entries.any((entry) => remote[entry.key] != entry.value);
      if (changed) await _save(emby, merged);
    } catch (_) {
      // Keep local settings if the server is unavailable.
    }
  }

  /// Sends the current local settings to the Emby user profile.
  static Future<void> publish() async {
    final emby = _emby;
    if (emby == null || emby.base == null || emby.token.isEmpty) return;
    try {
      final remote = await _fetch(emby);
      final merged = {...remote, ...(await _local())};
      await _save(emby, merged);
    } catch (_) {
      // Sharing is best effort.
    }
  }
}
