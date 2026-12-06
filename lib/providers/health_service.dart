import 'dart:async';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flutter/widgets.dart';

enum HealthLevel { ok, warm, hot }

HealthLevel healthLevel(double? tempC, int freeMb) {
  if ((tempC != null && tempC >= 80) || freeMb < 80) return HealthLevel.hot;
  if ((tempC != null && tempC >= 70) || freeMb < 150) return HealthLevel.warm;
  return HealthLevel.ok;
}

/// Live temperature and free RAM for the status-bar ring.
///
/// Polls every [interval] only while someone is watching (the ring is on screen) and the
/// launcher is in the foreground, so it costs nothing while a video app is open.
class HealthService extends ChangeNotifier with WidgetsBindingObserver {
  final FLauncherChannel _channel;
  final Duration interval;
  Timer? _timer;
  int _watchers = 0;
  bool _foreground = true;
  double? tempC;
  int freeMb = 0;
  int totalMb = 0;
  bool loaded = false;

  HealthService(this._channel, {this.interval = const Duration(seconds: 8)}) {
    WidgetsBinding.instance.addObserver(this);
  }

  HealthLevel get level => healthLevel(tempC, freeMb);

  void watch() {
    _watchers++;
    _update();
  }

  void unwatch() {
    if (_watchers > 0) _watchers--;
    _update();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _update();
  }

  void _update() {
    final shouldRun = _watchers > 0 && _foreground;
    if (shouldRun && _timer == null) {
      refresh();
      _timer = Timer.periodic(interval, (_) => refresh());
    } else if (!shouldRun && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  Future<void> refresh() async {
    final m = await _channel.getSystemHealth();
    if (m == null) return;
    final t = (m['tempC'] as num?)?.toDouble();
    final f = (m['freeMb'] as num?)?.toInt() ?? 0;
    final total = (m['totalMb'] as num?)?.toInt() ?? 0;
    final newTemp = (t == null || t < 0) ? null : t;
    // Repaint only when the shown values actually change.
    if (loaded && newTemp?.round() == tempC?.round() && (f - freeMb).abs() < 20) return;
    tempC = newTemp;
    freeMb = f;
    totalMb = total;
    loaded = true;
    notifyListeners();
  }

  /// Frees cached background apps. Returns roughly how many MB came back.
  Future<int> clean() async {
    final freed = await _channel.cleanMemory();
    await refresh();
    return freed;
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
