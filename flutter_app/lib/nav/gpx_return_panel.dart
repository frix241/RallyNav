import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../ui/format.dart';
import 'gpx_return.dart';
import 'session.dart';

class GpxReturnPanel extends StatelessWidget {
  const GpxReturnPanel({super.key, required this.session, this.miles = false});

  final NavigationSession session;
  final bool miles;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final options = session.gpxReturn;
      if (options == null) return const SizedBox.shrink();
      final l10n = AppLocalizations.of(context)!;
      final text = Theme.of(context).textTheme;
      final forward = options.forward;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.returnToGpx, style: text.titleSmall),
          Text(l10n.gpxReturnHint, style: text.bodySmall),
          _option(options.lastValid, options.selected, l10n),
          if (forward != null) _option(forward, options.selected, l10n),
        ],
      );
    },
  );

  Widget _option(
    GpxReturnGuidance option,
    GpxReturnGuidance? selected,
    AppLocalizations l10n,
  ) {
    final label = switch (option.kind) {
      GpxReturnKind.lastValid => l10n.gpxReturnLastValid,
      GpxReturnKind.start => l10n.gpxReturnStart,
      GpxReturnKind.forward => l10n.gpxReturnForward,
    };
    final direction = switch ((option.bearingDegrees / 45).round() % 8) {
      0 => 'N',
      1 => 'NE',
      2 => 'E',
      3 => 'SE',
      4 => 'S',
      5 => l10n.gpxReturnSouthwest,
      6 => l10n.gpxReturnWest,
      _ => l10n.gpxReturnNorthwest,
    };
    final bearing = option.bearingDegrees.round() % 360;
    final active = selected?.kind == option.kind;
    return Semantics(
      selected: active,
      child: OutlinedButton(
        onPressed: () => session.selectGpxReturn(option.kind),
        child: Row(
          children: [
            Icon(active ? Icons.check_circle_rounded : Icons.place_outlined),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label),
                  Text(
                    '${distanceLabel(option.distanceMeters, miles: miles)}'
                    ' · $direction $bearing°',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
