import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';

enum _MusicError {
  connection,
  action,
  androidRequired,
  folderPickerUnavailable,
  folderOpen,
  folderPermission,
  noTracks,
  audioBusy,
  playback,
}

class MusicTrack {
  const MusicTrack(this.uri, this.title, this.folder);
  final String uri;
  final String title;
  final String folder;
}

class TrackCover {
  const TrackCover(this.image, this.artist, this.album);
  final Uint8List? image;
  final String? artist;
  final String? album;
}

/// Mirrors the Android playback session. Position ticks only rebuild the scrubber.
class MusicController extends ChangeNotifier with WidgetsBindingObserver {
  static const _commands = MethodChannel('rallynav/music');
  static const _events = EventChannel('rallynav/music/events');
  StreamSubscription<dynamic>? _subscription;
  bool _connected = false;
  bool _disposed = false;
  final _covers = <String, Future<TrackCover?>>{};

  List<MusicTrack> tracks = const [];
  int index = -1;
  bool playing = false;
  bool scanning = false;
  bool shuffle = false;
  String repeat = 'OFF';
  String? folder;
  _MusicError? _error;
  int duration = 0;
  final position = ValueNotifier<int>(0);
  MusicTrack? get track =>
      index >= 0 && index < tracks.length ? tracks[index] : null;

  String? localizedError(AppLocalizations strings) => switch (_error) {
    _MusicError.connection => strings.musicConnectionFailed,
    _MusicError.action => strings.musicActionFailed,
    _MusicError.androidRequired => strings.musicAndroidRequired,
    _MusicError.folderPickerUnavailable => strings.musicFolderPickerUnavailable,
    _MusicError.folderOpen => strings.musicFolderOpenFailed,
    _MusicError.folderPermission => strings.musicFolderPermissionFailed,
    _MusicError.noTracks => strings.musicNoTracks,
    _MusicError.audioBusy => strings.musicAudioBusy,
    _MusicError.playback => strings.musicPlaybackFailed,
    null => null,
  };

  void connect() {
    if (_connected) return;
    _connected = true;
    WidgetsBinding.instance.addObserver(this);
    _listen();
  }

  void _listen() {
    _subscription ??= _events.receiveBroadcastStream().listen(
      (event) => _receive(event as Map),
      onError: (Object _) {
        if (_disposed) return;
        _error = _MusicError.connection;
        notifyListeners();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _subscription?.cancel();
      _subscription = null;
    } else if (state == AppLifecycleState.resumed) {
      _listen();
    }
  }

  void _receive(Map<dynamic, dynamic> message) {
    if (_disposed) return;
    final list = message['tracks'] as List?;
    // The shared Android player sends display strings rather than error codes.
    // Empty-folder errors are identifiable from state; audio focus is not.
    final error = switch (message['error']) {
      null => null,
      'Otra app está usando el audio.' => _MusicError.audioBusy,
      _ when (list?.isEmpty ?? tracks.isEmpty) => _MusicError.noTracks,
      _ => _MusicError.playback,
    };
    final changed =
        list != null ||
        index != message['index'] ||
        playing != message['playing'] ||
        scanning != message['scanning'] ||
        shuffle != message['shuffle'] ||
        repeat != message['repeat'] ||
        folder != message['folder'] ||
        duration != message['duration'] ||
        _error != error;
    if (list != null) {
      tracks = [for (final row in list) MusicTrack(row[0], row[1], row[2])];
    }
    index = message['index'];
    playing = message['playing'];
    scanning = message['scanning'];
    shuffle = message['shuffle'];
    repeat = message['repeat'];
    folder = message['folder'];
    duration = message['duration'];
    _error = error;
    position.value = message['position'];
    if (changed) notifyListeners();
  }

  Future<void> _send(String command, [Object? argument]) async {
    try {
      await _commands.invokeMethod<void>(command, argument);
    } on PlatformException catch (failure) {
      if (!_disposed) {
        _error = switch (failure.code) {
          'folder_busy' => _MusicError.folderPickerUnavailable,
          'folder' => _MusicError.folderOpen,
          'permission' => _MusicError.folderPermission,
          _ => _MusicError.action,
        };
        notifyListeners();
      }
    } on MissingPluginException {
      if (!_disposed) {
        _error = _MusicError.androidRequired;
        notifyListeners();
      }
    }
  }

  Future<void> chooseFolder() => _send('folder');
  Future<void> refresh() => _send('rescan');
  Future<void> toggle() => _send('toggle');
  Future<void> play(MusicTrack track) => _send('play', track.uri);
  Future<void> previous() => _send('previous');
  Future<void> next() => _send('next');
  Future<void> seek(int ms) => _send('seek', ms);
  Future<void> toggleShuffle() => _send('shuffle');
  Future<void> cycleRepeat() => _send('repeat');

  Future<TrackCover?> cover(MusicTrack track) {
    final cached = _covers.remove(track.uri);
    final value = cached ?? _loadCover(track.uri);
    _covers[track.uri] = value;
    while (_covers.length > 32) {
      _covers.remove(_covers.keys.first);
    }
    return value;
  }

  Future<TrackCover?> _loadCover(String uri) async {
    try {
      final art = await _commands.invokeMapMethod<String, dynamic>('art', uri);
      return art == null
          ? null
          : TrackCover(art['bytes'], art['artist'], art['album']);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    position.dispose();
    super.dispose();
  }
}
