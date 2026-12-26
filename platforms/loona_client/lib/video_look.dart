import 'package:shared_preferences/shared_preferences.dart';

/// Colour presets applied to the video. Values mirror the macOS client.
class VideoLook {
  final String id, name, detail;
  final double saturation, contrast, brightness;
  /// -1 cool, +1 warm. Zero leaves the colours unchanged.
  final double warmth;
  const VideoLook({
    required this.id,
    required this.name,
    required this.detail,
    this.saturation = 1,
    this.contrast = 1,
    this.brightness = 0,
    this.warmth = 0,
  });

  static const standard = VideoLook(
    id: 'standard',
    name: 'Originale',
    detail: 'Colori del file',
  );

  static const all = <VideoLook>[
    standard,
    VideoLook(
      id: 'vivid',
      name: 'Vivace',
      detail: 'Colori più pieni',
      saturation: 1.28,
      contrast: 1.08,
      brightness: 0.02,
    ),
    VideoLook(
      id: 'cinema',
      name: 'Cinema',
      detail: 'Contrasto e toni caldi',
      saturation: 0.94,
      contrast: 1.12,
      brightness: -0.01,
      warmth: 0.4,
    ),
    VideoLook(
      id: 'night',
      name: 'Notte',
      detail: 'Meno luce, toni freddi',
      saturation: 0.88,
      contrast: 0.96,
      brightness: -0.10,
      warmth: -0.4,
    ),
    VideoLook(
      id: 'noir',
      name: 'Bianco e nero',
      detail: 'Solo scala di grigi',
      saturation: 0,
      contrast: 1.14,
    ),
  ];

  bool get isDefault => id == standard.id;

  static VideoLook lookup(String? id) =>
      all.where((look) => look.id == id).firstOrNull ?? standard;

  static VideoLook load(SharedPreferences prefs) =>
      lookup(prefs.getString('videoLook'));

  List<double> get matrix => videoLookMatrix(
    saturation: saturation,
    contrast: contrast,
    brightness: brightness,
    warmth: warmth,
  );
}

/// Builds a 4×5 colour matrix (as accepted by `ColorFilter.matrix`) that
/// applies saturation, then contrast and brightness, then warmth.
List<double> videoLookMatrix({
  double saturation = 1,
  double contrast = 1,
  double brightness = 0,
  double warmth = 0,
}) {
  const lr = 0.2126, lg = 0.7152, lb = 0.0722;
  final s = saturation.clamp(0, 2).toDouble();
  final c = contrast.clamp(0.2, 2.5).toDouble();
  final b = brightness.clamp(-0.5, 0.5).toDouble();
  final w = warmth.clamp(-1, 1).toDouble();
  final rGain = 1 + 0.12 * w;
  final bGain = 1 - 0.12 * w;
  final offset = (0.5 * (1 - c) + b) * 255;

  double sat(double weight) => weight * (1 - s);
  final rowR = [
    (sat(lr) + s) * c * rGain,
    sat(lg) * c * rGain,
    sat(lb) * c * rGain,
    0.0,
    offset * rGain,
  ];
  final rowG = [
    sat(lr) * c,
    (sat(lg) + s) * c,
    sat(lb) * c,
    0.0,
    offset,
  ];
  final rowB = [
    sat(lr) * c * bGain,
    sat(lg) * c * bGain,
    (sat(lb) + s) * c * bGain,
    0.0,
    offset * bGain,
  ];
  return [...rowR, ...rowG, ...rowB, 0, 0, 0, 1, 0];
}
