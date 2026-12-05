import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rallynav_flutter/nav/elevation_profile.dart';
import 'package:rallynav_flutter/nav/local_routes.dart';
import 'package:rallynav_flutter/nav/route.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('GPX elevation gaps survive pace notes and route persistence', () async {
    const channel = MethodChannel('rallynav/navigation');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'openGpx' => [
          [0, 0, -12],
          [0, 0.01],
          [0, 0.02, 0],
        ],
        'paceNotes' => {
          'length': 2000,
          'notes': [
            {'distance': 700, 'instruction': 'Left', 'severity': 2},
          ],
        },
        _ => throw MissingPluginException(call.method),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final imported = (await openGpx())!;
    final restored = decodeRoute(encodeRoute(imported, fromGpx: true))!.route;
    expect(restored.elevationMeters, [-12.0, null, 0.0]);
    expect(restored.points[1], const LatLng(0, 0.01));
    expect(restored.steps.map((step) => step.instruction), contains('Left'));
  });

  test('legacy saved GPX routes have no elevation profile', () {
    final route = decodeRoute('''
      {"fromGpx":true,"distance":2000,"duration":0,
       "points":[[0,0],[0,0.02]],"steps":[]}
    ''')!.route;
    expect(ElevationProfile.hasData(route), isFalse);
  });

  testWidgets('selects by route distance without inventing missing altitude', (
    tester,
  ) async {
    const gap = LatLng(0, 0.04);
    final route = RoadRoute(
      const [LatLng(0, 0), LatLng(0, 0.001), gap, LatLng(0, 0.08)],
      8895,
      0,
      [],
      elevationMeters: const [10, 50, null, 100],
    );
    LatLng? selection;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ElevationProfile(route: route, onSelect: (p) => selection = p),
        ),
      ),
    );
    await tester.tap(
      find.descendant(
        of: find.byType(ElevationProfile),
        matching: find.byType(GestureDetector),
      ),
    );
    await tester.pump();
    expect(selection, gap);
    expect(find.textContaining(' · —'), findsOneWidget);
  });
}
