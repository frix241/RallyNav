import 'package:material_ui/material_ui.dart';

import '../ui/format.dart';
import 'trip_record.dart';
import 'trip_store.dart';
import '../l10n/app_localizations.dart';

class TripHistory extends StatefulWidget {
  const TripHistory({super.key, required this.store});
  final TripStore store;

  @override
  State<TripHistory> createState() => _TripHistoryState();
}

class _TripHistoryState extends State<TripHistory> {
  late Future<List<TripStats>> _load = widget.store.list();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context)!.trips)),
    body: SafeArea(
      child: FutureBuilder(
        future: _load,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: () => setState(() => _load = widget.store.list()),
                child: Text(AppLocalizations.of(context)!.retryLoading),
              ),
            );
          }
          final trips = snapshot.data ?? [];
          if (trips.isEmpty) {
            return Center(child: Text(AppLocalizations.of(context)!.noTrips));
          }
          final dates = MaterialLocalizations.of(context);
          return ListView.separated(
            itemCount: trips.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final trip = trips[index];
              return ListTile(
                leading: Icon(
                  trip.completed ? Icons.flag_outlined : Icons.route_outlined,
                ),
                title: Text(dates.formatMediumDate(trip.started.toLocal())),
                subtitle: Text(
                  '${distanceLabel(trip.distanceMeters)} · ${timeLabel(trip.elapsed.inSeconds.toDouble())}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showTripSummary(context, trip),
              );
            },
          );
        },
      ),
    ),
  );
}

Future<void> showTripSummary(BuildContext context, TripStats trip) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              trip.completed
                  ? AppLocalizations.of(context)!.tripCompleted
                  : AppLocalizations.of(context)!.tripSummary,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            ListTile(
              title: Text(AppLocalizations.of(context)!.tripDistance),
              subtitle: Text(distanceLabel(trip.distanceMeters)),
            ),
            ListTile(
              title: Text(AppLocalizations.of(context)!.tripDuration),
              subtitle: Text(timeLabel(trip.elapsed.inSeconds.toDouble())),
            ),
            ListTile(
              title: Text(AppLocalizations.of(context)!.topSpeed),
              subtitle: Text('${trip.maxSpeedKmh.round()} km/h'),
            ),
            ListTile(
              title: Text(AppLocalizations.of(context)!.detectedDepartures),
              subtitle: Text('${trip.departures}'),
            ),
            ListTile(
              title: Text(AppLocalizations.of(context)!.reroutes),
              subtitle: Text('${trip.reroutes}'),
            ),
          ],
        ),
      ),
    );
