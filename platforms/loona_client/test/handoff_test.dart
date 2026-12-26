import 'package:flutter_test/flutter_test.dart';
import 'package:loona/handoff.dart';

void main() {
  final now = DateTime.fromMillisecondsSinceEpoch(1767225600000);

  HandoffState sample({String device = 'other', DateTime? at, bool playing = true}) =>
      HandoffState(
        itemId: 'item-1',
        title: 'Episodio',
        subtitle: 'Serie · S01 E02',
        position: 754.4,
        duration: 2400,
        deviceId: device,
        deviceName: 'Telefono Android',
        updatedAt: at ?? now,
        playing: playing,
      );

  test('round trips through Emby preferences', () {
    final encoded = sample().toPrefs();
    final decoded = HandoffState.fromPrefs(encoded);
    expect(decoded, isNotNull);
    expect(decoded!.itemId, 'item-1');
    expect(decoded.title, 'Episodio');
    expect(decoded.subtitle, 'Serie · S01 E02');
    expect(decoded.position, closeTo(754.4, 0.01));
    expect(decoded.duration, closeTo(2400, 0.01));
    expect(decoded.deviceId, 'other');
    expect(decoded.deviceName, 'Telefono Android');
    expect(decoded.updatedAt.millisecondsSinceEpoch, now.millisecondsSinceEpoch);
    expect(decoded.playing, isTrue);
  });

  test('rejects empty preferences and missing timestamps', () {
    expect(HandoffState.fromPrefs(null), isNull);
    expect(HandoffState.fromPrefs({}), isNull);
    expect(
      HandoffState.fromPrefs({'itemId': 'x', 'updatedAt': '0'}),
      isNull,
    );
  });

  test('only shows handoff from another fresh device', () {
    final active = sample();
    expect(
      active.activeFor(currentDeviceId: 'this', now: now),
      isTrue,
    );
    expect(
      active.activeFor(currentDeviceId: 'other', now: now),
      isFalse,
    );
    expect(
      active.activeFor(
        currentDeviceId: 'this',
        now: now.add(const Duration(hours: 13)),
      ),
      isFalse,
    );
    expect(
      active.activeFor(
        currentDeviceId: 'this',
        now: now.subtract(const Duration(hours: 2)),
      ),
      isFalse,
    );
  });

  test('hides finished titles and handles paused state', () {
    final finished = HandoffState(
      itemId: 'item-2',
      title: 'Film',
      position: 2390,
      duration: 2400,
      deviceId: 'other',
      deviceName: 'Mac',
      updatedAt: now,
      playing: false,
    );
    expect(finished.isFinished(), isTrue);
    final paused = sample(playing: false);
    expect(paused.activeFor(currentDeviceId: 'this', now: now), isTrue);
    expect(
      HandoffState.fromPrefs(paused.toPrefs())!.playing,
      isFalse,
    );
  });

  test('formats positions with and without hours', () {
    expect(handoffClock(0), '0:00');
    expect(handoffClock(65), '1:05');
    expect(handoffClock(3725), '1:02:05');
    expect(handoffClock(double.nan), '0:00');
  });
}
