import 'dart:io';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Handoff keeps the last playback point on the Emby profile so another Loona
/// device can offer to continue the same title.
const Duration handoffMaxAge = Duration(hours: 12);
const String handoffPath = 'DisplayPreferences/loona-handoff';
const String handoffPreferenceId = 'loona-handoff';

class HandoffState {
  final String itemId, title, subtitle, deviceId, deviceName;
  final double position, duration;
  final DateTime updatedAt;
  final bool playing;

  const HandoffState({
    required this.itemId,
    required this.title,
    this.subtitle = '',
    required this.position,
    this.duration = 0,
    required this.deviceId,
    required this.deviceName,
    required this.updatedAt,
    this.playing = false,
  });

  Map<String, String> toPrefs() => {
    'itemId': itemId,
    'title': title,
    'subtitle': subtitle,
    'position': position.toStringAsFixed(2),
    'duration': duration.toStringAsFixed(2),
    'deviceId': deviceId,
    'deviceName': deviceName,
    'updatedAt': '${updatedAt.millisecondsSinceEpoch}',
    'playing': playing ? 'true' : 'false',
  };

  static HandoffState? fromPrefs(Map<String, String>? raw) {
    if (raw == null) return null;
    final itemId = (raw['itemId'] ?? '').trim();
    if (itemId.isEmpty) return null;
    final millis = int.tryParse((raw['updatedAt'] ?? '').trim()) ?? 0;
    if (millis <= 0) return null;
    final position = double.tryParse((raw['position'] ?? '').trim()) ?? 0;
    final duration = double.tryParse((raw['duration'] ?? '').trim()) ?? 0;
    final name = (raw['deviceName'] ?? '').trim();
    return HandoffState(
      itemId: itemId,
      title: (raw['title'] ?? '').trim(),
      subtitle: (raw['subtitle'] ?? '').trim(),
      position: position < 0 ? 0 : position,
      duration: duration < 0 ? 0 : duration,
      deviceId: (raw['deviceId'] ?? '').trim(),
      deviceName: name.isEmpty ? 'Dispositivo Loona' : name,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(millis),
      playing: raw['playing'] == 'true',
    );
  }

  /// True when the title was watched almost to the end.
  bool isFinished() => duration > 0 && position >= duration - 20;

  /// True when this handoff comes from another device and is still fresh.
  bool activeFor({
    required String currentDeviceId,
    required DateTime now,
    Duration maxAge = handoffMaxAge,
  }) {
    if (itemId.isEmpty || deviceId.isEmpty) return false;
    if (deviceId == currentDeviceId) return false;
    final age = now.difference(updatedAt);
    if (age > maxAge) return false;
    // Ignore far-future timestamps caused by a wrong device clock.
    if (age < const Duration(hours: -1)) return false;
    return true;
  }
}

/// Formats a playback position in seconds as m:ss or h:mm:ss.
String handoffClock(double seconds) {
  final total = seconds.isFinite && seconds > 0 ? seconds.floor() : 0;
  String two(int value) => value.toString().padLeft(2, '0');
  if (total >= 3600) {
    return '${total ~/ 3600}:${two(total % 3600 ~/ 60)}:${two(total % 60)}';
  }
  return '${total ~/ 60}:${two(total % 60)}';
}

/// Stable per-install device id, created on first use.
Future<String> handoffDeviceId() async {
  final prefs = await SharedPreferences.getInstance();
  final saved = (prefs.getString('handoffDeviceId') ?? '').trim();
  if (saved.isNotEmpty) return saved;
  final random = Random.secure();
  final id = List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  await prefs.setString('handoffDeviceId', id);
  return id;
}

/// Friendly device name shown on the other device.
String handoffDeviceName({bool tv = false}) {
  String host = '';
  try {
    host = Platform.localHostname.trim();
  } catch (_) {
    host = '';
  }
  if (host.isNotEmpty && host.toLowerCase() != 'localhost') return host;
  if (Platform.isAndroid) return tv ? 'TV' : 'Telefono Android';
  if (Platform.isIOS) return 'iPhone';
  if (Platform.isMacOS) return 'Mac';
  if (Platform.isWindows) return 'PC Windows';
  if (Platform.isLinux) return 'PC Linux';
  return 'Dispositivo Loona';
}
