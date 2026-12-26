import 'package:flutter_test/flutter_test.dart';
import 'package:loona/dialogue_boost.dart';

void main() {
  test('levels mirror the macOS client', () {
    expect(DialogueBoost.all.map((level) => level.id), ['off', 'medium', 'strong']);
    expect(DialogueBoost.all.map((level) => level.name), ['Spento', 'Medio', 'Forte']);
    expect(DialogueBoost.lookup('strong'), DialogueBoost.strong);
    expect(DialogueBoost.lookup('missing'), DialogueBoost.off);
    expect(DialogueBoost.lookup(null), DialogueBoost.off);
  });

  test('filter is empty when off and compresses when on', () {
    expect(DialogueBoost.off.audioFilter, isEmpty);
    for (final level in [DialogueBoost.medium, DialogueBoost.strong]) {
      expect(level.audioFilter, startsWith('lavfi=[acompressor='));
      expect(level.audioFilter, contains('ratio=${level.ratio}'));
      expect(level.audioFilter, contains('makeup=${level.makeup}'));
    }
    expect(DialogueBoost.strong.threshold, lessThan(DialogueBoost.medium.threshold));
    expect(DialogueBoost.strong.makeup, greaterThan(DialogueBoost.medium.makeup));
  });
}
