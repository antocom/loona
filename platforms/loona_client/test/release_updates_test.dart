import 'package:flutter_test/flutter_test.dart';
import 'package:loona/release_updates.dart';

void main() {
  test('Compares release versions numerically', () {
    expect(isNewerLoonaVersion('0.10.0', '0.6.1'), isTrue);
    expect(isNewerLoonaVersion('1.0.0', '0.99.9'), isTrue);
    expect(isNewerLoonaVersion('0.6.1', '0.6.1'), isFalse);
    expect(isNewerLoonaVersion('0.5.9', '0.6.1'), isFalse);
    expect(isNewerLoonaVersion('0.7.0-beta', '0.6.1'), isFalse);
  });

  test('Reads APK asset link from release assets', () {
    final assets = parseReleaseAssets([
      {
        'name': 'Loona-macOS.zip',
        'browser_download_url': 'https://example.test/mac.zip',
      },
      {
        'name': loonaApkAsset,
        'browser_download_url': 'https://example.test/loona.apk',
      },
      {'name': 'bad'},
    ]);
    final release = LoonaRelease('v0.7.0', '', assets);
    expect(release.version, '0.7.0');
    expect(release.androidApk.toString(), 'https://example.test/loona.apk');
  });
}
