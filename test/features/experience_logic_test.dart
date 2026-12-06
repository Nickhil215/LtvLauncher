import 'dart:typed_data';

import 'package:flauncher/models/watch_next_program.dart';
import 'package:flauncher/models/watch_next_ranking.dart';
import 'package:flauncher/providers/ambient_service.dart';
import 'package:flauncher/providers/health_service.dart';
import 'package:flauncher/widgets/launcher_alternative_view.dart';
import 'package:flutter_test/flutter_test.dart';

WatchNextProgram prog(int id, {int minutes = 0, int t = 0}) => WatchNextProgram(
      id: id,
      packageName: 'p$id',
      title: 't$id',
      description: '',
      watchNextType: 0,
      lastEngagementTime: t,
      playbackPosition: 0,
      duration: minutes * 60000,
      intentUri: '',
      posterArtUri: '',
    );

Uint8List rgba(List<List<int>> px) => Uint8List.fromList([for (final p in px) ...p]);

void main() {
  group('dominantColorFromRgba', () {
    test('a red logo on white glows red, not grey', () {
      final px = <List<int>>[
        for (var i = 0; i < 200; i++) [255, 255, 255, 255],
        for (var i = 0; i < 40; i++) [220, 20, 30, 255],
      ];
      final c = AmbientService.dominantColorFromRgba(rgba(px))!;
      expect(c.red, greaterThan(c.green + 60));
      expect(c.red, greaterThan(c.blue + 60));
    });

    test('grey, black and transparent pixels give no colour', () {
      final px = <List<int>>[
        for (var i = 0; i < 100; i++) [128, 128, 128, 255],
        for (var i = 0; i < 100; i++) [0, 0, 0, 255],
        for (var i = 0; i < 100; i++) [255, 0, 0, 0],
      ];
      expect(AmbientService.dominantColorFromRgba(rgba(px)), isNull);
    });

    test('empty input is safe', () {
      expect(AmbientService.dominantColorFromRgba(Uint8List(0)), isNull);
    });
  });

  group('AmbientService', () {
    test('caches per package and only loads an icon once', () async {
      final a = AmbientService();
      var loads = 0;
      Future<Uint8List> loader() async {
        loads++;
        return Uint8List(0); // undecodable -> null colour, still cached
      }

      await a.focusApp('x', loader);
      await a.focusApp('x', loader);
      expect(loads, 1);
      expect(a.color, isNull);
    });

    test('clear() resets the colour', () async {
      final a = AmbientService();
      await a.focusApp('y', () async => Uint8List(0));
      a.clear();
      expect(a.color, isNull);
    });
  });

  group('healthLevel', () {
    test('thresholds', () {
      expect(healthLevel(60, 500), HealthLevel.ok);
      expect(healthLevel(74.6, 500), HealthLevel.warm);
      expect(healthLevel(81, 500), HealthLevel.hot);
      expect(healthLevel(null, 120), HealthLevel.warm);
      expect(healthLevel(null, 50), HealthLevel.hot);
      expect(healthLevel(null, 900), HealthLevel.ok);
    });
  });

  group('rankForTimeOfDay', () {
    final film = prog(1, minutes: 120, t: 5);
    final episode = prog(2, minutes: 30, t: 4);
    final recentApp = prog(3, t: 3);
    final all = [episode, film, recentApp]; // newest-first as given by the row

    test('evening puts films first, keeps apps ahead of episodes', () {
      final r = rankForTimeOfDay(all, DateTime(2026, 12, 6, 21));
      expect(r.map((p) => p.id), [1, 3, 2]);
    });

    test('morning puts short episodes first', () {
      final r = rankForTimeOfDay(all, DateTime(2026, 12, 6, 8));
      expect(r.map((p) => p.id), [2, 3, 1]);
    });

    test('afternoon leaves the order alone', () {
      final r = rankForTimeOfDay(all, DateTime(2026, 12, 6, 15));
      expect(r.map((p) => p.id), [2, 1, 3]);
    });

    test('never drops or duplicates entries', () {
      for (var h = 0; h < 24; h++) {
        final r = rankForTimeOfDay(all, DateTime(2026, 12, 6, h));
        expect(r.map((p) => p.id).toSet(), {1, 2, 3});
        expect(r.length, 3);
      }
    });
  });

  group('nightDim', () {
    test('dark at night, none in the day', () {
      expect(nightDim(DateTime(2026, 1, 1, 2)), 0.55);
      expect(nightDim(DateTime(2026, 1, 1, 23, 30)), 0.55);
      expect(nightDim(DateTime(2026, 1, 1, 21, 30)), 0.25);
      expect(nightDim(DateTime(2026, 1, 1, 12)), 0.0);
    });
  });
}
