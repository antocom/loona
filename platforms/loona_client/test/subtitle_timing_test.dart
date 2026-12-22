import 'package:flutter_test/flutter_test.dart';
import 'package:loona/subtitle_timing.dart';

void main() {
  test('subtitle delay keeps signed milliseconds within range', () {
    expect(clampSubtitleDelay(-125), -125);
    expect(clampSubtitleDelay(245), 245);
    expect(clampSubtitleDelay(-20000), -10000);
    expect(clampSubtitleDelay(20000), 10000);
  });
}
