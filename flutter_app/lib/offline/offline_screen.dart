import 'dart:async';
import 'dart:io';

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../map/vector_map.dart';
import '../nav/session.dart';
import '../settings/preferences.dart';
import '../theme/palette.dart';
import 'offline_pack.dart';
import '../l10n/app_localizations.dart';

class OfflineScreen extends StatefulWidget {
  const OfflineScreen({
    super.key,
    required this.session,
    required this.palette,
  });
  final NavigationSession session;
  final MapPalette palette;

  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  final _status = <int, OfflineRegionStatus>{};
  final _paused = <int>{};
  List<OfflineRegion>? _regions;
  Timer? _poll;
  int _radius = 1;
  bool _busy = false, _refreshing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_busy) unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final regions = await getListOfRegions();
      final statuses = <int, OfflineRegionStatus>{};
      for (final region in regions) {
        statuses[region.id] = await getOfflineRegionStatus(region.id);
      }
      if (mounted) {
        setState(() {
          _regions = regions;
          _status
            ..clear()
            ..addAll(statuses);
        });
      }
    } catch (_) {
      if (mounted && _regions == null) {
        setState(() => _error = AppLocalizations.of(context)!.mapStorageError);
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = AppLocalizations.of(context)!.offlineActionError,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _refresh();
      }
    }
  }

  Future<void> _download() => _perform(() async {
    final area = PackArea(widget.session.mapCenter, _radius);
    final storage = await navigationChannel.invokeMethod<String>('mapStorage');
    if (storage == null) throw StateError('Map storage unavailable');
    final style = File('$storage/rally-offline-v1.json');
    await style.writeAsString(
      await buildRallyMapStyle(widget.palette, buildings: true),
      flush: true,
    );
    await setOfflineTileCountLimit(3000);
    await setOfflineMaxConcurrentRequests(
      maxRequests: 4,
      maxRequestsPerHost: 2,
    );
    await downloadOfflineRegion(
      OfflineRegionDefinition(
        bounds: area.bounds,
        mapStyleUrl: style.uri.toString(),
        minZoom: 10,
        maxZoom: 16,
      ),
      metadata: {
        'radius': _radius,
        'lat': area.center.latitude,
        'lon': area.center.longitude,
      },
      onEvent: (event) {
        if (event is Error && mounted) {
          setState(
            () => _error = AppLocalizations.of(context)!.offlineDownloadError,
          );
        }
      },
    );
  });

  @override
  Widget build(BuildContext context) {
    final center = widget.session.mapCenter;
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context)!.offlineMaps)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              AppLocalizations.of(context)!.mapCenteredArea,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              '${center.latitude.toStringAsFixed(4)}, ${center.longitude.toStringAsFixed(4)}',
            ),
            const SizedBox(height: 12),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('1 km')),
                ButtonSegment(value: 3, label: Text('3 km')),
                ButtonSegment(value: 6, label: Text('6 km')),
              ],
              selected: {_radius},
              onSelectionChanged: _busy
                  ? null
                  : (next) => setState(() => _radius = next.first),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _download,
              icon: const Icon(Icons.download_for_offline_outlined),
              label: Text(AppLocalizations.of(context)!.downloadArea),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!),
              ),
            const SizedBox(height: 20),
            if (_regions == null && _error == null)
              const LinearProgressIndicator(),
            for (final region in _regions ?? const <OfflineRegion>[])
              _region(region),
          ],
        ),
      ),
    );
  }

  Widget _region(OfflineRegion region) {
    final status = _status[region.id];
    final ready = status?.isComplete ?? false;
    final complete = status?.completedResourceCount ?? 0;
    final required = status?.requiredResourceCount ?? 0;
    final paused = _paused.contains(region.id);
    final size = (status?.completedResourceSize ?? 0) / (1024 * 1024);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        ready ? Icons.offline_pin_outlined : Icons.downloading_rounded,
      ),
      title: Text(
        AppLocalizations.of(context)!.offlineArea(
          region.id,
          (region.metadata['radius'] ?? '—').toString(),
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ready
                ? AppLocalizations.of(context)!
                      .availableSize(size.toStringAsFixed(1))
                : AppLocalizations.of(context)!
                      .offlineProgress(complete, size.toStringAsFixed(1)),
          ),
          if (!ready && !paused && required > 0)
            LinearProgressIndicator(
              value: (complete / required).clamp(0, 1).toDouble(),
            ),
        ],
      ),
      onTap: ready
          ? () {
              final bounds = region.definition.bounds;
              widget.session.focusMap(
                LatLng(
                  (bounds.southwest.latitude + bounds.northeast.latitude) / 2,
                  (bounds.southwest.longitude + bounds.northeast.longitude) / 2,
                ),
              );
              Navigator.pop(context);
            }
          : null,
      trailing: PopupMenuButton<String>(
        tooltip: AppLocalizations.of(context)!.downloadOptions,
        enabled: !_busy,
        onSelected: (action) => _perform(() async {
          switch (action) {
            case 'pause':
              await pauseOfflineRegionDownload(region.id);
              if (mounted) setState(() => _paused.add(region.id));
            case 'resume':
              await resumeOfflineRegionDownload(region.id);
              if (mounted) setState(() => _paused.remove(region.id));
            case 'delete':
              await deleteOfflineRegion(region.id);
          }
        }),
        itemBuilder: (_) => [
          if (!ready)
            PopupMenuItem(
              value: 'pause',
              child: Text(AppLocalizations.of(context)!.musicPause),
            ),
          if (!ready)
            PopupMenuItem(
              value: 'resume',
              child: Text(AppLocalizations.of(context)!.resume),
            ),
          PopupMenuItem(
            value: 'delete',
            child: Text(AppLocalizations.of(context)!.deleteDownload),
          ),
        ],
      ),
    );
  }
}
