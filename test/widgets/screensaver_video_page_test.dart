import 'package:flauncher/widgets/settings/screensaver_video_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('me.efesser.flauncher/method');
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'videoSsGetState') {
        return <String, Object?>{
          'choice': '',
          'shuffle': false,
          'fit': 'fill',
          'fade': true,
          'dim': 0,
          'useInClock': false,
          'videos': <Map<String, Object?>>[
            {'name': 'spiderman.mp4', 'size': 12493011, 'removable': true},
            {'name': 'thunderstorm.mp4', 'size': 6735436, 'removable': false},
          ],
        };
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ScreensaverVideoPage())));
    await tester.pumpAndSettle();
  }

  testWidgets('lists the videos and only offers removal for the launcher\'s own copies', (tester) async {
    await pumpPage(tester);

    expect(find.text('spiderman.mp4'), findsOneWidget);
    expect(find.text('thunderstorm.mp4'), findsOneWidget);
    expect(find.text('Remove spiderman.mp4'), findsOneWidget);
    expect(find.text('Remove thunderstorm.mp4'), findsNothing);
  });

  testWidgets('the clock replacement switch flips when pressed and saves the option', (tester) async {
    await pumpPage(tester);

    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);

    await tester.tap(find.text('Play videos instead of the clock'));
    await tester.pump();

    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
    final saved = calls.where((c) => c.method == 'videoSsSet').toList();
    expect(saved.single.arguments, {'key': 'use_in_clock', 'value': true});
  });

  testWidgets('choosing a video saves it as the one to loop', (tester) async {
    await pumpPage(tester);

    await tester.ensureVisible(find.text('spiderman.mp4'));
    await tester.tap(find.text('spiderman.mp4'));
    await tester.pump();

    final saved = calls.where((c) => c.method == 'videoSsSet').toList();
    expect(saved, hasLength(1));
    expect(saved.single.arguments, {'key': 'choice', 'value': 'spiderman.mp4'});
  });
}
