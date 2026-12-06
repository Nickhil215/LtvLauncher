import 'package:flauncher/widgets/optional_provider.dart';
import 'package:flauncher/providers/ambient_service.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// A soft glow behind the tiles, tinted with the colour of the focused app.
/// One gradient, repainted only while the colour fades (about half a second per move).
class AmbientGlow extends StatelessWidget {
  const AmbientGlow({super.key});

  @override
  Widget build(BuildContext context) {
    final enabled = context.select<SettingsService, bool>((s) => s.experience(kExpAmbient, def: true));
    if (!enabled || context.maybeRead<AmbientService>() == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: Selector<AmbientService, Color?>(
          selector: (_, a) => a.color,
          builder: (_, color, __) => TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: color ?? Colors.transparent),
            duration: const Duration(milliseconds: 500),
            builder: (_, c, __) {
              if (c == null || c.alpha == 0) return const SizedBox.expand();
              return SizedBox.expand(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.3, 0.2),
                      radius: 1.15,
                      colors: [c.withOpacity(0.32), c.withOpacity(0.10), Colors.transparent],
                      stops: const [0.0, 0.5, 1.0],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
