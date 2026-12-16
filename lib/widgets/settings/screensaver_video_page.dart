/*
 * FLauncher
 * Copyright (C) 2024 LeanBitLab
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../rounded_switch_list_tile.dart';
import 'focusable_settings_tile.dart';

/// Settings for the video screensaver. The options are stored natively (see
/// VideoPlayerController.java) because the screensaver runs outside the Flutter engine.
class ScreensaverVideoPage extends StatefulWidget {
  static const String routeName = "screensaver_video_panel";

  const ScreensaverVideoPage({super.key});

  @override
  State<ScreensaverVideoPage> createState() => _ScreensaverVideoPageState();
}

class _ScreensaverVideoPageState extends State<ScreensaverVideoPage> {
  static const MethodChannel _channel = MethodChannel('me.efesser.flauncher/method');
  static const List<int> _dimSteps = [0, 20, 40, 60, 80];

  Map<String, dynamic>? _state;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Map<String, dynamic>? state = await _channel.invokeMapMethod<String, dynamic>('videoSsGetState');
      if (!mounted) return;
      setState(() => _state = state ?? <String, dynamic>{});
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _state ??= <String, dynamic>{};
        _message = 'Could not load settings: ${e.message ?? e.code}';
      });
    }
  }

  Future<void> _set(String key, Object value) async {
    // The native option is "use_in_clock"; the state map returned by the platform calls it "useInClock".
    final String stateKey = key == 'use_in_clock' ? 'useInClock' : key;
    setState(() => _state = {...?_state, stateKey: value});
    try {
      await _channel.invokeMethod<void>('videoSsSet', {'key': key, 'value': value});
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _message = 'Could not save: ${e.message ?? e.code}');
      await _load();
    }
  }

  /// Runs a slow native job while showing [working]; reloads the video list afterwards.
  Future<void> _run(String working, Future<void> Function() job, {String done = 'Done'}) async {
    setState(() {
      _busy = true;
      _message = working;
    });
    String result;
    try {
      await job();
      result = done;
    } on PlatformException catch (e) {
      result = 'Failed: ${e.message ?? e.code}';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = result;
    });
    await _load();
  }

  Future<void> _addFromDevice() async {
    bool allowed = await _channel.invokeMethod<bool>('videoSsHasStoragePermission') ?? false;
    if (!allowed) {
      allowed = await _channel.invokeMethod<bool>('videoSsRequestStoragePermission') ?? false;
    }
    if (!mounted) return;
    if (!allowed) {
      setState(() => _message = 'Storage permission is needed to browse videos on this device.');
      return;
    }

    final List<Map<dynamic, dynamic>> videos =
        await _channel.invokeListMethod<Map<dynamic, dynamic>>('videoSsListDeviceVideos') ?? <Map<dynamic, dynamic>>[];
    if (!mounted) return;
    if (videos.isEmpty) {
      setState(() => _message = 'No videos were found on this device.');
      return;
    }

    final Map<dynamic, dynamic>? picked = await showDialog<Map<dynamic, dynamic>>(
      context: context,
      builder: (_) => _DeviceVideoDialog(videos: videos),
    );
    if (picked == null) return;
    await _run(
      'Copying ${picked['name']}...',
      () => _channel.invokeMethod<String>('videoSsImport', {'id': picked['id']}),
      done: 'Added ${picked['name']}',
    );
  }

  Future<void> _downloadFromLink() async {
    final TextEditingController controller = TextEditingController();
    final String? url = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Download a video'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(hintText: 'https://example.com/video.mp4'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Download'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (url == null || url.isEmpty) return;
    await _run(
      'Downloading...',
      () => _channel.invokeMethod<String>('videoSsDownload', {'url': url}),
      done: 'Download finished',
    );
  }

  Future<void> _remove(String name) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove video?'),
        content: Text('$name will be deleted from the launcher.'),
        actions: [
          TextButton(autofocus: true, onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(
      'Removing...',
      () => _channel.invokeMethod<bool>('videoSsDelete', {'name': name}),
      done: 'Removed $name',
    );
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final Map<String, dynamic>? state = _state;

    return Column(
      children: [
        Text('Video Screensaver', style: text.titleLarge),
        const Divider(),
        if (_busy) const LinearProgressIndicator(),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(_message!, style: text.bodySmall),
          ),
        Expanded(
          child: state == null
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(child: _buildOptions(context, state)),
        ),
      ],
    );
  }

  Widget _buildOptions(BuildContext context, Map<String, dynamic> state) {
    final TextTheme text = Theme.of(context).textTheme;
    final String choice = (state['choice'] as String?) ?? '';
    final bool shuffle = (state['shuffle'] as bool?) ?? false;
    final bool fade = (state['fade'] as bool?) ?? true;
    final bool useInClock = (state['useInClock'] as bool?) ?? false;
    final String fit = (state['fit'] as String?) ?? 'fill';
    final int dim = (state['dim'] as int?) ?? 0;
    final List<Map<String, dynamic>> videos = ((state['videos'] as List<dynamic>?) ?? <dynamic>[])
        .map((dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>))
        .toList();

    return Column(
      children: [
        RoundedSwitchListTile(
          autofocus: true,
          value: useInClock,
          onChanged: (value) => _set('use_in_clock', value),
          title: Text('Play videos instead of the clock', style: text.bodyMedium),
          secondary: const Icon(Icons.movie_outlined),
        ),
        _heading(context, 'What to play'),
        _choiceTile(
          context,
          title: 'All videos (playlist)',
          selected: choice.isEmpty || !videos.any((v) => v['name'] == choice),
          onPressed: () => _set('choice', ''),
        ),
        for (final Map<String, dynamic> video in videos)
          _choiceTile(
            context,
            title: video['name'] as String,
            subtitle: 'Loops forever · ${_formatSize(video['size'])}',
            selected: video['name'] == choice,
            onPressed: () => _set('choice', video['name'] as String),
          ),
        if (videos.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('No videos yet. Add some below.', style: text.bodySmall),
          ),
        _heading(context, 'Playback'),
        RoundedSwitchListTile(
          value: shuffle,
          onChanged: (value) => _set('shuffle', value),
          title: Text('Shuffle', style: text.bodyMedium),
          secondary: const Icon(Icons.shuffle),
        ),
        RoundedSwitchListTile(
          value: fade,
          onChanged: (value) => _set('fade', value),
          title: Text('Fade between videos', style: text.bodyMedium),
          secondary: const Icon(Icons.blur_on),
        ),
        FocusableSettingsTile(
          leading: const Icon(Icons.aspect_ratio),
          title: Text(
            fit == 'fit' ? 'Picture: fit (black bars)' : 'Picture: fill screen (crops edges)',
            style: text.bodyMedium,
          ),
          onPressed: () => _set('fit', fit == 'fit' ? 'fill' : 'fit'),
        ),
        FocusableSettingsTile(
          leading: const Icon(Icons.brightness_low),
          title: Text('Dim picture: $dim% (saves the screen)', style: text.bodyMedium),
          onPressed: () => _set('dim', _nextDim(dim)),
        ),
        _heading(context, 'Add videos'),
        FocusableSettingsTile(
          leading: const Icon(Icons.video_library_outlined),
          title: Text('Add from this device', style: text.bodyMedium),
          onPressed: _busy ? null : _addFromDevice,
        ),
        FocusableSettingsTile(
          leading: const Icon(Icons.download),
          title: Text('Download from a link', style: text.bodyMedium),
          onPressed: _busy ? null : _downloadFromLink,
        ),
        for (final Map<String, dynamic> video in videos)
          if (video['removable'] == true)
            FocusableSettingsTile(
              leading: const Icon(Icons.delete_outline),
              title: Text('Remove ${video['name']}', style: text.bodyMedium),
              onPressed: _busy ? null : () => _remove(video['name'] as String),
            ),
      ],
    );
  }

  int _nextDim(int current) {
    for (final int step in _dimSteps) {
      if (step > current) return step;
    }
    return _dimSteps.first;
  }

  Widget _heading(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          label,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Colors.white54),
        ),
      ),
    );
  }

  Widget _choiceTile(
    BuildContext context, {
    required String title,
    String? subtitle,
    required bool selected,
    required VoidCallback onPressed,
  }) {
    final TextTheme text = Theme.of(context).textTheme;
    return FocusableSettingsTile(
      leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.bodyMedium?.copyWith(fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
          if (subtitle != null) Text(subtitle, style: text.bodySmall?.copyWith(color: Colors.white54)),
        ],
      ),
      onPressed: onPressed,
    );
  }

  static String _formatSize(Object? bytes) {
    final int size = bytes is num ? bytes.toInt() : 0;
    if (size >= 1024 * 1024) return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(size / 1024).round()} KB';
  }
}

class _DeviceVideoDialog extends StatelessWidget {
  final List<Map<dynamic, dynamic>> videos;

  const _DeviceVideoDialog({required this.videos});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Choose a video to add'),
      content: SizedBox(
        width: 520,
        height: 360,
        child: ListView.builder(
          itemCount: videos.length,
          itemBuilder: (context, index) {
            final Map<dynamic, dynamic> video = videos[index];
            final int seconds = ((video['durationMs'] as num?) ?? 0) ~/ 1000;
            return ListTile(
              autofocus: index == 0,
              title: Text('${video['name']}', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                '${_ScreensaverVideoPageState._formatSize(video['size'])} · ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
              ),
              onTap: () => Navigator.of(context).pop(video),
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      ],
    );
  }
}
