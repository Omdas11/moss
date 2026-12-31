import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Only the shallow strip of foliage repaints. A slow clock keeps the rest of
/// the gallery idle, and stops entirely when collapsed, covered or paused.
class Meadow extends StatefulWidget {
  const Meadow({super.key, this.animate = true});
  final bool animate;
  @override
  State<Meadow> createState() => _MeadowState();
}

class _MeadowState extends State<Meadow> with WidgetsBindingObserver {
  final _phase = ValueNotifier<double>(0);
  Timer? _timer;
  bool _enabled = false;
  bool _resumed = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled =
        TickerMode.of(context) && !MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(Meadow old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    if (_enabled && _resumed && widget.animate) {
      _timer ??= Timer.periodic(
        const Duration(milliseconds: 50),
        (_) => _phase.value += .05,
      );
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: RepaintBoundary(
        child: ClipRect(
          child: CustomPaint(
            painter: _Bank(c),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _Lights(_phase),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Bank extends CustomPainter {
  _Bank(this.c);
  final ColorScheme c;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final random = math.Random(76);
    final paint = Paint();
    final night = c.brightness == Brightness.dark;
    final sky = Offset.zero & size;
    canvas.drawRect(
      sky,
      paint
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [c.primary.withAlpha(0), c.primary.withAlpha(55)],
        ).createShader(sky),
    );
    paint.shader = null;
    final shades = night
        ? [0xff174838, 0xff20644b, 0xff318061, 0xff143e32]
        : [0xffc1e2bc, 0xff83c49b, 0xff48a37c, 0xff176850];
    for (var j = 0; j < 4; j++) {
      final ink = Color.lerp(Color(shades[j]), c.primary, .14)!;
      double ridge(double x) =>
          h *
          (.48 +
              .16 * j +
              .14 * math.sin(x / w * 5 + j * .82) +
              .043 * math.cos(x / w * 14 + j * 2));
      final bank = Path()..moveTo(0, h);
      for (double x = 0; x <= w + 2; x += 2) {
        bank.lineTo(x, ridge(x));
      }
      bank.lineTo(w, h);
      bank.close();
      canvas.drawPath(bank, paint..color = ink);
      for (double x = -3; x < w + 3; x += 1 + random.nextDouble() * 3) {
        final y = ridge(x) + 1;
        final l = 1 + random.nextDouble() * h * .16;
        final bend = math.sin(x / 21 + j) * l * .55;
        final tip = Offset(x + bend, y - l);
        final blade = Path()
          ..moveTo(x - 1.3, y)
          ..quadraticBezierTo(x - 1, y - l * .7, tip.dx, tip.dy)
          ..quadraticBezierTo(x + 1, y - l * .55, x + 1.3, y)
          ..close();
        canvas.drawPath(blade, paint..color = ink);
        if (random.nextDouble() < .19) {
          canvas.drawCircle(
            tip,
            random.nextDouble() * 1.3 + .4,
            paint..color = Color.lerp(ink, const Color(0xffd5f68d), .52)!,
          );
        }
      }
    }
    // Paired fern leaves, silhouetted against the more distant ridges.
    for (final (x, len, lean) in [
      (.08, .58, -.56),
      (.12, .48, .33),
      (.69, .49, -.64),
      (.86, .78, .36),
      (.94, .54, .77),
    ]) {
      canvas.save();
      canvas.translate(x * w, h + 2);
      canvas.rotate(lean);
      final l = len * h;
      paint.color = night ? const Color(0xff62b58a) : const Color(0xff21664e);
      canvas.drawRect(Rect.fromLTRB(-.65, -l, .65, 1), paint);
      for (int i = 1; i <= 6; i++) {
        for (final sign in [-1, 1]) {
          canvas.save();
          canvas.translate(0, -l * i / 6);
          canvas.rotate(sign * .98);
          final r = l * (.14 - .012 * i);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(0, -r),
              width: r * .85,
              height: 2 * r,
            ),
            paint,
          );
          canvas.restore();
        }
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Bank old) => old.c != c;
}

class _Lights extends CustomPainter {
  _Lights(this.time) : super(repaint: time);
  final ValueNotifier<double> time;
  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint();
    // Thin arching seed heads moving independently in a breeze.
    for (final x in [.19, .25, .57, .62, .78, .82]) {
      final base = Offset(s.width * x, s.height);
      final tip =
          base +
          Offset(
            5 * math.sin(time.value * 1.35 + x * 32),
            -s.height * (.51 + .21 * math.cos(x * 32)),
          );
      final path = Path()
        ..moveTo(base.dx, base.dy)
        ..quadraticBezierTo(base.dx - 4, s.height * .65, tip.dx, tip.dy);
      canvas.drawPath(
        path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xff83bf76),
      );
      canvas.drawOval(
        Rect.fromCenter(center: tip, width: 3, height: 5),
        paint
          ..style = PaintingStyle.fill
          ..color = const Color(0xffbade89),
      );
    }
    for (int i = 0; i < 11; i++) {
      final t = time.value * (.5 + i % 4 * .22) + i * 3.7;
      final p = Offset(
        (.045 + i * .091) * s.width + 7 * math.sin(t),
        s.height * (.23 + (i * 31 % 50) / 100) + 6 * math.cos(.72 * t),
      );
      final pulse = .5 + .5 * math.cos(t * 1.6);
      final glow = const Color(0xffe8ff80).withValues(alpha: .15 + .32 * pulse);
      canvas.drawCircle(
        p,
        10,
        paint
          ..shader = RadialGradient(colors: [glow, glow.withAlpha(0)])
              .createShader(Rect.fromCircle(center: p, radius: 10)),
      );
      canvas.drawCircle(
        p,
        1 + pulse,
        paint
          ..shader = null
          ..color = const Color(0xfffffbc0),
      );
    }
  }

  @override
  bool shouldRepaint(_Lights old) => old.time != time;
}
