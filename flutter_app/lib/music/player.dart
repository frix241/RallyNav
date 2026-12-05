import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'controller.dart';
export 'controller.dart';

class MusicStrip extends StatelessWidget {
  const MusicStrip({super.key, required this.controller});
  final MusicController controller;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final track = controller.track;
        void openPlayer() => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MusicScreen(controller: controller),
          ),
        );
        return Material(
          color: colors.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: openPlayer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        if (track == null)
                          Icon(
                            Icons.library_music_outlined,
                            color: colors.primary,
                          )
                        else
                          _Artwork(
                            controller: controller,
                            track: track,
                            size: 36,
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            track?.title ?? strings.musicTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (track == null)
                IconButton(
                  tooltip: strings.musicOpenPlayer,
                  onPressed: openPlayer,
                  icon: const Icon(Icons.chevron_right),
                )
              else ...[
                IconButton(
                  tooltip: controller.playing ? strings.musicPause : strings.musicPlay,
                  onPressed: controller.toggle,
                  icon: Icon(
                    controller.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                ),
                IconButton(
                  tooltip: strings.musicNext,
                  onPressed: controller.next,
                  icon: const Icon(Icons.skip_next_rounded),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class MusicScreen extends StatelessWidget {
  const MusicScreen({super.key, required this.controller});
  final MusicController controller;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final track = controller.track;
        final tracks = controller.tracks;
        final error = controller.localizedError(strings);
        return Scaffold(
          appBar: AppBar(
            title: Text(strings.musicTitle),
            actions: [
              if (controller.folder != null)
                PopupMenuButton<String>(
                  tooltip: strings.musicLibraryOptions,
                  onSelected: (option) {
                    if (option == 'scan') {
                      controller.refresh();
                    } else {
                      controller.chooseFolder();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'scan',
                      child: Text(strings.musicRefreshLibrary),
                    ),
                    PopupMenuItem(
                      value: 'folder',
                      child: Text(strings.musicChangeFolder),
                    ),
                  ],
                ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: CustomScrollView(
                  slivers: [
                    if (controller.scanning)
                      SliverToBoxAdapter(
                        child: LinearProgressIndicator(
                          semanticsLabel: strings.musicScanning,
                        ),
                      ),
                    if (error != null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              error,
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                        ),
                      ),
                    if (track == null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.album_outlined,
                                size: 68,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(height: 20),
                              Text(
                                controller.scanning
                                    ? strings.musicScanning
                                    : strings.musicLocalLibrary,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall,
                              ),
                              if (!controller.scanning) ...[
                                const SizedBox(height: 8),
                                Text(
                                  strings.musicFolderHelp,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyLarge,
                                ),
                                const SizedBox(height: 24),
                                FilledButton.icon(
                                  onPressed: controller.chooseFolder,
                                  icon: const Icon(Icons.folder_open),
                                  label: Text(strings.musicChooseFolder),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    else ...[
                      SliverToBoxAdapter(
                        child: _NowPlaying(
                          controller: controller,
                          track: track,
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  controller.folder ?? strings.musicLibrary,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleLarge,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                strings.musicTrackCount(tracks.length),
                                style: theme.textTheme.labelMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverList.builder(
                        itemCount: tracks.length,
                        itemBuilder: (context, index) {
                          final row = tracks[index];
                          final active = track.uri == row.uri;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                            ),
                            selected: active,
                            leading: _Artwork(
                              controller: controller,
                              track: row,
                              size: 44,
                            ),
                            title: Text(
                              row.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              row.folder,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: active
                                ? Icon(
                                    controller.playing
                                        ? Icons.graphic_eq
                                        : Icons.pause_rounded,
                                    semanticLabel: controller.playing
                                        ? strings.musicPlaying
                                        : strings.musicPaused,
                                  )
                                : null,
                            onTap: () => active
                                ? controller.toggle()
                                : controller.play(row),
                          );
                        },
                      ),
                      const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying({required this.controller, required this.track});
  final MusicController controller;
  final MusicTrack track;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          children: [
            Row(
              children: [
                _Artwork(controller: controller, track: track, size: 84),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FutureBuilder<TrackCover?>(
                        key: ValueKey(track.uri),
                        future: controller.cover(track),
                        builder: (_, art) => Text(
                          art.data?.artist ?? track.folder,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _Scrubber(key: ValueKey(track.uri), controller: controller),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  toggled: controller.shuffle,
                  child: IconButton(
                    tooltip: controller.shuffle
                        ? strings.musicDisableShuffle
                        : strings.musicEnableShuffle,
                    color: controller.shuffle
                        ? colors.primary
                        : colors.onSurfaceVariant,
                    onPressed: controller.toggleShuffle,
                    icon: const Icon(Icons.shuffle),
                  ),
                ),
                IconButton(
                  tooltip: strings.musicPrevious,
                  onPressed: controller.previous,
                  icon: const Icon(Icons.skip_previous_rounded),
                  iconSize: 32,
                ),
                IconButton.filled(
                  tooltip: controller.playing ? strings.musicPause : strings.musicPlay,
                  onPressed: controller.toggle,
                  iconSize: 36,
                  icon: Icon(
                    controller.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                ),
                IconButton(
                  tooltip: strings.musicNext,
                  onPressed: controller.next,
                  icon: const Icon(Icons.skip_next_rounded),
                  iconSize: 32,
                ),
                IconButton(
                  tooltip: switch (controller.repeat) {
                    'ALL' => strings.musicRepeatList,
                    'ONE' => strings.musicRepeatTrack,
                    _ => strings.musicEnableRepeat,
                  },
                  onPressed: controller.cycleRepeat,
                  color: controller.repeat == 'OFF'
                      ? colors.onSurfaceVariant
                      : colors.primary,
                  icon: Icon(
                    controller.repeat == 'ONE'
                        ? Icons.repeat_one
                        : Icons.repeat,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({
    required this.controller,
    required this.track,
    required this.size,
  });
  final MusicController controller;
  final MusicTrack track;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget fallback() => ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.album,
          size: size * .58,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size >= 64 ? 12 : 6),
      child: SizedBox.square(
        dimension: size,
        child: FutureBuilder<TrackCover?>(
          key: ValueKey(track.uri),
          future: controller.cover(track),
          builder: (_, snapshot) {
            final bytes = snapshot.data?.image;
            return bytes == null
                ? fallback()
                : Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                        .ceil(),
                    errorBuilder: (_, _, _) => fallback(),
                  );
          },
        ),
      ),
    );
  }
}

class _Scrubber extends StatefulWidget {
  const _Scrubber({super.key, required this.controller});
  final MusicController controller;

  @override
  State<_Scrubber> createState() => _ScrubberState();
}

class _ScrubberState extends State<_Scrubber> {
  double? _drag;
  String _time(int ms) {
    final seconds = ms ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final player = widget.controller;
    return ValueListenableBuilder<int>(
      valueListenable: player.position,
      builder: (_, pos, _) {
        final end = player.duration;
        final value = _drag ?? pos.clamp(0, end).toDouble();
        return Column(
          children: [
            Semantics(
              label: strings.musicTrackPosition,
              child: Slider(
                value: value.clamp(0, end.toDouble()),
                max: end > 0 ? end.toDouble() : 1,
                onChanged: end <= 0 ? null : (n) => setState(() => _drag = n),
                onChangeEnd: (n) {
                  player.seek(n.round());
                  setState(() => _drag = null);
                },
                semanticFormatterCallback: (n) => _time(n.round()),
              ),
            ),
            DefaultTextStyle(
              style: Theme.of(context).textTheme.labelSmall!,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_time(_drag?.round() ?? pos)),
                  Text(end > 0 ? _time(end) : '—:—'),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
