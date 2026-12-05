import 'package:material_ui/material_ui.dart';

import '../planning/route_planner.dart';
import '../trips/history.dart';
import '../trips/live_stats.dart';
import '../ui/format.dart';
import '../ui/rally_mark.dart';
import 'elevation_profile.dart';
import 'gpx_return_panel.dart';
import 'roadbook.dart';
import 'route_library.dart';
import 'session.dart';
import '../l10n/app_localizations.dart';

class NavHud extends StatefulWidget {
  const NavHud({
    super.key,
    required this.session,
    this.player,
    this.drivingPlayer,
    this.onGarage,
    required this.onToggleTheme,
  });

  final NavigationSession session;
  final Widget? player;
  final Widget? drivingPlayer;
  final VoidCallback? onGarage;
  final VoidCallback onToggleTheme;

  @override
  State<NavHud> createState() => _NavHudState();
}

class _NavHudState extends State<NavHud> {
  bool _drivingMode = false;
  Object? _profileRoute;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final session = widget.session;
    final gpsTitle = switch (session.gpsStatus) {
      GpsStatus.searching || GpsStatus.ready => l10n.gpsSearching,
      GpsStatus.inaccurate => l10n.gpsInaccurate,
      GpsStatus.lost => l10n.gpsLost,
      GpsStatus.disconnected => l10n.gpsDisconnected,
    };
    final colors = Theme.of(context).colorScheme;
    final typography = Theme.of(context).textTheme;
    final route = session.route;
    final driving = session.navigating;
    final focused = driving && _drivingMode;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final (title, icon) = switch ((
      session.pickingOrigin,
      session.calculating,
      session.arrived,
      session.offRoute,
      driving,
      session.accurate,
      route != null,
    )) {
      (true, _, _, _, _, _, _) => (l10n.markOrigin, Icons.trip_origin_rounded),
      (_, _, true, _, _, _, _) => (l10n.arrived, Icons.flag_rounded),
      (_, _, _, _, true, false, _) => (gpsTitle, Icons.gps_not_fixed_rounded),
      (_, true, _, _, _, _, _) => (
        driving ? l10n.lookingOnline : l10n.calculatingRoute,
        Icons.route_rounded,
      ),
      (_, _, _, true, _, _, _) => (l10n.offRoute, Icons.alt_route_rounded),
      (_, _, _, _, true, true, _) when session.suspectedOffRoute => (
        l10n.checkingRoutePosition,
        Icons.wrong_location_outlined,
      ),
      (_, _, _, _, true, true, _) => (
        session.maneuver?.instruction ?? l10n.followRoute,
        Icons.straight_rounded,
      ),
      (_, _, _, _, _, _, true) => (l10n.routeReady, Icons.route_rounded),
      _ => (l10n.chooseDestination, Icons.pin_drop_rounded),
    };

    final locationButton = IconButton(
      tooltip: l10n.myLocation,
      onPressed: session.locating ? null : session.locate,
      icon: Icon(
        session.following && session.position != null
            ? Icons.my_location_rounded
            : Icons.location_searching_rounded,
      ),
    );

    final maneuver = _ManeuverCard(
      session: session,
      title: title,
      icon: icon,
      duration: motion,
    );
    final driveToggle = IconButton(
      tooltip: focused ? l10n.exitDrivingMode : l10n.drivingMode,
      onPressed: () => setState(() => _drivingMode = !_drivingMode),
      style: focused
          ? IconButton.styleFrom(minimumSize: const Size.square(56))
          : null,
      iconSize: focused ? 30 : null,
      icon: Icon(focused ? Icons.fullscreen_exit : Icons.fullscreen),
    );
    final dock = _Surface(
      radius: 24,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (driving)
              _DriveSummary(session: session)
            else if (session.pickingOrigin || route != null)
              Row(
                children: [
                  Icon(icon, color: colors.primary),
                  const SizedBox(width: 12),
                  Expanded(child: Text(title, style: typography.titleLarge)),
                ],
              ),

            if (!driving && session.notice != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  session.notice!,
                  style: TextStyle(color: colors.error),
                ),
              ),
            if (session.pickingOrigin)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l10n.holdOrigin),
              ),
            if (!driving && route != null && !session.arrived)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  [
                    distanceLabel(route.distanceMeters),
                    if (route.durationSeconds > 0)
                      timeLabel(route.durationSeconds),
                  ].join(' · '),
                  style: typography.titleMedium,
                ),
              ),
            if (route != null &&
                !driving &&
                ElevationProfile.hasData(route)) ...[
              TextButton.icon(
                onPressed: () => setState(() {
                  _profileRoute = identical(_profileRoute, route)
                      ? null
                      : route;
                }),
                icon: const Icon(Icons.terrain_rounded),
                label: Text(l10n.elevationProfile),
              ),
              if (identical(_profileRoute, route))
                ElevationProfile(
                  key: ObjectKey(route),
                  route: route,
                  onSelect: session.focusMap,
                ),
            ],

            if (session.pickingOrigin ||
                route != null ||
                session.destination != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (session.pickingOrigin)
                      TextButton(
                        onPressed: () => session.pickOriginOnMap(false),
                        child: Text(l10n.cancel),
                      )
                    else ...[
                      if (route != null && !driving && !session.arrived)
                        IconButton(
                          tooltip: l10n.roadbook,
                          icon: const Icon(Icons.list_alt_rounded),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => Roadbook(
                                route: route,
                                fromGpx: session.imported,
                                onNotesChanged: (steps) =>
                                    session.updateGpxNotes(route, steps),
                              ),
                            ),
                          ),
                        ),
                      if (driving) driveToggle,
                      if (driving)
                        IconButton(
                          tooltip: l10n.liveStats,
                          icon: const Icon(Icons.monitor_heart_outlined),
                          onPressed: () => showLiveStats(context, session),
                        ),
                      if (driving)
                        IconButton(
                          tooltip: session.voiceEnabled
                              ? l10n.muteCopilot
                              : l10n.unmuteCopilot,
                          onPressed: session.toggleVoice,
                          icon: Icon(
                            session.voiceEnabled
                                ? Icons.volume_up_rounded
                                : Icons.volume_off_rounded,
                          ),
                        ),
                      if (session.destination != null)
                        IconButton(
                          tooltip: route == null
                              ? l10n.removeDestination
                              : l10n.endRoute,
                          onPressed: () {
                            session.clear();
                            final trip = session.lastFinishedTrip;
                            if (driving && trip != null) {
                              showTripSummary(context, trip);
                            }
                          },
                          icon: Icon(
                            driving
                                ? Icons.stop_circle_outlined
                                : Icons.close_rounded,
                          ),
                        ),
                      if (session.arrived && session.lastFinishedTrip != null)
                        FilledButton.tonal(
                          onPressed: () => showTripSummary(
                            context,
                            session.lastFinishedTrip!,
                          ),
                          child: Text(l10n.viewSummary),
                        )
                      else if (route != null && !driving)
                        FilledButton.icon(
                          onPressed: session.calculating
                              ? null
                              : session.startGuidance,
                          icon: const Icon(Icons.navigation_rounded),
                          label: Text(l10n.startGuidance),
                        )
                      else if (session.destination != null &&
                          (route == null ||
                              session.offRoute && !session.imported))
                        FilledButton.icon(
                          onPressed:
                              session.calculating ||
                                  (driving && !session.accurate)
                              ? null
                              : session.calculate,
                          icon: const Icon(Icons.route_rounded),
                          label: Text(
                            driving
                                ? l10n.recalculateOnline
                                : l10n.calculateRoute,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    return SafeArea(
      minimum: EdgeInsets.fromLTRB(
        12,
        12,
        12,
        MediaQuery.paddingOf(context).bottom + 16,
      ),
      child: LayoutBuilder(
        builder: (context, space) {
          final sidePanel = space.maxWidth >= 620;
          final panelWidth = sidePanel
              ? 312.0
              : space.maxWidth.clamp(0.0, 460.0);
          return Stack(
            children: [
              Align(
                alignment: sidePanel ? Alignment.topLeft : Alignment.topCenter,
                child: SizedBox(
                  width: sidePanel
                      ? (space.maxWidth - panelWidth - 16).clamp(0.0, 460.0)
                      : panelWidth,
                  child: driving
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            maneuver,
                            if (session.gpxReturn != null) ...[
                              const SizedBox(height: 8),
                              _Surface(
                                radius: 16,
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: GpxReturnPanel(session: session),
                                ),
                              ),
                            ],
                          ],
                        )
                      : _Surface(
                          radius: 18,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  const SizedBox(width: 12),
                                  const RallyMark(),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Semantics(
                                      label: session.accurate ? null : gpsTitle,
                                      child: Text(
                                        'RallyNav',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: typography.titleMedium?.copyWith(
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -.65,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (route == null)
                                    PopupMenuButton<VoidCallback>(
                                      tooltip: l10n.openRoutes,
                                      icon: const Icon(Icons.route_outlined),
                                      enabled:
                                          !session.openingRoute &&
                                          !session.calculating,
                                      onSelected: (action) => action(),
                                      itemBuilder: (_) => [
                                        PopupMenuItem(
                                          value: () => Navigator.push(
                                            context,
                                            MaterialPageRoute<void>(
                                              builder: (_) => RouteLibrary(
                                                session: session,
                                              ),
                                            ),
                                          ),
                                          child: Text(l10n.savedRoutes),
                                        ),
                                        PopupMenuItem(
                                          value: session.importTrack,
                                          child: Text(l10n.importGpx),
                                        ),
                                        PopupMenuItem(
                                          value: session.restoreLastRoute,
                                          child: Text(l10n.openLastRoute),
                                        ),
                                      ],
                                    ),
                                  if (widget.onGarage != null)
                                    IconButton(
                                      tooltip: l10n.garage,
                                      onPressed: widget.onGarage,
                                      icon: const Icon(
                                        Icons.sports_motorsports_outlined,
                                      ),
                                    ),
                                  IconButton(
                                    tooltip: l10n.settings,
                                    onPressed: widget.onToggleTheme,
                                    icon: const Icon(Icons.settings_outlined),
                                  ),
                                ],
                              ),
                              if (route == null && !session.pickingOrigin)
                                Flexible(
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.fromLTRB(
                                      8,
                                      0,
                                      8,
                                      8,
                                    ),
                                    child: RoutePlanner(session: session),
                                  ),
                                ),
                              if (session.calculating)
                                const LinearProgressIndicator(),
                            ],
                          ),
                        ),
                ),
              ),
              Align(
                alignment: sidePanel
                    ? Alignment.bottomRight
                    : Alignment.bottomCenter,
                child: SizedBox(
                  width: panelWidth,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: sidePanel
                          ? space.maxHeight
                          : space.maxHeight * .48,
                    ),
                    child: Column(
                      crossAxisAlignment: sidePanel
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Surface(
                          radius: 16,
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            children: [
                              if (focused)
                                IconButton(
                                  tooltip: l10n.repeatGuidance,
                                  onPressed: session.maneuver == null
                                      ? null
                                      : session.repeatGuidance,
                                  style: IconButton.styleFrom(
                                    minimumSize: const Size.square(56),
                                  ),
                                  icon: const Icon(Icons.replay_rounded),
                                  iconSize: 30,
                                ),
                              ?(focused ? widget.drivingPlayer : widget.player),
                              if (focused) driveToggle else locationButton,
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (!focused &&
                            (route != null ||
                                session.pickingOrigin ||
                                session.destination != null ||
                                session.notice != null))
                          Flexible(
                            child: SingleChildScrollView(
                              child: AnimatedSize(
                                duration: motion,
                                alignment: Alignment.bottomCenter,
                                curve: Curves.easeOutCubic,
                                child: dock,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ManeuverCard extends StatelessWidget {
  const _ManeuverCard({
    required this.session,
    required this.title,
    required this.icon,
    required this.duration,
  });

  final NavigationSession session;
  final String title;
  final IconData icon;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final step = session.maneuver;
    final warning = session.accurate && session.offRoute;
    final foreground = warning ? colors.onErrorContainer : colors.onSurface;
    final detail =
        session.notice ??
        (session.gpsStatus == GpsStatus.disconnected
            ? l10n.gpsReconnect
            : null) ??
        (warning
            ? (session.imported
                  ? (session.gpxReturn == null ? l10n.returnToGpx : null)
                  : session.calculating
                  ? l10n.lookingOnline
                  : l10n.onlineRerouteHint)
            : step?.street);
    return _Surface(
      radius: 22,
      color: warning ? colors.errorContainer : colors.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            AnimatedSwitcher(
              duration: duration,
              child: step == null
                  ? Icon(icon, key: ValueKey(icon), size: 42, color: foreground)
                  : PaceSign(key: ValueKey(step), step: step),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (step != null)
                    Text(
                      distanceLabel(session.distanceToManeuver),
                      style: type.headlineMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w900,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: type.titleMedium?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (detail != null && detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.bodyMedium?.copyWith(color: foreground),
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

class _DriveSummary extends StatelessWidget {
  const _DriveSummary({required this.session});
  final NavigationSession session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = Theme.of(context).textTheme;
    final remaining = session.remaining;
    return Row(
      children: [
        Expanded(
          child: Text(
            session.accurate ? '${session.speedKmh.round()} km/h' : 'GPS —',
            style: type.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        if (remaining != null)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  l10n.remainingDistance(distanceLabel(remaining)),
                  textAlign: TextAlign.end,
                  style: type.titleSmall,
                ),
                if (session.liveTrip case final trip?)
                  Text(
                    l10n.coveredDistance(distanceLabel(trip.distanceMeters)),
                    textAlign: TextAlign.end,
                    style: type.labelMedium,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Surface extends StatelessWidget {
  const _Surface({required this.radius, required this.child, this.color});
  final double radius;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: color ?? colors.surface,
      elevation: 3,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .65)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
