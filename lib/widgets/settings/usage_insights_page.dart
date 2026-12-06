import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'focusable_settings_tile.dart';

/// Minutes per app over the last 7 days, drawn as plain bars (no chart library).
class UsageInsightsPage extends StatefulWidget {
  static const String routeName = "usage_insights_panel";

  const UsageInsightsPage({super.key});

  @override
  State<UsageInsightsPage> createState() => _UsageInsightsPageState();
}

class _UsageInsightsPageState extends State<UsageInsightsPage> {
  late Future<List<Map<dynamic, dynamic>>> _stats;
  bool _allowed = true;

  @override
  void initState() {
    super.initState();
    final channel = context.read<FLauncherChannel>();
    _stats = _load(channel);
  }

  Future<List<Map<dynamic, dynamic>>> _load(FLauncherChannel channel) async {
    _allowed = await channel.checkUsageStatsPermission();
    if (!_allowed) return <Map<dynamic, dynamic>>[];
    return channel.getUsageStats(7);
  }

  static String fmt(int minutes) => minutes >= 60 ? '${minutes ~/ 60} h ${minutes % 60} min' : '$minutes min';

  @override
  Widget build(BuildContext context) {
    final apps = context.read<AppsService>();
    final body = Theme.of(context).textTheme.bodyMedium!;
    return Column(
      children: [
        Text('Usage insights · last 7 days', style: Theme.of(context).textTheme.titleLarge),
        const Divider(),
        Expanded(
          child: FutureBuilder<List<Map<dynamic, dynamic>>>(
            future: _stats,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = snap.data ?? [];
              if (!_allowed) {
                return Column(children: [
                  const SizedBox(height: 12),
                  Text('Usage access is off, so there is nothing to show yet.', style: body),
                  const SizedBox(height: 12),
                  FocusableSettingsTile(
                    autofocus: true,
                    leading: const Icon(Icons.lock_open),
                    title: Text('Allow usage access', style: body),
                    onPressed: () => context.read<FLauncherChannel>().requestUsageStatsPermission(),
                  ),
                ]);
              }
              if (rows.isEmpty) {
                return Center(child: Text('No usage recorded yet.', style: body));
              }
              final maxMin = rows.map((r) => (r['minutes'] as num).toInt()).reduce((a, b) => a > b ? a : b);
              final total = rows.fold<int>(0, (a, r) => a + (r['minutes'] as num).toInt());
              return ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('Total ${fmt(total)}', style: body.copyWith(color: Colors.white70)),
                  ),
                  for (final r in rows)
                    _bar(context, apps.getApp(r['package'] as String)?.name ?? r['package'] as String,
                        (r['minutes'] as num).toInt(), maxMin),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _bar(BuildContext context, String name, int minutes, int maxMin) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          Text(fmt(minutes), style: const TextStyle(color: Colors.white70)),
        ]),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: maxMin == 0 ? 0 : minutes / maxMin,
            minHeight: 6,
            color: accent,
            backgroundColor: Colors.white12,
          ),
        ),
      ]),
    );
  }
}
