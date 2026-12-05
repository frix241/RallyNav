import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rallynav_flutter/l10n/app_localizations.dart';
import 'package:rallynav_flutter/l10n/delegates.dart';
import 'package:rallynav_flutter/music/map_controls.dart';
import 'package:rallynav_flutter/music/player.dart';
import 'package:rallynav_flutter/nav/session.dart';
import 'package:rallynav_flutter/settings/preferences.dart';

void main() {
  testWidgets('executes a recognized alternative in the device language', (
    tester,
  ) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.localesTestValue = const [Locale('en', 'GB')];
    addTearDown(dispatcher.clearLocalesTestValue);
    final messenger = tester.binding.defaultBinaryMessenger;
    const playbackChannel = MethodChannel('rallynav/music');
    String? recognitionLocale;
    final playbackCommands = <String>[];
    messenger.setMockMethodCallHandler(navigationChannel, (call) async {
      if (call.method != 'recognizeCommand') return null;
      recognitionLocale = call.arguments['locale'] as String;
      return ['next exit', 'next track'];
    });
    messenger.setMockMethodCallHandler(playbackChannel, (call) async {
      playbackCommands.add(call.method);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(navigationChannel, null);
      messenger.setMockMethodCallHandler(playbackChannel, null);
    });
    final session = NavigationSession();
    final controller = MusicController()
      ..tracks = const [MusicTrack('test://song', 'Song', 'Folder')]
      ..index = 0;
    addTearDown(session.dispose);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: rallyLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MapMusicControls(
            controller: controller,
            session: session,
            voiceCommands: true,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Voice command'));
    await tester.pumpAndSettle();
    expect(recognitionLocale, 'en-GB');
    expect(playbackCommands, ['next']);
  });

  test('recognizes Spanish commands with accents and speech punctuation', () {
    RallyCommand? parse(String text) =>
        parseRallyCommand(text, languageCode: 'es');

    expect(parse('¡Siguiente canción!'), RallyCommand.next);
    expect(parse('La pista anterior'), RallyCommand.previous);
    expect(parse('Pista\tanterior'), RallyCommand.previous);
    expect(parse('Repite la indicación'), RallyCommand.repeat);
    expect(parse('Pausa, la música'), RallyCommand.pause);
    expect(parse('Reanudar la música'), RallyCommand.play);
    expect(parse('¿Mi ubicación?'), RallyCommand.locate);
    expect(parse('No pauses la música'), isNull);
    expect(parse('¿Dónde es la siguiente salida?'), isNull);
  });

  test('recognizes English commands without catching unrelated speech', () {
    RallyCommand? parse(String text) =>
        parseRallyCommand(text, languageCode: 'en');

    expect(parse('Skip this track.'), RallyCommand.next);
    expect(parse('Previous song'), RallyCommand.previous);
    expect(parse('Pause the music!'), RallyCommand.pause);
    expect(parse('RESUME PLAYBACK'), RallyCommand.play);
    expect(parse('Repeat the last instruction'), RallyCommand.repeat);
    expect(parse('Where am I?'), RallyCommand.locate);
    expect(parse('Don’t pause the music'), isNull);
    expect(parse('Take the next exit'), isNull);
  });

  test('only accepts commands in the requested recognition language', () {
    expect(parseRallyCommand('Siguiente canción', languageCode: 'en'), isNull);
    expect(parseRallyCommand('Next song', languageCode: 'es'), isNull);
  });
}
