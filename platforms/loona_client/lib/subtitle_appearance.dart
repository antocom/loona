import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SubtitleAppearance {
  final double size, background, position;
  final String color;
  final bool outline;
  const SubtitleAppearance({
    this.size = 24,
    this.background = .75,
    this.position = .08,
    this.color = 'white',
    this.outline = true,
  });

  static const colors = <String, Color>{
    'white': Colors.white,
    'yellow': Colors.yellow,
    'cyan': Colors.cyan,
    'green': Colors.greenAccent,
  };
  static const names = <String, String>{
    'white': 'Bianco',
    'yellow': 'Giallo',
    'cyan': 'Ciano',
    'green': 'Verde',
  };

  SubtitleAppearance copy({
    double? size,
    double? background,
    double? position,
    String? color,
    bool? outline,
  }) => SubtitleAppearance(
    size: size ?? this.size,
    background: background ?? this.background,
    position: position ?? this.position,
    color: color ?? this.color,
    outline: outline ?? this.outline,
  );

  static SubtitleAppearance load(SharedPreferences prefs) => SubtitleAppearance(
    size: (prefs.getDouble('subtitleSize') ?? 24).clamp(14, 48).toDouble(),
    background: (prefs.getDouble('subtitleBackground') ?? .75)
        .clamp(0, 1)
        .toDouble(),
    position: prefs.getDouble('subtitlePosition') ?? .08,
    color: colors.containsKey(prefs.getString('subtitleColor'))
        ? prefs.getString('subtitleColor')!
        : 'white',
    outline: prefs.getBool('subtitleOutline') ?? true,
  );

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setDouble('subtitleSize', size),
      prefs.setDouble('subtitleBackground', background),
      prefs.setDouble('subtitlePosition', position),
      prefs.setString('subtitleColor', color),
      prefs.setBool('subtitleOutline', outline),
    ]);
  }

  TextStyle get textStyle => TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w600,
    height: 1.25,
    color: colors[color] ?? Colors.white,
    backgroundColor: Colors.black.withValues(alpha: background.clamp(0, 1)),
    shadows: outline
        ? const [
            Shadow(color: Colors.black, offset: Offset(-1, -1)),
            Shadow(color: Colors.black, offset: Offset(1, -1)),
            Shadow(color: Colors.black, offset: Offset(-1, 1)),
            Shadow(color: Colors.black, offset: Offset(1, 1)),
          ]
        : null,
  );

  SubtitleViewConfiguration view(double height) => SubtitleViewConfiguration(
    style: textStyle,
    textScaler: TextScaler.noScaling,
    padding: EdgeInsets.fromLTRB(24, 0, 24, height * position),
  );
}
