import 'package:material_ui/material_ui.dart';

import 'map/vector_map.dart';
import 'music/player.dart';
import 'music/map_controls.dart';
import 'offline/offline_screen.dart';
import 'garage/garage.dart';
import 'l10n/app_localizations.dart';
import 'l10n/delegates.dart';
import 'settings/preferences.dart';
import 'settings/settings_screen.dart';
import 'nav/hud.dart';
import 'nav/session.dart';
import 'theme/palette.dart';
import 'ui/startup_intro.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = Preferences();
  await prefs.load();
  runApp(RallyNavApp(prefs: prefs));
}

/// Ciclo de tema: Oscuro → Claro → Manga.
enum AppTheme { dark, light, manga }

class RallyNavApp extends StatefulWidget {
  const RallyNavApp({super.key, required this.prefs});
  final Preferences prefs;

  @override
  State<RallyNavApp> createState() => _RallyNavAppState();
}

class _RallyNavAppState extends State<RallyNavApp> {
  final _music = MusicController();
  AppTheme get _theme => switch (widget.prefs.theme) {
    RallyTheme.manga => AppTheme.manga,
    RallyTheme.dark => AppTheme.dark,
    RallyTheme.light => AppTheme.light,
    RallyTheme.system =>
      MediaQuery.platformBrightnessOf(context) == Brightness.dark
          ? AppTheme.dark
          : AppTheme.light,
  };
  @override
  void initState() {
    super.initState();
    _music.connect();
    _session.setKeepScreenOn(widget.prefs.value('keepScreen', true));
    widget.prefs.addListener(_refresh);
    if (widget.prefs.value('voice', false)) _session.toggleVoice();
  }

  void _refresh() {
    final keepScreen = widget.prefs.value('keepScreen', true);
    if (keepScreen != _session.keepScreenOn) {
      _session.setKeepScreenOn(keepScreen);
    }
    setState(() {});
  }

  final _session = NavigationSession();

  @override
  void dispose() {
    widget.prefs.removeListener(_refresh);
    _music.dispose();
    _session.dispose();
    super.dispose();
  }

  MapPalette get _palette => switch (_theme) {
    AppTheme.dark => MapPalette.dark,
    AppTheme.light => MapPalette.light,
    AppTheme.manga => MapPalette.manga,
  };

  ColorScheme get _scheme => switch (_theme) {
    AppTheme.dark =>
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF47746A),
        brightness: Brightness.dark,
      ).copyWith(
        surface: const Color(0xFF15181B),
        primary: const Color(0xFFACD2C5),
        onPrimary: const Color(0xFF143C34),
        inverseSurface: const Color(0xFFFFFFFF),
        onInverseSurface: const Color(0xFF191C1E),
        error: const Color(0xFFFFB4AB),
        onError: const Color(0xFF690005),
      ),
    AppTheme.light =>
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF47746A),
        brightness: Brightness.light,
      ).copyWith(
        surface: const Color(0xFFFFFFFF),
        primary: const Color(0xFF335E54),
        onPrimary: const Color(0xFFFFFFFF),
        inverseSurface: const Color(0xFF313033),
        onInverseSurface: const Color(0xFFF2F3F6),
      ),
    AppTheme.manga =>
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF365C56),
        brightness: Brightness.light,
      ).copyWith(
        surface: const Color(0xFFF8F5EB),
        onSurface: const Color(0xFF242522),
        primary: const Color(0xFF365C56),
        onPrimary: const Color(0xFFFFFFFF),
        inverseSurface: const Color(0xFF242522),
        onInverseSurface: const Color(0xFFF8F5EB),
      ),
  };

  @override
  Widget build(BuildContext context) {
    final scheme = _scheme;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: rallyLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (_, child) => StartupIntro(child: child!),
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        visualDensity: VisualDensity.standard,
        appBarTheme: AppBarTheme(
          backgroundColor: scheme.surface,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(
            color: scheme.onSurface,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        scaffoldBackgroundColor: Color(_palette.background),
      ),
      home: Scaffold(
        body: Stack(
          children: [
            VectorMap(
              palette: _palette,
              session: _session,
              car: carAsset(widget.prefs.car, widget.prefs.flat),
              buildings: widget.prefs.buildings,
            ),
            ListenableBuilder(
              listenable: _session,
              builder: (context, _) => NavHud(
                session: _session,
                player: MapMusicControls(
                  controller: _music,
                  session: _session,
                  voiceCommands: widget.prefs.value('voiceCommands', false),
                ),
                drivingPlayer: MapMusicControls(
                  controller: _music,
                  session: _session,
                  voiceCommands: widget.prefs.value('voiceCommands', false),
                  drivingMode: true,
                ),
                onGarage: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => GarageScreen(prefs: widget.prefs),
                  ),
                ),
                onToggleTheme: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => SettingsScreen(
                      prefs: widget.prefs,
                      session: _session,
                      onOffline: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => OfflineScreen(
                            session: _session,
                            palette: _palette,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Positioned(
              left: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: ColoredBox(
                  color: Color(0xE61B1B1B),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      '© OpenFreeMap · © OpenMapTiles · © OpenStreetMap contributors',
                      style: TextStyle(color: Colors.white, fontSize: 9),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
