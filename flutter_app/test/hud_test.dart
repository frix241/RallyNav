import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rallynav_flutter/l10n/delegates.dart';
import 'package:rallynav_flutter/nav/hud.dart';
import 'package:rallynav_flutter/nav/roadbook.dart';
import 'package:rallynav_flutter/nav/session.dart';
import 'package:rallynav_flutter/settings/preferences.dart';
import 'package:rallynav_flutter/nav/route.dart';

class _DisabledLocation extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => false;
}

void _testPlaceSuggestions() {
  for (final origin in [true, false]) {
    testWidgets(
      'suggests current matches for ${origin ? 'origin' : 'destination'}',
      (tester) async {
        final first = Completer<List<Map<String, Object>>>();
        final queries = <String>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(navigationChannel, (call) async {
          final query = call.arguments['query'] as String;
          queries.add(query);
          if (query == 'Are') return first.future;
          return [
            {'label': 'Arequipa vigente', 'lat': -16.4, 'lon': -71.53},
          ];
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(navigationChannel, null),
        );
        final session = NavigationSession();
        addTearDown(session.dispose);
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('es'),
            supportedLocales: const [Locale('es')],
            localizationsDelegates: rallyLocalizationsDelegates,
            home: Scaffold(
              body: NavHud(session: session, onToggleTheme: () {}),
            ),
          ),
        );
        await tester.tap(
          find.text(origin ? 'Origen' : 'Buscar o elegir en el mapa'),
        );
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        await tester.enterText(field, 'Ar');
        await tester.pump(const Duration(milliseconds: 450));
        expect(queries, isEmpty);
        await tester.enterText(field, 'Are');
        await tester.pump(const Duration(milliseconds: 399));
        expect(queries, isEmpty);
        await tester.pump(const Duration(milliseconds: 1));
        expect(queries, ['Are']);
        await tester.enterText(field, 'Arequipa');
        await tester.pump(const Duration(milliseconds: 400));
        first.complete([
          {'label': 'Resultado anterior', 'lat': 0.0, 'lon': 0.0},
        ]);
        await tester.pumpAndSettle();
        expect(queries, ['Are', 'Arequipa']);
        expect(find.text('Resultado anterior'), findsNothing);
        expect(find.text('Arequipa vigente'), findsOneWidget);
        await tester.enterText(field, '');
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text('Arequipa vigente'), findsNothing);
        expect(queries, ['Are', 'Arequipa']);
      },
    );
  }
}

void main() {
  _testPlaceSuggestions();
  testWidgets('draws the principal turn rather than the opposite modifier', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: rallyLocalizationsDelegates,
        home: const Scaffold(
          body: Row(
            children: [
              PaceSign(
                step: RouteStep(
                  0,
                  'Derecha 3, mantén la izquierda',
                  '',
                  severity: 3,
                ),
              ),
              PaceSign(
                step: RouteStep(
                  0,
                  'Izquierda 3, mantén la derecha',
                  '',
                  severity: 3,
                ),
              ),
              PaceSign(
                step: RouteStep(0, 'Tomar la rotonda a la izquierda', ''),
              ),
            ],
          ),
        ),
      ),
    );
    final signs = find.byType(PaceSign);
    for (var index = 0; index < 2; index++) {
      final sign = tester.widget<Transform>(
        find.descendant(of: signs.at(index), matching: find.byType(Transform)),
      );
      expect(sign.transform.entry(0, 0), index == 0 ? 1 : -1);
    }
    final painter = tester
        .widget<CustomPaint>(
          find.descendant(of: signs.at(2), matching: find.byType(CustomPaint)),
        )
        .painter!;
    final recording = ui.PictureRecorder();
    painter.paint(ui.Canvas(recording), const Size(56, 56));
    final picture = recording.endRecording();
    final image = picture.toImageSync(56, 56);
    final pixels = (await tester.runAsync(() => image.toByteData()))!;
    int alphaAt(int x, int y) => pixels.getUint8((y * 56 + x) * 4 + 3);
    expect(alphaAt(44, 24), greaterThan(200));
    expect(alphaAt(14, 32), greaterThan(200));
    expect(alphaAt(29, 24), 0);
    image.dispose();
    picture.dispose();
  });
  testWidgets(
    'shows live state instead of demo labels and marks a destination',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = NavigationSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('es'),
          supportedLocales: const [Locale('es'), Locale('en')],
          localizationsDelegates: rallyLocalizationsDelegates,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: session,
              builder: (_, _) => NavHud(session: session, onToggleTheme: () {}),
            ),
          ),
        ),
      );
      expect(find.text('RallyNav'), findsOneWidget);
      expect(find.text('Buscar o elegir en el mapa'), findsOneWidget);
      session.selectDestination(const LatLng(-16.40, -71.53));
      await tester.pumpAndSettle();
      expect(find.text('Calcular ruta'), findsOneWidget);
      await tester.tap(find.byTooltip('Quitar destino'));
      await tester.pumpAndSettle();
      expect(find.text('Calcular ruta'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('keeps the map controls reachable in a short landscape window', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(700, 300);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = NavigationSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('es'), Locale('en')],
        localizationsDelegates: rallyLocalizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.6),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: NavHud(session: session, onToggleTheme: () {}),
        ),
      ),
    );
    expect(find.byTooltip('Mi ubicación').hitTestable(), findsOneWidget);
    expect(find.text('Origen').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Origen'));
    await tester.pumpAndSettle();
    expect(find.text('Elegir origen'), findsOneWidget);
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 140);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the active maneuver leaves the center map open for gestures', (
    tester,
  ) async {
    final location = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _DisabledLocation();
    addTearDown(() => GeolocatorPlatform.instance = location);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = NavigationSession();
    addTearDown(session.dispose);
    await session.openSaved(
      RoadRoute(
        [const LatLng(-16.4, -71.53), const LatLng(-16.41, -71.53)],
        1100,
        120,
        [],
      ),
      fromGpx: true,
    );
    session.startGuidance();
    var mapTapped = false;
    final dark = ThemeData.dark();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: const [Locale('es'), Locale('en')],
        localizationsDelegates: rallyLocalizationsDelegates,
        theme: dark,
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => mapTapped = true,
                ),
              ),
              ListenableBuilder(
                listenable: session,
                builder: (_, _) =>
                    NavHud(session: session, onToggleTheme: () {}),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(160, 320));
    expect(mapTapped, isTrue);
    final card = find
        .ancestor(
          of: find.text('GPS disconnected'),
          matching: find.byType(Material),
        )
        .first;
    expect(
      tester.widget<Material>(card).color,
      dark.colorScheme.surfaceContainerHigh,
    );
    await tester.tap(find.byTooltip('Live statistics'));
    await tester.pumpAndSettle();
    expect(find.text('Elapsed time'), findsOneWidget);
    Navigator.of(tester.element(find.text('Elapsed time'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Driving mode'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Live statistics'), findsNothing);
    expect(find.byTooltip('Repeat instruction'), findsOneWidget);
    await tester.tap(find.byTooltip('Exit driving mode'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Live statistics'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
