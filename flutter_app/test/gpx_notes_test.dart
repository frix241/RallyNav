import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rallynav_flutter/l10n/app_localizations.dart';
import 'package:rallynav_flutter/l10n/delegates.dart';
import 'package:rallynav_flutter/nav/local_routes.dart';
import 'package:rallynav_flutter/nav/roadbook.dart';
import 'package:rallynav_flutter/nav/route.dart';
import 'package:rallynav_flutter/nav/session.dart';

const _navigation = MethodChannel('rallynav/navigation');
const _turn = RouteStep(200, 'Girar a la derecha', '', severity: 3);

RoadRoute _route(List<RouteStep> steps) => RoadRoute(
  const [LatLng(0, 0), LatLng(.01, 0)],
  1000,
  0,
  steps,
  elevationMeters: const [150, 175],
);

class _Location extends GeolocatorPlatform {
  final fixes = StreamController<Position>();

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      fixes.stream;
}

void main() {
  testWidgets('roadbook notes survive editing, saving, and reopening', (
    tester,
  ) async {
    String? saved;
    String? bookmarked;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_navigation, (call) async {
      switch (call.method) {
        case 'saveRoute':
          saved = call.arguments as String;
        case 'loadSavedRoute':
          return saved;
        case 'librarySave':
          bookmarked = (call.arguments as Map)['route'] as String;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_navigation, null));

    final session = NavigationSession();
    final reopened = NavigationSession();
    addTearDown(session.dispose);
    addTearDown(reopened.dispose);
    final route = _route(const [_turn]);
    await session.openSaved(route, fromGpx: true);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: rallyLocalizationsDelegates,
        home: Roadbook(
          route: route,
          fromGpx: true,
          onNotesChanged: (steps) => session.updateGpxNotes(route, steps),
        ),
      ),
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(Roadbook)))!;
    final fields = find.byType(TextFormField);
    await tester.tap(find.byTooltip('Add GPX note'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(0), 'Gate across the track');
    await tester.enterText(fields.at(1), '300');
    await tester.enterText(fields.at(2), '180');
    await tester.tap(find.text(l10n.save));
    await tester.pumpAndSettle();
    expect(find.text('Gate across the track'), findsOneWidget);
    expect(find.text('Warn 180 m before'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit GPX note'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(0), 'Closed gate');
    await tester.enterText(fields.at(1), '120,5');
    await tester.enterText(fields.at(2), '0');
    await tester.tap(find.text(l10n.save));
    await tester.pumpAndSettle();

    await reopened.restoreLastRoute();
    final restoredSteps = reopened.route!.steps;
    expect(reopened.imported, isTrue);
    expect(reopened.route!.elevationMeters, [150, 175]);
    expect(restoredSteps.map((step) => step.instruction), [
      'Closed gate',
      _turn.instruction,
    ]);
    expect(restoredSteps.first.atMeters, 120.5);
    expect(restoredSteps.first.leadMeters, 0);
    expect(restoredSteps.last.severity, 3);
    expect(restoredSteps.last.isUserNote, isFalse);

    await tester.tap(find.byTooltip(l10n.saveRoute));
    await tester.pumpAndSettle();
    await tester.enterText(fields, 'Test route');
    await tester.tap(find.text(l10n.save));
    await tester.pumpAndSettle();
    expect(decodeRoute(bookmarked!)!.route.steps.first.leadMeters, 0);

    await tester.tap(find.byTooltip('Edit GPX note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove note'));
    await tester.pumpAndSettle();
    expect(find.text('Closed gate'), findsNothing);
    expect(
      decodeRoute(saved!)!.route.steps.single.instruction,
      _turn.instruction,
    );
  });

  testWidgets('note lead is independent of an earlier generated turn', (
    tester,
  ) async {
    final priorLocation = GeolocatorPlatform.instance;
    final location = _Location();
    GeolocatorPlatform.instance = location;
    final spoken = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_navigation, (call) async {
      if (call.method == 'enableVoice') return true;
      if (call.method == 'speak') spoken.add(call.arguments as String);
      return null;
    });
    addTearDown(() async {
      messenger.setMockMethodCallHandler(_navigation, null);
      GeolocatorPlatform.instance = priorLocation;
      await location.fixes.close();
    });
    final session = NavigationSession();
    addTearDown(session.dispose);
    const note = RouteStep(300, 'Puerta cerrada', '', leadMeters: 180);
    await session.openSaved(_route(const [_turn, note]), fromGpx: true);
    await session.toggleVoice();
    session.startGuidance();
    await tester.pump();

    final now = DateTime.now();
    Future<void> fix(int meters) async {
      location.fixes.add(
        Position(
          timestamp: now.add(Duration(milliseconds: meters)),
          latitude: meters / 100000,
          longitude: 0,
          accuracy: 5,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 10,
          speedAccuracy: 0,
        ),
      );
      await tester.pump();
    }

    await fix(110);
    expect(spoken, isEmpty);
    await fix(130);
    expect(spoken, ['En 170 metros. Puerta cerrada']);
    expect(session.maneuver, same(_turn));
    await fix(170);
    await fix(220);
    expect(spoken, [
      'En 170 metros. Puerta cerrada',
      'En 30 metros. Girar a la derecha',
    ]);
    expect(session.maneuver, same(note));
    session.clear();
  });
}
