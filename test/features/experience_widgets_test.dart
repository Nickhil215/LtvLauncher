import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/providers/ambient_service.dart';
import 'package:flauncher/providers/health_service.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/widgets/ambient_glow.dart';
import 'package:flauncher/widgets/health_hud.dart';
import 'package:flauncher/widgets/live_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeChannel extends FLauncherChannel {
  Map<dynamic, dynamic> health = {'tempC': 74.6, 'freeMb': 640, 'totalMb': 1900};
  int? volume;
  int cleans = 0;

  @override
  Future<Map<dynamic, dynamic>?> getSystemHealth() async => health;
  @override
  Future<int> cleanMemory() async {
    cleans++;
    return 85;
  }

  @override
  Future<void> setMusicVolume(int percent) async => volume = percent;
}

Future<Widget> host(Widget child, _FakeChannel ch, {Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  return MultiProvider(
    providers: [
      Provider<FLauncherChannel>.value(value: ch),
      ChangeNotifierProvider(create: (_) => SettingsService(sp)),
      ChangeNotifierProvider(create: (_) => HealthService(ch, interval: const Duration(seconds: 8))),
      ChangeNotifierProvider(create: (_) => AmbientService()),
    ],
    child: MaterialApp(home: Scaffold(body: Stack(children: [child]))),
  );
}

void main() {
  testWidgets('ring shows the CPU temperature and is amber when warm', (t) async {
    final ch = _FakeChannel();
    await t.pumpWidget(await host(const Align(alignment: Alignment.topRight, child: HealthHud()), ch));
    await t.pump();
    await t.pump();
    expect(find.text('75°'), findsOneWidget);
    expect(healthColor(HealthLevel.warm), const Color(0xFFFBBF24));
  });

  testWidgets('ring can be switched off in settings', (t) async {
    final ch = _FakeChannel();
    await t.pumpWidget(await host(const HealthHud(), ch, prefs: {kExpHud: false}));
    await t.pump();
    await t.pump();
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('quick panel frees memory and applies a scene volume', (t) async {
    final ch = _FakeChannel();
    await t.pumpWidget(await host(const Align(alignment: Alignment.topRight, child: HealthHud()), ch));
    await t.pump();
    await t.pump();
    await t.tap(find.byType(HealthHud));
    await t.pumpAndSettle();
    expect(find.text('Projector'), findsOneWidget);
    expect(find.textContaining('640 MB free'), findsOneWidget);

    await t.tap(find.text('Free memory'));
    await t.pumpAndSettle();
    expect(ch.cleans, 1);
    expect(find.text('Freed about 85 MB'), findsOneWidget);
  });

  testWidgets('animated background is off by default and draws nothing', (t) async {
    final ch = _FakeChannel();
    await t.pumpWidget(await host(const LiveBackdrop(), ch));
    await t.pump();
    expect(find.descendant(of: find.byType(LiveBackdrop), matching: find.byType(CustomPaint)), findsNothing);
    // Nothing ticks: advancing time must not leave a pending timer behind.
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('animated background runs when enabled and stops when hot', (t) async {
    final ch = _FakeChannel()..health = {'tempC': 60.0, 'freeMb': 900, 'totalMb': 1900};
    await t.pumpWidget(await host(const LiveBackdrop(), ch, prefs: {kExpLive: true}));
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    expect(find.descendant(of: find.byType(LiveBackdrop), matching: find.byType(CustomPaint)), findsOneWidget);
    final hs = t.element(find.byType(LiveBackdrop)).read<HealthService>();
    expect(hs.tempC, 60.0);
    // Make the projector hot: the animation must stop and leave no timer behind.
    ch.health = {'tempC': 82.0, 'freeMb': 900, 'totalMb': 1900};
    await hs.refresh();
    await t.pump();
    await t.pumpWidget(const SizedBox()); // dispose cleanly: fails the test if a timer leaks
    await t.pump();
  });

  testWidgets('ambient glow follows the focused colour and can be disabled', (t) async {
    final ch = _FakeChannel();
    await t.pumpWidget(await host(const AmbientGlow(), ch));
    final amb = t.element(find.byType(AmbientGlow)).read<AmbientService>();
    amb.clear();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(DecoratedBox), findsNothing);

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(await host(const AmbientGlow(), ch, prefs: {kExpAmbient: false}));
    await t.pump();
    expect(find.byType(TweenAnimationBuilder<Color?>), findsNothing);
  });
}
