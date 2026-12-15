import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Programmatic travel artwork: sky, sun, clouds, a dotted flight path, a
/// plane and suitcases. Beautiful must not mean heavy — no image assets,
/// just shapes, so the home hero and the trip pass feel alive while the
/// step-by-step layout and one big action stay exactly as simple.
class TravelScenePainter extends CustomPainter {
  const TravelScenePainter({this.compact = false, this.rtl = false});

  /// Compact drops the suitcases, for the narrower trip-pass card.
  final bool compact;

  /// Mirrors the scene so art stays opposite the text in RTL.
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    double mx(double f) => rtl ? w * (1 - f) : w * f;

    // Sun with a soft halo, top corner.
    final sunX = compact ? 0.10 : 0.86;
    final sun = Offset(mx(sunX), h * 0.24);
    final halo = compact ? 0.18 : 0.30;
    final core = compact ? 0.09 : 0.16;
    canvas.drawCircle(sun, h * halo, Paint()..color = const Color(0x33FFC24B));
    canvas.drawCircle(sun, h * core, Paint()..color = const Color(0xCCFFC24B));

    // Clouds: overlapping ellipses, low alpha so text stays readable.
    final cloud = Paint()..color = const Color(0x2EFFFFFF);
    for (final (cx, cy, s) in [
      (0.16, 0.20, 1.0),
      (0.55, 0.12, 0.7),
      (0.72, 0.42, 0.55),
    ]) {
      final c = Offset(mx(cx), h * cy);
      final r = h * 0.11 * s;
      canvas.drawOval(
        Rect.fromCenter(center: c, width: r * 3.4, height: r * 1.5),
        cloud,
      );
      canvas.drawCircle(c + Offset(-r * 0.8, r * 0.25), r * 0.75, cloud);
      canvas.drawCircle(c + Offset(r * 0.85, r * 0.2), r * 0.85, cloud);
    }

    // Dotted flight path arcing across the sky.
    final start = Offset(mx(0.04), h * 0.78);
    final control = Offset(mx(0.45), h * 0.02);
    final end = Offset(mx(0.80), h * 0.30);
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
      if (last == null || (p - last).distance > 13) {
        canvas.drawCircle(p, 2.4, dot);
        last = p;
      }
    }

    // The plane at the end of the path, tilted along its direction.
    final planeDx = rtl ? -w * 0.045 : w * 0.045;
    final planeAt = compact
        ? Offset(mx(0.16), h * 0.20)
        : end + Offset(planeDx, -h * 0.02);
    final planeSize = compact ? 0.16 : 0.30;
    _plane(canvas, planeAt, h * planeSize, -0.5);

    if (!compact) {
      // Two suitcases along the bottom edge, behind the text block.
      _suitcase(
        canvas,
        Rect.fromLTWH(mx(0.86) - w * 0.20, h * 0.52, w * 0.20, h * 0.44),
        const Color(0xFFFF8A3D),
        const Color(0xFFE56B1F),
      );
      _suitcase(
        canvas,
        Rect.fromLTWH(mx(0.98) - w * 0.135, h * 0.64, w * 0.135, h * 0.32),
        const Color(0xFF2EC4B6),
        const Color(0xFF159E90),
      );
    }
  }

  void _plane(Canvas canvas, Offset center, double s, double angle) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final body = Paint()..color = Colors.white;
    final shade = Paint()..color = const Color(0xFFCDEFFF);
    // Fuselage.
    final fuselage = Path()
      ..moveTo(-s * 0.55, 0)
      ..quadraticBezierTo(-s * 0.1, -s * 0.16, s * 0.42, -s * 0.10)
      ..quadraticBezierTo(s * 0.62, -s * 0.04, s * 0.62, 0)
      ..quadraticBezierTo(s * 0.62, s * 0.05, s * 0.42, s * 0.10)
      ..quadraticBezierTo(-s * 0.1, s * 0.16, -s * 0.55, 0)
      ..close();
    canvas.drawPath(fuselage, body);
    // Main wing and tail fin.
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
    canvas.drawPath(tail, const Color(0xFFFF8A3D).paint);
    // Windows.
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
    // Handle.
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
    // Straps and a centre band.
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
  bool shouldRepaint(TravelScenePainter oldDelegate) =>
      oldDelegate.compact != compact;
}

extension on Color {
  Paint get paint => Paint()..color = this;
}

/// The hero backdrop: a living sky gradient with the painted scene on top.
/// Content sits in [child]; the art never intercepts touches.
class TravelHero extends StatelessWidget {
  const TravelHero({super.key, required this.child, this.compact = false});

  final Widget child;
  final bool compact;

  /// Mirrors the scene so art stays opposite the text in RTL.
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(compact ? 18 : 24),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0E7C8C), Color(0xFF075864), Color(0xFF064856)],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: TravelScenePainter(
                    compact: compact,
                    rtl: Directionality.of(context) == TextDirection.rtl,
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}
