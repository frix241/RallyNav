import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../nav/session.dart';
import '../settings/preferences.dart';
import 'player.dart';

enum RallyCommand { pause, play, next, previous, repeat, locate }

final _accent = RegExp('[áéíóúü]');
final _separator = RegExp(r'[^a-zñ]+');

RallyCommand? parseRallyCommand(String text, {required String languageCode}) {
  final phrase = text
      .toLowerCase()
      .replaceAllMapped(
        _accent,
        (match) => 'aeiouu'['áéíóúü'.indexOf(match[0]!)],
      )
      .replaceAll(_separator, ' ')
      .trim();
  return switch ((languageCode, phrase)) {
    (
      'es',
      'pausa' ||
          'pausar' ||
          'pausa musica' ||
          'pausar musica' ||
          'pausa la musica' ||
          'pausar la musica' ||
          'pausa la cancion',
    ) ||
    (
      'en',
      'pause' ||
          'pause music' ||
          'pause the music' ||
          'pause song' ||
          'pause the song' ||
          'pause playback' ||
          'stop music' ||
          'stop the music',
    ) => RallyCommand.pause,
    (
      'es',
      'reproducir' ||
          'reproduce' ||
          'reanuda' ||
          'reanudar' ||
          'reproduce musica' ||
          'reproducir musica' ||
          'reproduce la musica' ||
          'reproducir la musica' ||
          'reanuda musica' ||
          'reanudar musica' ||
          'reanuda la musica' ||
          'reanudar la musica' ||
          'continua la musica' ||
          'pon musica' ||
          'pon la musica',
    ) ||
    (
      'en',
      'play' ||
          'play music' ||
          'play the music' ||
          'resume' ||
          'resume music' ||
          'resume the music' ||
          'resume playback' ||
          'continue playing' ||
          'unpause' ||
          'unpause music',
    ) => RallyCommand.play,
    (
      'es',
      'siguiente' ||
          'siguiente cancion' ||
          'proxima cancion' ||
          'siguiente pista' ||
          'proxima pista' ||
          'pasa a la siguiente cancion' ||
          'salta esta cancion',
    ) ||
    (
      'en',
      'next' ||
          'next song' ||
          'next track' ||
          'skip' ||
          'skip song' ||
          'skip track' ||
          'skip this song' ||
          'skip this track' ||
          'skip to the next song' ||
          'skip to the next track',
    ) => RallyCommand.next,
    (
      'es',
      'anterior' ||
          'cancion anterior' ||
          'pista anterior' ||
          'anterior cancion' ||
          'anterior pista' ||
          'la cancion anterior' ||
          'la pista anterior' ||
          'vuelve a la cancion anterior' ||
          'vuelve a la pista anterior',
    ) ||
    (
      'en',
      'previous' ||
          'previous song' ||
          'previous track' ||
          'last song' ||
          'last track' ||
          'go back one song' ||
          'go back one track' ||
          'go to the previous song' ||
          'go to the previous track',
    ) => RallyCommand.previous,
    (
      'es',
      'repite la indicacion' ||
          'repetir indicacion' ||
          'repite indicacion' ||
          'repetir la indicacion',
    ) ||
    (
      'en',
      'repeat directions' ||
          'repeat the directions' ||
          'repeat instruction' ||
          'repeat the instruction' ||
          'repeat last instruction' ||
          'repeat the last instruction' ||
          'repeat guidance',
    ) => RallyCommand.repeat,
    ('es', 'mi ubicacion' || 'centrar mapa' || 'centra el mapa') ||
    (
      'en',
      'my location' ||
          'show my location' ||
          'center map' ||
          'center the map' ||
          'centre the map' ||
          'where am i',
    ) => RallyCommand.locate,
    _ => null,
  };
}

class MapMusicControls extends StatefulWidget {
  const MapMusicControls({
    super.key,
    required this.controller,
    required this.session,
    required this.voiceCommands,
    this.drivingMode = false,
  });
  final MusicController controller;
  final NavigationSession session;
  final bool voiceCommands;
  final bool drivingMode;

  @override
  State<MapMusicControls> createState() => _MapMusicControlsState();
}

class _MapMusicControlsState extends State<MapMusicControls> {
  bool _listening = false;

  Future<void> _listen() async {
    if (_listening) return;
    final strings = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context);
    var languageTag = locale.toLanguageTag();
    if (locale.countryCode == null && locale.scriptCode == null) {
      final deviceLocales = WidgetsBinding.instance.platformDispatcher.locales;
      for (final deviceLocale in deviceLocales) {
        if (deviceLocale.languageCode == locale.languageCode) {
          languageTag = deviceLocale.toLanguageTag();
          break;
        }
      }
    }
    setState(() => _listening = true);
    String? message;
    try {
      final matches = await navigationChannel.invokeListMethod<String>(
        'recognizeCommand',
        {'locale': languageTag, 'prompt': strings.voiceRecognizerPrompt},
      );
      if (!mounted || matches == null) return;
      RallyCommand? command;
      for (final match in matches) {
        command = parseRallyCommand(match, languageCode: locale.languageCode);
        if (command != null) break;
      }
      final music = widget.controller;
      final session = widget.session;
      switch (command) {
        case RallyCommand.pause:
          if (music.playing) await music.toggle();
        case RallyCommand.play:
          if (music.tracks.isEmpty) {
            message = strings.musicFolderRequired;
          } else if (!music.playing) {
            await music.toggle();
          }
        case RallyCommand.next:
          if (music.tracks.isNotEmpty) await music.next();
        case RallyCommand.previous:
          if (music.tracks.isNotEmpty) await music.previous();
        case RallyCommand.repeat:
          if (session.maneuver == null) {
            message = strings.voiceNoGuidance;
          } else {
            await session.repeatGuidance();
          }
        case RallyCommand.locate:
          await session.locate();
        case null:
          message = strings.voiceCommandUnknown;
      }
    } on PlatformException catch (error) {
      message = error.code == 'busy'
          ? strings.voiceRecognizerBusy
          : strings.voiceRecognizerUnavailable;
    } on MissingPluginException {
      message = strings.voiceRecognizerUnavailable;
    } finally {
      if (mounted) {
        setState(() => _listening = false);
        if (message != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final strings = AppLocalizations.of(context)!;
      final player = widget.controller;
      final hasTracks = player.tracks.isNotEmpty;
      final driving = widget.drivingMode;
      final prominent = driving
          ? IconButton.styleFrom(
              minimumSize: const Size.square(56),
              iconSize: 30,
            )
          : null;
      return Wrap(
        alignment: WrapAlignment.end,
        children: [
          if (!driving)
            IconButton(
              tooltip: strings.musicLibrary,
              icon: const Icon(Icons.queue_music_rounded),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => MusicScreen(controller: player),
                ),
              ),
            ),
          if (hasTracks) ...[
            if (!driving)
              IconButton(
                tooltip: strings.musicPrevious,
                onPressed: player.previous,
                icon: const Icon(Icons.skip_previous_rounded),
              ),
            IconButton(
              style: prominent,
              tooltip: player.playing ? strings.musicPause : strings.musicPlay,
              onPressed: player.toggle,
              icon: Icon(
                player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
            ),
            IconButton(
              style: prominent,
              tooltip: strings.musicNext,
              onPressed: player.next,
              icon: const Icon(Icons.skip_next_rounded),
            ),
          ],
          if (widget.voiceCommands)
            IconButton(
              style: prominent,
              tooltip: strings.voiceCommandMicrophone,
              onPressed: _listening ? null : _listen,
              icon: const Icon(Icons.mic_none_rounded),
            ),
        ],
      );
    },
  );
}
