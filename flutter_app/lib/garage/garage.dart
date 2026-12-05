import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../settings/preferences.dart';
import '../ui/rally_mark.dart';

const cars = [
  (
    id: 'ae86',
    name: 'Sprinter Trueno',
    make: 'Toyota',
    code: 'AE86',
    paint: 'Blanco panda',
  ),
  (id: 'rx7', name: 'RX-7', make: 'Mazda', code: 'FD3S', paint: 'Amarillo'),
  (
    id: 's13',
    name: 'Silvia',
    make: 'Nissan',
    code: 'S13',
    paint: 'Verde bicolor',
  ),
  (
    id: 'evo',
    name: 'Lancer Evolution III',
    make: 'Mitsubishi',
    code: 'CE9A',
    paint: 'Negro',
  ),
];

String carAsset(String id, bool flat) =>
    'assets/cars/car_${cars.any((car) => car.id == id) ? id : 'ae86'}${flat ? '_2d' : ''}.png';

class GarageScreen extends StatelessWidget {
  const GarageScreen({super.key, required this.prefs});
  final Preferences prefs;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: prefs,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context)!;
      final scheme = Theme.of(context).colorScheme;
      final car = cars.firstWhere(
        (car) => car.id == prefs.car,
        orElse: () => cars.first,
      );
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.garage),
          actions: [
            IconButton(
              tooltip: l10n.modelCredits,
              icon: const Icon(Icons.info_outline),
              onPressed: () async {
                final credits = await rootBundle.loadString(
                  'assets/cars/creditos.txt',
                );
                if (context.mounted) {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(
                          title: Text(
                            AppLocalizations.of(context)!.modelCredits,
                          ),
                        ),
                        body: SafeArea(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: SelectableText(credits),
                          ),
                        ),
                      ),
                    ),
                  );
                }
              },
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 16),
                    Text(
                      car.make,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    Text(
                      car.name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    StageBackdrop(
                      child: Center(
                        child: SizedBox(
                          height: 168,
                          child: prefs.flat
                              ? RotatedBox(
                                  quarterTurns: 1,
                                  child: Image.asset(
                                    carAsset(car.id, true),
                                    cacheWidth: 320,
                                  ),
                                )
                              : Image.asset(
                                  'assets/cars/garage_${car.id}.png',
                                  fit: BoxFit.contain,
                                  cacheWidth: 560,
                                ),
                        ),
                      ),
                    ),
                    Text(
                      '${car.code}  ·  ${switch (car.id) {
                        'ae86' => l10n.pandaWhite,
                        'rx7' => l10n.yellow,
                        's13' => l10n.twoToneGreen,
                        'evo' => l10n.black,
                        _ => car.paint,
                      }}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(l10n.render3d),
                    icon: const Icon(Icons.view_in_ar_outlined),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(l10n.drawing2d),
                    icon: const Icon(Icons.draw_outlined),
                  ),
                ],
                selected: {prefs.flat},
                onSelectionChanged: (v) => prefs.set('flat', v.first),
              ),
              const SizedBox(height: 16),
              for (final model in cars)
                ListTile(
                  leading: SizedBox.square(
                    dimension: 48,
                    child: RotatedBox(
                      quarterTurns: 1,
                      child: Image.asset(
                        carAsset(model.id, prefs.flat),
                        cacheWidth: 96,
                      ),
                    ),
                  ),
                  title: Text(model.name),
                  subtitle: Text('${model.make} · ${model.code}'),
                  selected: model.id == car.id,
                  trailing: model.id == car.id
                      ? const Icon(Icons.check_circle)
                      : null,
                  onTap: () => prefs.set('car', model.id),
                ),
            ],
          ),
        ),
      );
    },
  );
}
