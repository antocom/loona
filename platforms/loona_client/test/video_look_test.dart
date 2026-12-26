import 'package:flutter_test/flutter_test.dart';
import 'package:loona/video_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('unknown or missing id falls back to standard', () {
    expect(VideoLook.lookup(null).id, 'standard');
    expect(VideoLook.lookup('missing').id, 'standard');
    expect(VideoLook.lookup('cinema').name, 'Cinema');
    expect(VideoLook.standard.isDefault, isTrue);
  });

  test('loads the saved look', () async {
    SharedPreferences.setMockInitialValues({'videoLook': 'night'});
    final prefs = await SharedPreferences.getInstance();
    expect(VideoLook.load(prefs).id, 'night');
  });

  test('default matrix keeps colours unchanged', () {
    final m = videoLookMatrix();
    expect(m.length, 20);
    expect(m[0], closeTo(1, 1e-6));
    expect(m[6], closeTo(1, 1e-6));
    expect(m[12], closeTo(1, 1e-6));
    expect(m[18], closeTo(1, 1e-6));
    expect(m[19], closeTo(0, 1e-6));
    for (final index in [1, 2, 3, 4, 5, 7, 8, 9]) {
      expect(m[index], closeTo(0, 1e-6));
    }
  });

  test('noir removes colour and keeps luma', () {
    final m = videoLookMatrix(saturation: 0, contrast: 1);
    expect(m[0], closeTo(0.2126, 1e-6));
    expect(m[1], closeTo(0.7152, 1e-6));
    expect(m[2], closeTo(0.0722, 1e-6));
    expect(m[5], closeTo(0.2126, 1e-6));
    expect(m[12], closeTo(0.0722, 1e-6));
  });

  test('contrast and brightness move the offset, warmth tints', () {
    final dark = videoLookMatrix(contrast: 0.96, brightness: -0.1);
    expect(dark[6], closeTo(0.96, 1e-6));
    expect(dark[4], closeTo((0.5 * 0.04 - 0.1) * 255, 1e-6));
    final warm = videoLookMatrix(warmth: 0.4);
    expect(warm[0], closeTo(1.048, 1e-6));
    expect(warm[12], closeTo(0.952, 1e-6));
  });
}
