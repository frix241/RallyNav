import 'package:material_ui/material_ui.dart';

import '../nav/copilot.dart';

import '../garage/garage.dart';
import '../l10n/app_localizations.dart';
import '../nav/session.dart';
import '../trips/history.dart';
import 'preferences.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.prefs,
    required this.session,
    this.onOffline,
  });
  final VoidCallback? onOffline;
  final Preferences prefs;
  final NavigationSession session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([prefs, session]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _Section(l10n.mapAndGarage),
              ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: Text(l10n.mapTheme),
                trailing: DropdownButton<RallyTheme>(
                  value: prefs.theme,
                  items: [
                    for (final e in RallyTheme.values)
                      DropdownMenuItem(
                        value: e,
                        child: Text(switch (e) {
                          RallyTheme.system => l10n.systemTheme,
                          RallyTheme.dark => l10n.darkTheme,
                          RallyTheme.light => l10n.lightTheme,
                          RallyTheme.manga => l10n.mangaTheme,
                        }),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) prefs.set('theme', v.name);
                  },
                ),
              ),
              SwitchListTile(
                title: Text(l10n.buildings),
                subtitle: Text(l10n.buildingsHint),
                value: prefs.buildings,
                onChanged: (v) => prefs.set('buildings', v),
              ),
              ListTile(
                leading: const Icon(Icons.directions_car_outlined),
                title: Text(l10n.garage),
                subtitle: Text(l10n.vehicleHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => GarageScreen(prefs: prefs),
                  ),
                ),
              ),
              if (onOffline != null)
                ListTile(
                  leading: const Icon(Icons.download_for_offline_outlined),
                  title: Text(l10n.offlineMaps),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onOffline,
                ),
              SwitchListTile(
                title: Text(l10n.keepScreenOn),
                subtitle: Text(l10n.whileNavigating),
                value: prefs.value('keepScreen', true),
                onChanged: (value) => prefs.set('keepScreen', value),
              ),
              ListTile(
                leading: const Icon(Icons.history),
                title: Text(l10n.trips),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => TripHistory(store: session.tripStore),
                  ),
                ),
              ),
              const Divider(indent: 16, endIndent: 16),
              _Section(l10n.copilot),
              SwitchListTile(
                title: Text(l10n.copilotVoice),
                value: session.voiceEnabled,
                onChanged: (_) async {
                  await session.toggleVoice();
                  await prefs.set('voice', session.voiceEnabled);
                },
              ),
              SwitchListTile(
                title: Text(l10n.voiceCommands),
                subtitle: Text(l10n.voiceCommandsHint),
                value: prefs.value('voiceCommands', false),
                onChanged: (value) => prefs.set('voiceCommands', value),
              ),
              ListTile(
                title: Text(l10n.narrationStyle),
                subtitle: Text(l10n.narrationHint),
                trailing: DropdownButton<String>(
                  value: prefs.value('voiceStyle', 'DIRT'),
                  items: [
                    DropdownMenuItem(
                      value: 'DIRT',
                      child: Text(l10n.rallyStyle),
                    ),
                    DropdownMenuItem(
                      value: 'SHORT',
                      child: Text(l10n.shortStyle),
                    ),
                    DropdownMenuItem(
                      value: 'DETAILED',
                      child: Text(l10n.detailedStyle),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) prefs.set('voiceStyle', value);
                  },
                ),
              ),
              SwitchListTile(
                title: Text(l10n.duckMusic),
                value: prefs.value('duckMusic', true),
                onChanged: (value) => prefs.set('duckMusic', value),
              ),
              _VoiceSlider(
                prefs: prefs,
                title: l10n.pitch,
                storageKey: 'voicePitch',
                initial: .82,
                min: .70,
                max: 1.10,
                divisions: 20,
              ),
              _VoiceSlider(
                prefs: prefs,
                title: l10n.speechRate,
                storageKey: 'voiceRate',
                initial: .90,
                min: .75,
                max: 1.15,
                divisions: 20,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.record_voice_over_outlined),
                    label: Text(l10n.previewVoice),
                    onPressed: session.navigating
                        ? null
                        : () async {
                            try {
                              if (await enableCopilotVoice()) {
                                if (context.mounted && !session.navigating) {
                                  await speakCopilot(
                                    'En cien metros, izquierda tres. Después, derecha cuatro.',
                                  );
                                }
                                return;
                              }
                            } catch (_) {
                              // Present the same recovery for an unavailable engine.
                            }
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l10n.installVoiceHint)),
                              );
                            }
                          },
                  ),
                ),
              ),
              if (session.notice != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(session.notice!),
                ),
              SwitchListTile(
                title: Text(l10n.ae86Chime),
                subtitle: Text(l10n.chimeHint),
                value: session.chimeEnabled,
                onChanged: session.setChimeEnabled,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    ),
  );
}

class _VoiceSlider extends StatefulWidget {
  const _VoiceSlider({
    required this.prefs,
    required this.title,
    required this.storageKey,
    required this.initial,
    required this.min,
    required this.max,
    required this.divisions,
  });
  final Preferences prefs;
  final String title, storageKey;
  final double initial, min, max;
  final int divisions;

  @override
  State<_VoiceSlider> createState() => _VoiceSliderState();
}

class _VoiceSliderState extends State<_VoiceSlider> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final value =
        (_drag ?? widget.prefs.value<num>(widget.storageKey, widget.initial))
            .clamp(widget.min, widget.max)
            .toDouble();
    final l10n = AppLocalizations.of(context)!;
    final label = l10n.percentage((value * 100).round());
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(widget.title)),
              Text(label, style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
          Semantics(
            label: widget.title,
            child: Slider(
              key: ValueKey(widget.storageKey),
              value: value,
              label: label,
              min: widget.min,
              max: widget.max,
              divisions: widget.divisions,
              onChanged: (next) => setState(() => _drag = next),
              onChangeEnd: (next) {
                widget.prefs.set(widget.storageKey, next);
                setState(() => _drag = null);
              },
              semanticFormatterCallback: (number) =>
                  l10n.spokenPercentage((number * 100).round()),
            ),
          ),
        ],
      ),
    );
  }
}
