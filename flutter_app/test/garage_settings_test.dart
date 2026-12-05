import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rallynav_flutter/garage/garage.dart';
import 'package:rallynav_flutter/l10n/app_localizations.dart';
import 'package:rallynav_flutter/l10n/delegates.dart';
import 'package:rallynav_flutter/nav/session.dart';
import 'package:rallynav_flutter/settings/preferences.dart';
import 'package:rallynav_flutter/settings/settings_screen.dart';

void main() {
  testWidgets('abre el garaje desde ajustes y conserva el vehículo elegido', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? stored;
    messenger.setMockMethodCallHandler(navigationChannel, (call) async {
      if (call.method == 'savePreferences') stored = call.arguments as String;
      return call.method == 'preferences' ? stored : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(navigationChannel, null),
    );
    final prefs = Preferences();
    final session = NavigationSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: rallyLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsScreen(prefs: prefs, session: session),
      ),
    );
    await tester.tap(find.text('Garaje'));
    await tester.pumpAndSettle();
    expect(find.byType(GarageScreen), findsOneWidget);
    await tester.ensureVisible(find.text('RX-7'));
    await tester.tap(find.text('RX-7'));
    await tester.pumpAndSettle();
    final restored = Preferences();
    await restored.load();
    expect(restored.car, 'rx7');
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'conserva el tono y permite probarlo con el copiloto desactivado',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? stored;
      String? spoken;
      messenger.setMockMethodCallHandler(navigationChannel, (call) async {
        switch (call.method) {
          case 'savePreferences':
            stored = call.arguments as String;
          case 'preferences':
            return stored;
          case 'enableVoice':
            return true;
          case 'speak':
            spoken = call.arguments as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(navigationChannel, null),
      );
      final prefs = Preferences();
      final session = NavigationSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('es'),
          localizationsDelegates: rallyLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(prefs: prefs, session: session),
        ),
      );
      final pitch = find.byKey(const ValueKey('voicePitch'));
      await tester.scrollUntilVisible(pitch, 120);
      await tester.tap(pitch);
      await tester.pumpAndSettle();
      final restored = Preferences();
      await restored.load();
      expect(restored.value<num>('voicePitch', .82), isNot(.82));
      final preview = find.text('Probar voz');
      await tester.scrollUntilVisible(preview, 150);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(spoken, contains('izquierda tres'));
      expect(session.voiceEnabled, isFalse);
    },
  );
  testWidgets('opens the garage in English when the device uses English', (
    tester,
  ) async {
    tester.binding.platformDispatcher.localeTestValue = const Locale(
      'en',
      'GB',
    );
    addTearDown(tester.binding.platformDispatcher.clearLocaleTestValue);
    final session = NavigationSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: rallyLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsScreen(prefs: Preferences(), session: session),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    await tester.tap(find.text('Garage'));
    await tester.pumpAndSettle();
    expect(find.text('Panda white', findRichText: true), findsNothing);
    expect(find.textContaining('Panda white'), findsOneWidget);
    expect(find.byTooltip('Model credits'), findsOneWidget);
  });
}
