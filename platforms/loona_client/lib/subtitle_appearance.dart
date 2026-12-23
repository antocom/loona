import 'dart:async';
import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'shared_settings.dart';

class SubtitleAppearance {
  final double size, background, position;
  final String color, font;
  final bool outline;
  const SubtitleAppearance({
    this.size = 24,
    this.background = .75,
    this.position = .08,
    this.color = 'white',
    this.font = 'system',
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
  static const fonts = <String, String>{
    'system': 'Predefinito',
    'rounded': 'Arrotondato',
    'serif': 'Serif',
    'monospace': 'Monospazio',
    'condensed': 'Condensato',
  };

  SubtitleAppearance copy({
    double? size,
    double? background,
    double? position,
    String? color,
    String? font,
    bool? outline,
  }) => SubtitleAppearance(
    size: size ?? this.size,
    background: background ?? this.background,
    position: position ?? this.position,
    color: color ?? this.color,
    font: font ?? this.font,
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
    font: fonts.containsKey(prefs.getString('subtitleFont'))
        ? prefs.getString('subtitleFont')!
        : 'system',
    outline: prefs.getBool('subtitleOutline') ?? true,
  );

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setDouble('subtitleSize', size),
      prefs.setDouble('subtitleBackground', background),
      prefs.setDouble('subtitlePosition', position),
      prefs.setString('subtitleColor', color),
      prefs.setString('subtitleFont', font),
      prefs.setBool('subtitleOutline', outline),
    ]);
    unawaited(SharedSettings.publish());
  }

  List<String> get _fontFamilies => switch (font) {
    'rounded' => const [
      'sans-serif-rounded',
      'Arial Rounded MT Bold',
      'Nunito',
    ],
    'serif' => const ['serif', 'Georgia', 'Times New Roman'],
    'monospace' => const ['monospace', 'Consolas', 'Courier New'],
    'condensed' => const [
      'sans-serif-condensed',
      'Roboto Condensed',
      'Arial Narrow',
    ],
    _ => const [],
  };

  TextStyle get textStyle {
    final families = _fontFamilies;
    return TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: 1.25,
      fontFamily: families.isEmpty ? null : families.first,
      fontFamilyFallback: families.length > 1 ? families.sublist(1) : null,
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
  }

  SubtitleViewConfiguration view(double height) => SubtitleViewConfiguration(
    style: textStyle,
    textScaler: TextScaler.noScaling,
    padding: EdgeInsets.fromLTRB(24, 0, 24, height * position),
  );
}
