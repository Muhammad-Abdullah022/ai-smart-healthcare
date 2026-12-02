import 'package:flutter/material.dart';

/// The app's logo (same drawing as the launcher icon): a heart with a heartbeat line through it.
/// Drawn in code, so it is sharp at every size and needs no image file.
class AppLogo extends StatelessWidget {
  /// The full app icon: green rounded square, white heart, green heartbeat line.
  const AppLogo.badge({super.key, this.size = 56})
      : _badge = true,
        heart = Colors.white,
        line = const Color(0xFF40916C),
        lineOutside = Colors.white;

  /// Only the heart (for use on a coloured or white background).
  const AppLogo.mark({
    super.key,
    this.size = 56,
    this.heart = const Color(0xFF40916C),
    this.line = Colors.white,
    this.lineOutside,
  }) : _badge = false;

  final double size;
  final Color heart;
  final Color line;

  /// Colour of the heartbeat line outside the heart (null = not drawn).
  final Color? lineOutside;
  final bool _badge;

  @override
  Widget build(BuildContext context) {
    final drawing = CustomPaint(
      size: Size.square(size),
      painter: _LogoPainter(heart: heart, line: line, lineOutside: lineOutside, shadow: _badge),
    );
    if (!_badge) return Semantics(label: 'AI Smart Healthcare logo', child: drawing);
    return Semantics(
      label: 'AI Smart Healthcare logo',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.225),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF52B788), Color(0xFF2D6A4F), Color(0xFF1B4332)],
            stops: [0, 0.55, 1],
          ),
        ),
        padding: EdgeInsets.all(size * 0.13),
        child: CustomPaint(
          painter: _LogoPainter(heart: heart, line: line, lineOutside: lineOutside, shadow: true),
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter({required this.heart, required this.line, required this.lineOutside, required this.shadow});

  final Color heart;
  final Color line;
  final Color? lineOutside;
  final bool shadow;

  // Drawn on a 1024 x 1024 grid (the same numbers as the launcher icon's SVG).
  static final Path _heart = Path()
    ..moveTo(512, 840)
    ..cubicTo(300, 700, 160, 570, 160, 405)
    ..cubicTo(160, 282, 255, 190, 372, 190)
    ..cubicTo(440, 190, 490, 224, 512, 272)
    ..cubicTo(534, 224, 584, 190, 652, 190)
    ..cubicTo(769, 190, 864, 282, 864, 405)
    ..cubicTo(864, 570, 724, 700, 512, 840)
    ..close();

  static final Path _pulse = Path()
    ..moveTo(90, 500)
    ..lineTo(345, 500)
    ..lineTo(395, 420)
    ..lineTo(455, 640)
    ..lineTo(525, 330)
    ..lineTo(590, 575)
    ..lineTo(630, 500)
    ..lineTo(934, 500);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 1024;
    canvas.save();
    canvas.translate((size.width - 1024 * s) / 2, (size.height - 1024 * s) / 2);
    canvas.scale(s);
    if (shadow) canvas.drawShadow(_heart, const Color(0xFF0F2A1F), 16, false);
    canvas.drawPath(_heart, Paint()..color = heart);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 44
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (lineOutside != null) canvas.drawPath(_pulse, stroke..color = lineOutside!);
    canvas.save();
    canvas.clipPath(_heart);
    canvas.drawPath(_pulse, stroke..color = line);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.heart != heart || old.line != line || old.lineOutside != lineOutside || old.shadow != shadow;
}
