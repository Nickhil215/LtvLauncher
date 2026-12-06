import 'package:flauncher/widgets/optional_provider.dart';
import 'dart:math' as math;

import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/providers/health_service.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

Color healthColor(HealthLevel l) => switch (l) {
      HealthLevel.ok => const Color(0xFF4ADE80),
      HealthLevel.warm => const Color(0xFFFBBF24),
      HealthLevel.hot => const Color(0xFFF87171),
    };

/// Small status-bar pill: a ring that fills with the CPU temperature, plus the number.
/// Select it to open the quick panel.
class HealthHud extends StatefulWidget {
  const HealthHud({super.key});

  @override
  State<HealthHud> createState() => _HealthHudState();
}

class _HealthHudState extends State<HealthHud> {
  HealthService? _service;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _service = context.maybeRead<HealthService>()?..watch();
  }

  @override
  void dispose() {
    _service?.unwatch();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = context.select<SettingsService, bool>((s) => s.experience(kExpHud, def: true));
    if (!enabled || _service == null) return const SizedBox.shrink();
    return Consumer<HealthService>(
      builder: (context, h, _) {
        if (!h.loaded) return const SizedBox.shrink();
        final color = healthColor(h.level);
        final label = h.tempC != null ? '${h.tempC!.round()}°' : '${(h.freeMb / 1024).toStringAsFixed(1)}G';
        return Padding(
          padding: const EdgeInsets.only(right: 12),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            focusColor: Colors.transparent,
            onFocusChange: (f) => setState(() => _focused = f),
            onTap: () => showDialog(context: context, builder: (_) => const QuickPanel()),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.3),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _focused ? Theme.of(context).colorScheme.primary : Colors.white.withOpacity(0.12),
                  width: _focused ? 2 : 1,
                ),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(18, 18),
                    painter: _RingPainter(((h.tempC ?? 40) / 100).clamp(0.0, 1.0), color),
                  ),
                ),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(fontSize: 16, color: Colors.white)),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color;
  _RingPainter(this.value, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.white.withOpacity(0.15);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect.deflate(2), 0, math.pi * 2, false, base);
    canvas.drawArc(rect.deflate(2), -math.pi / 2, math.pi * 2 * value, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}

/// Scene presets: a volume and, for Movie night, resuming the last app you used.
class Scene {
  final String name;
  final int volume;
  final bool resumeLastApp;
  const Scene(this.name, this.volume, {this.resumeLastApp = false});
}

const List<Scene> kScenes = [
  Scene('Movie night', 35, resumeLastApp: true),
  Scene('Quiet mode', 15),
];

class QuickPanel extends StatefulWidget {
  const QuickPanel({super.key});

  @override
  State<QuickPanel> createState() => _QuickPanelState();
}

class _QuickPanelState extends State<QuickPanel> {
  String _message = '';
  bool _busy = false;

  Future<void> _clean() async {
    setState(() {
      _busy = true;
      _message = 'Cleaning…';
    });
    final freed = await context.read<HealthService>().clean();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = freed > 0 ? 'Freed about $freed MB' : 'Already clean';
    });
  }

  Future<void> _scene(Scene scene) async {
    final channel = context.read<FLauncherChannel>();
    final apps = context.read<AppsService>();
    await channel.setMusicVolume(scene.volume);
    if (!mounted) return;
    if (scene.resumeLastApp) {
      final recent = apps.applications.where((a) => a.lastLaunchedAt != null && !a.hidden).toList()
        ..sort((a, b) => b.lastLaunchedAt!.compareTo(a.lastLaunchedAt!));
      if (recent.isNotEmpty) {
        Navigator.of(context).pop();
        await apps.launchApp(recent.first);
        return;
      }
    }
    setState(() => _message = '${scene.name}: volume ${scene.volume}%');
  }

  @override
  Widget build(BuildContext context) {
    final h = context.watch<HealthService>();
    final color = healthColor(h.level);
    final usedFrac = h.totalMb == 0 ? 0.0 : 1 - h.freeMb / h.totalMb;
    final style = Theme.of(context).textTheme.bodyMedium!;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Projector', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Text(h.tempC != null ? 'CPU ${h.tempC!.toStringAsFixed(0)} °C' : 'CPU temperature not available', style: style.copyWith(color: color)),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: usedFrac, minHeight: 6, color: color, backgroundColor: Colors.white12),
            ),
            const SizedBox(height: 6),
            Text('Memory: ${h.freeMb} MB free of ${h.totalMb} MB', style: style.copyWith(color: Colors.white70)),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.tonal(autofocus: true, onPressed: _busy ? null : _clean, child: const Text('Free memory')),
              for (final s in kScenes)
                FilledButton.tonal(onPressed: _busy ? null : () => _scene(s), child: Text(s.name)),
            ]),
            if (_message.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_message, style: style.copyWith(color: Colors.white70)),
            ],
          ]),
        ),
      ),
    );
  }
}
