import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'main.dart';

/// The Loona mark used by the macOS app: a rounded tile with the play glyph
/// and the orbit ring. It replaces the old app icon asset, that carried the
/// word "Loona" inside and doubled the title next to the wordmark.
class LoonaMark extends StatelessWidget {
  final double size;
  const LoonaMark({super.key, this.size = 34});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .23),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: .35),
            blurRadius: size * .16,
          ),
        ],
      ),
      child: CustomPaint(painter: _LoonaMarkPainter(size)),
    );
  }
}

/// The macOS wordmark: the mark followed by "Loona" in the accent gradient.
class LoonaBrand extends StatelessWidget {
  final double markSize;
  final double fontSize;
  const LoonaBrand({super.key, this.markSize = 30, this.fontSize = 21});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LoonaMark(size: markSize),
        SizedBox(width: markSize * .3),
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [textMain, accent, mint],
          ).createShader(bounds),
          blendMode: BlendMode.srcIn,
          child: Text(
            'Loona',
            style: TextStyle(
              fontSize: fontSize,
              height: 1,
              color: Colors.white,
              fontWeight: FontWeight.w800,
              letterSpacing: -fontSize * .025,
            ),
          ),
        ),
      ],
    );
  }
}

class _LoonaMarkPainter extends CustomPainter {
  final double size;
  const _LoonaMarkPainter(this.size);

  Path _playGlyph(Rect r) {
    double x(double v) => r.left + r.width * v;
    double y(double v) => r.top + r.height * v;
    final p = Path();
    p.moveTo(x(.16), y(.05));
    p.quadraticBezierTo(x(.30), y(.03), x(.50), y(.19));
    p.lineTo(x(.94), y(.43));
    p.quadraticBezierTo(x(1.03), y(.50), x(.94), y(.57));
    p.lineTo(x(.50), y(.82));
    p.quadraticBezierTo(x(.30), y(.97), x(.16), y(.95));
    p.quadraticBezierTo(x(0), y(.90), x(.03), y(.76));
    p.lineTo(x(.03), y(.24));
    p.quadraticBezierTo(x(0), y(.11), x(.16), y(.05));
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final rect = Offset.zero & Size(size, size);
    final radius = size * .23;
    final tile = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(
      tile,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff24214a), Color(0xff0a0b1a)],
        ).createShader(rect),
    );
    final inset = size * .016;
    final rim = RRect.fromRectAndRadius(
      rect.deflate(inset),
      Radius.circular(radius - inset),
    );
    canvas.drawRRect(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, size * .032)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: .8),
            accent.withValues(alpha: .18),
            mint.withValues(alpha: .7),
          ],
        ).createShader(rect),
    );
    canvas.save();
    canvas.translate(size / 2, size / 2);
    final glyphSide = size * .48;
    final glyphRect = Rect.fromCenter(
      center: Offset.zero,
      width: glyphSide,
      height: glyphSide,
    );
    canvas.drawPath(
      _playGlyph(glyphRect),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffe0d1ff), accent, mint],
        ).createShader(glyphRect),
    );
    canvas.rotate(-20 * math.pi / 180);
    final orbit = Rect.fromCenter(
      center: Offset.zero,
      width: size * .74,
      height: size * .30,
    );
    canvas.drawOval(
      orbit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, size * .055)
        ..shader = const LinearGradient(
          colors: [accent, Color(0xff9ef2eb)],
        ).createShader(orbit),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LoonaMarkPainter oldDelegate) => oldDelegate.size != size;
}
