import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Programmatic travel artwork for the hero's side strip: sky, sun, a
/// dotted flight path, a plane and a suitcase.
///
/// Muhammad's readability rule (2026-12-16, from his screenshot of
/// 1.0.2+5): text never sits on top of the artwork. The scene lives in
/// its own narrow strip beside the text, so no plane, sun, suitcase or
/// decorative dot can ever cross a letter, in Arabic or English.
class TravelScenePainter extends CustomPainter {
  const TravelScenePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Sun with a soft halo, top of the strip.
    final sun = Offset(w * 0.68, h * 0.16);
    canvas.drawCircle(sun, w * 0.34, Paint()..color = const Color(0x33FFC24B));
    canvas.drawCircle(sun, w * 0.19, Paint()..color = const Color(0xCCFFC24B));

    // One quiet cloud, clear of everything else.
    final cloud = Paint()..color = const Color(0x2EFFFFFF);
    final c = Offset(w * 0.34, h * 0.30);
    final r = w * 0.13;
    canvas.drawOval(
      Rect.fromCenter(center: c, width: r * 3.4, height: r * 1.5),
      cloud,
    );
    canvas.drawCircle(c + Offset(-r * 0.8, r * 0.25), r * 0.75, cloud);
    canvas.drawCircle(c + Offset(r * 0.85, r * 0.2), r * 0.85, cloud);

    // Dotted flight path rising through the strip.
    final start = Offset(w * 0.14, h * 0.66);
    final control = Offset(w * 0.30, h * 0.34);
    final end = Offset(w * 0.62, h * 0.40);
    final dot = Paint()..color = const Color(0xB3FFFFFF);
    Offset? last;
    for (var i = 0; i <= 40; i++) {
      final t = i / 40;
      final p = Offset(
        (1 - t) * (1 - t) * start.dx +
            2 * (1 - t) * t * control.dx +
            t * t * end.dx,
        (1 - t) * (1 - t) * start.dy +
            2 * (1 - t) * t * control.dy +
            t * t * end.dy,
      );
      if (last == null || (p - last).distance > 11) {
        canvas.drawCircle(p, 2.2, dot);
        last = p;
      }
    }

    // The plane at the end of the path.
    _plane(canvas, end + Offset(w * 0.10, -h * 0.03), w * 0.52, -0.5);

    // One suitcase standing at the bottom of the strip.
    _suitcase(
      canvas,
      Rect.fromLTWH(w * 0.20, h * 0.74, w * 0.60, h * 0.22),
      const Color(0xFFFF8A3D),
      const Color(0xFFE56B1F),
    );
  }

  void _plane(Canvas canvas, Offset center, double s, double angle) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final body = Paint()..color = Colors.white;
    final shade = Paint()..color = const Color(0xFFCDEFFF);
    final fuselage = Path()
      ..moveTo(-s * 0.55, 0)
      ..quadraticBezierTo(-s * 0.1, -s * 0.16, s * 0.42, -s * 0.10)
      ..quadraticBezierTo(s * 0.62, -s * 0.04, s * 0.62, 0)
      ..quadraticBezierTo(s * 0.62, s * 0.05, s * 0.42, s * 0.10)
      ..quadraticBezierTo(-s * 0.1, s * 0.16, -s * 0.55, 0)
      ..close();
    canvas.drawPath(fuselage, body);
    final wing = Path()
      ..moveTo(-s * 0.02, s * 0.04)
      ..lineTo(-s * 0.30, s * 0.42)
      ..lineTo(-s * 0.12, s * 0.44)
      ..lineTo(s * 0.16, s * 0.06)
      ..close();
    canvas.drawPath(wing, shade);
    final tail = Path()
      ..moveTo(-s * 0.52, -s * 0.02)
      ..lineTo(-s * 0.66, -s * 0.30)
      ..lineTo(-s * 0.50, -s * 0.32)
      ..lineTo(-s * 0.36, -s * 0.04)
      ..close();
    canvas.drawPath(tail, Paint()..color = const Color(0xFFFF8A3D));
    final win = Paint()..color = const Color(0xFF075864);
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(
        Offset(s * (0.02 + i * 0.11), -s * 0.015),
        s * 0.028,
        win,
      );
    }
    canvas.restore();
  }

  void _suitcase(Canvas canvas, Rect r, Color fill, Color strap) {
    final radius = Radius.circular(r.width * 0.16);
    final handle = Paint()
      ..color = fill
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(3, r.width * 0.07);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          r.left + r.width * 0.30,
          r.top - r.height * 0.16,
          r.width * 0.40,
          r.height * 0.22,
        ),
        Radius.circular(r.width * 0.10),
      ),
      handle,
    );
    canvas.drawRRect(RRect.fromRectAndRadius(r, radius), Paint()..color = fill);
    final band = Paint()..color = strap;
    canvas.drawRect(
      Rect.fromLTWH(r.left, r.top + r.height * 0.42, r.width, r.height * 0.16),
      band,
    );
    canvas.drawRect(
      Rect.fromLTWH(r.left + r.width * 0.18, r.top, r.width * 0.09, r.height),
      band,
    );
    canvas.drawRect(
      Rect.fromLTWH(r.left + r.width * 0.73, r.top, r.width * 0.09, r.height),
      band,
    );
  }

  @override
  bool shouldRepaint(TravelScenePainter oldDelegate) => false;
}

/// The hero card: text on a calm, clean gradient, artwork confined to a
/// side strip at the end edge (left in Arabic, right in English). The
/// two never overlap, so every letter stays readable.
class TravelHero extends StatelessWidget {
  const TravelHero({super.key, required this.child, this.compact = false});

  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(compact ? 18 : 24),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0B6B7A), Color(0xFF075864), Color(0xFF064856)],
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: child),
              // The art strip: its own panel, never behind the text.
              Container(
                key: const ValueKey('hero-art-strip'),
                width: compact ? 68 : 92,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF12879B), Color(0xFF0B6B7A)],
                  ),
                ),
                child: const IgnorePointer(
                  child: CustomPaint(painter: TravelScenePainter()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
