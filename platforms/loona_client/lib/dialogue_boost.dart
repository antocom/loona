import 'package:shared_preferences/shared_preferences.dart';

/// Voice clarity presets. Dialog Boost lifts quiet dialogue and lowers loud
/// peaks. The values mirror the macOS client.
class DialogueBoost {
  final String id, name, detail;
  /// Linear amplitude where compression starts.
  final double threshold;
  final double ratio;
  /// Linear gain added after compression to lift quiet speech.
  final double makeup;

  const DialogueBoost({
    required this.id,
    required this.name,
    required this.detail,
    this.threshold = 1,
    this.ratio = 1,
    this.makeup = 1,
  });

  static const off = DialogueBoost(
    id: 'off',
    name: 'Spento',
    detail: 'Suono originale.',
  );

  static const medium = DialogueBoost(
    id: 'medium',
    name: 'Medio',
    detail: 'Voce più chiara, suoni forti più bassi.',
    threshold: 0.063,
    ratio: 4,
    makeup: 2.5,
  );

  static const strong = DialogueBoost(
    id: 'strong',
    name: 'Forte',
    detail: 'Voce molto più chiara per ambienti rumorosi.',
    threshold: 0.0316,
    ratio: 6,
    makeup: 4,
  );

  static const all = <DialogueBoost>[off, medium, strong];

  bool get isOff => id == off.id;

  static DialogueBoost lookup(String? id) =>
      all.where((level) => level.id == id).firstOrNull ?? off;

  static DialogueBoost load(SharedPreferences prefs) =>
      lookup(prefs.getString('dialogueBoost'));

  /// Audio filter chain for the mpv based player. Empty when off.
  String get audioFilter {
    if (isOff) return '';
    return 'lavfi=[acompressor=threshold=$threshold:ratio=$ratio:'
        'attack=8:release=180:makeup=$makeup]';
  }
}
