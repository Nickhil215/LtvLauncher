import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/widgets/rounded_switch_list_tile.dart';
import 'package:flauncher/widgets/settings/focusable_settings_tile.dart';
import 'package:flauncher/widgets/settings/usage_insights_page.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class ExperienceSettingsPage extends StatelessWidget {
  static const String routeName = "experience_settings_panel";

  const ExperienceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsService>();
    final body = Theme.of(context).textTheme.bodyMedium;

    Widget flag(String key, bool def, String title, IconData icon, {bool autofocus = false}) => RoundedSwitchListTile(
          autofocus: autofocus,
          value: s.experience(key, def: def),
          onChanged: (v) => s.setExperience(key, v),
          title: Text(title, style: body),
          secondary: Icon(icon),
        );

    return Column(
      children: [
        Text('Experience', style: Theme.of(context).textTheme.titleLarge),
        const Divider(),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                flag(kExpAmbient, true, 'Ambient glow (tile colour)', Icons.blur_on, autofocus: true),
                flag(kExpHud, true, 'Temperature ring and quick panel', Icons.thermostat),
                flag(kExpLive, false, 'Animated background (uses more CPU)', Icons.auto_awesome),
                flag(kExpSmartSaver, true, 'Smart screensaver (up next, night dimming)', Icons.nightlight_outlined),
                flag(kExpSmartOrder, true, 'Order Continue row by time of day', Icons.schedule),
                FocusableSettingsTile(
                  leading: const Icon(Icons.insights),
                  title: Text('Usage insights', style: body),
                  onPressed: () => Navigator.of(context).pushNamed(UsageInsightsPage.routeName),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
