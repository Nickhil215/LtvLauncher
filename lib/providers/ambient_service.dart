import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Picks the colour the home screen glows with while an app tile is focused.
///
/// Cheap by design: the icon is decoded once at 16x16, the result is cached per package,
/// and nothing runs unless the focus moves onto a tile that has not been seen yet.
class AmbientService extends ChangeNotifier {
  final Map<String, Color?> _cache = {};
  Color? _color;
  String? _current;

  Color? get color => _color;

  /// Called when a tile gains focus. [loadIcon] is only invoked for tiles not seen before.
  Future<void> focusApp(String packageName, Future<Uint8List> Function() loadIcon) async {
    _current = packageName;
    if (_cache.containsKey(packageName)) {
      _set(_cache[packageName]);
      return;
    }
    Color? c;
    try {
      c = await dominantColorOfImage(await loadIcon());
    } catch (_) {
      c = null;
    }
    _cache[packageName] = c;
    if (_current == packageName) _set(c);
  }

  /// Focus left the tiles (e.g. moved to the status bar): fade the glow out.
  void clear() {
    _current = null;
    _set(null);
  }

  void _set(Color? c) {
    if (c == _color) return;
    _color = c;
    notifyListeners();
  }

  static Future<Color?> dominantColorOfImage(Uint8List bytes) async {
    if (bytes.isEmpty) return null;
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 16, targetHeight: 16);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    codec.dispose();
    if (data == null) return null;
    return dominantColorFromRgba(data.buffer.asUint8List());
  }

  /// Weighted average of the colourful pixels. Near-white, near-black and grey pixels are
  /// ignored so a white tile with a red logo glows red, not grey. Null when nothing colourful.
  static Color? dominantColorFromRgba(Uint8List rgba) {
    double r = 0, g = 0, b = 0, weight = 0;
    for (int i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3] / 255.0;
      if (a < 0.5) continue;
      final pr = rgba[i], pg = rgba[i + 1], pb = rgba[i + 2];
      final mx = pr > pg ? (pr > pb ? pr : pb) : (pg > pb ? pg : pb);
      final mn = pr < pg ? (pr < pb ? pr : pb) : (pg < pb ? pg : pb);
      final sat = mx == 0 ? 0.0 : (mx - mn) / mx;
      if (sat < 0.25 || mx < 60) continue;
      final w = sat * a;
      r += pr * w;
      g += pg * w;
      b += pb * w;
      weight += w;
    }
    if (weight < 0.5) return null;
    final hsl = HSLColor.fromColor(Color.fromARGB(255, (r / weight).round(), (g / weight).round(), (b / weight).round()));
    return hsl.withSaturation(hsl.saturation.clamp(0.55, 1.0)).withLightness(hsl.lightness.clamp(0.4, 0.6)).toColor();
  }
}
