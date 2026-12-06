import 'package:fake_async/fake_async.dart';
import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/providers/health_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeChannel extends FLauncherChannel {
  int calls = 0;
  int cleans = 0;
  Map<dynamic, dynamic> next = {'tempC': 61.2, 'freeMb': 900, 'totalMb': 1900};

  @override
  Future<Map<dynamic, dynamic>?> getSystemHealth() async {
    calls++;
    return next;
  }

  @override
  Future<int> cleanMemory() async {
    cleans++;
    return 120;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('does not poll when nobody is watching', () {
    fakeAsync((async) {
      final ch = _FakeChannel();
      final s = HealthService(ch, interval: const Duration(seconds: 8));
      async.elapse(const Duration(minutes: 2));
      expect(ch.calls, 0);
      s.dispose();
    });
  });

  test('polls on an interval while watched and stops afterwards', () {
    fakeAsync((async) {
      final ch = _FakeChannel();
      final s = HealthService(ch, interval: const Duration(seconds: 8));
      s.watch();
      async.elapse(const Duration(seconds: 1));
      expect(ch.calls, 1); // immediate first read
      async.elapse(const Duration(seconds: 17));
      expect(ch.calls, 3);
      s.unwatch();
      async.elapse(const Duration(minutes: 1));
      expect(ch.calls, 3);
      expect(s.tempC, closeTo(61.2, 0.01));
      expect(s.level, HealthLevel.ok);
      s.dispose();
    });
  });

  test('pauses in the background and resumes in the foreground', () {
    fakeAsync((async) {
      final ch = _FakeChannel();
      final s = HealthService(ch, interval: const Duration(seconds: 8));
      s.watch();
      async.elapse(const Duration(seconds: 1));
      final before = ch.calls;
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      async.elapse(const Duration(minutes: 1));
      expect(ch.calls, before);
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.elapse(const Duration(seconds: 1));
      expect(ch.calls, before + 1);
      s.dispose();
    });
  });

  test('only notifies when the shown values change', () {
    fakeAsync((async) {
      final ch = _FakeChannel();
      final s = HealthService(ch);
      var notified = 0;
      s.addListener(() => notified++);
      s.refresh();
      async.flushMicrotasks();
      s.refresh();
      async.flushMicrotasks();
      expect(notified, 1);
      ch.next = {'tempC': 78.0, 'freeMb': 900, 'totalMb': 1900};
      s.refresh();
      async.flushMicrotasks();
      expect(notified, 2);
      expect(s.level, HealthLevel.warm);
      s.dispose();
    });
  });

  test('unreadable temperature falls back to memory only', () {
    fakeAsync((async) {
      final ch = _FakeChannel()..next = {'tempC': -1.0, 'freeMb': 120, 'totalMb': 1900};
      final s = HealthService(ch);
      s.refresh();
      async.flushMicrotasks();
      expect(s.tempC, isNull);
      expect(s.level, HealthLevel.warm);
      s.dispose();
    });
  });

  test('clean() returns the freed amount and refreshes', () async {
    final ch = _FakeChannel();
    final s = HealthService(ch);
    expect(await s.clean(), 120);
    expect(ch.cleans, 1);
    expect(ch.calls, 1);
    s.dispose();
  });
}
