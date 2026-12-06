import 'package:flauncher/widgets/optional_provider.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flauncher/providers/health_service.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Slow drifting light particles behind the home screen. Off by default.
///
/// Built to stay cheap: 18 dots, 10 frames per second, no blur filters, and it stops
/// completely when the launcher is in the background or the projector is running hot.
class LiveBackdrop extends StatelessWidget {
  const LiveBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final enabled = context.select<SettingsService, bool>((s) => s.experience(kExpLive, def: false));
    if (!enabled) return const SizedBox.shrink();
    return const IgnorePointer(child: RepaintBoundary(child: _Particles()));
  }
}

class _Particles extends StatefulWidget {
  const _Particles();

  @override
  State<_Particles> createState() => _ParticlesState();
}

class _ParticlesState extends State<_Particles> with WidgetsBindingObserver {
  static const int _count = 18;
  static const Duration _frame = Duration(milliseconds: 100);
  final ValueNotifier<double> _t = ValueNotifier(0);
  late final List<_Dot> _dots;
  Timer? _timer;
  bool _foreground = true;
  HealthService? _health;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random(7);
    _dots = List.generate(_count, (_) => _Dot(rnd));
    WidgetsBinding.instance.addObserver(this);
    _health = context.maybeRead<HealthService>();
    _health?.watch(); // so the temperature is known while this runs
    _health?.addListener(_sync);
    _sync();
  }

  void _sync() {
    final run = _foreground && (_health?.tempC ?? 0) < 78;
    if (run && _timer == null) {
      _timer = Timer.periodic(_frame, (_) => _t.value += 0.1);
    } else if (!run && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _health?.removeListener(_sync);
    _health?.unwatch();
    WidgetsBinding.instance.removeObserver(this);
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return CustomPaint(size: Size.infinite, painter: _ParticlePainter(_t, _dots, accent));
  }
}

class _Dot {
  final double x, y, speed, radius, phase;
  _Dot(math.Random r)
      : x = r.nextDouble(),
        y = r.nextDouble(),
        speed = 0.004 + r.nextDouble() * 0.012,
        radius = 1.5 + r.nextDouble() * 3.5,
        phase = r.nextDouble() * math.pi * 2;
}

class _ParticlePainter extends CustomPainter {
  final ValueNotifier<double> t;
  final List<_Dot> dots;
  final Color color;
  final Paint _paint = Paint();

  _ParticlePainter(this.t, this.dots, this.color) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    for (final d in dots) {
      final px = ((d.x + math.sin(t.value * d.speed * 3 + d.phase) * 0.04) % 1.0) * size.width;
      final py = ((d.y - t.value * d.speed * 0.05) % 1.0) * size.height;
      final twinkle = 0.35 + 0.35 * math.sin(t.value * 0.6 + d.phase);
      _paint.color = color.withOpacity(0.18 + 0.25 * twinkle);
      canvas.drawCircle(Offset(px, py), d.radius, _paint);
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter old) => old.color != color;
}
