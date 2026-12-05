import 'package:material_ui/material_ui.dart';

import '../nav/session.dart';
import '../ui/format.dart';
import '../l10n/app_localizations.dart';

Future<void> showLiveStats(BuildContext context, NavigationSession session) {
  final tick = Stream<int>.periodic(
    const Duration(seconds: 1),
    (index) => index,
  );
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => StreamBuilder<int>(
      stream: tick,
      builder: (context, _) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final l10n = AppLocalizations.of(context)!;
          final stats = session.liveTrip ?? session.lastFinishedTrip;
          if (stats == null) return const SizedBox.shrink();
          final average = stats.averageKmh;
          final elapsed = session.navigating
              ? DateTime.now().difference(stats.started)
              : stats.elapsed;
          final fields = [
            (
              l10n.currentSpeed,
              session.accurate
                  ? '${session.speedKmh.round()} km/h'
                  : l10n.noGps,
            ),
            (l10n.tripDistance, distanceLabel(stats.distanceMeters)),
            (l10n.elapsedTime, _clock(elapsed)),
            (l10n.movingTime, _clock(stats.moving)),
            (
              l10n.averageMovingSpeed,
              average == null ? l10n.noData : '${average.round()} km/h',
            ),
            (l10n.topSpeed, '${stats.maxSpeedKmh.round()} km/h'),
            (l10n.departures, '${stats.departures}'),
            (l10n.reroutes, '${stats.reroutes}'),
          ];
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .65,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Text(
                  l10n.liveStats,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                for (final (label, value) in fields)
                  ListTile(title: Text(label), subtitle: Text(value)),
              ],
            ),
          );
        },
      ),
    ),
  );
}

String _clock(Duration duration) {
  final seconds = duration.inSeconds.clamp(0, 1 << 31);
  final hours = seconds ~/ 3600;
  final minutes = (seconds ~/ 60 % 60).toString().padLeft(2, '0');
  final remainder = (seconds % 60).toString().padLeft(2, '0');
  return hours == 0 ? '$minutes:$remainder' : '$hours:$minutes:$remainder';
}
