import 'dart:async';

import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../nav/session.dart';
import '../settings/preferences.dart';
import '../l10n/app_localizations.dart';

class RoutePlanner extends StatelessWidget {
  const RoutePlanner({super.key, required this.session});
  final NavigationSession session;

  Future<void> _choose(BuildContext context, bool origin) async {
    final choice = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => _PlacePicker(origin: origin),
    );
    if (!context.mounted || choice == null) return;
    if (choice is LatLng) {
      if (origin) {
        session.setPlannedOrigin(choice);
      } else {
        session.selectDestination(choice);
      }
    } else if (choice == 'gps') {
      session.setPlannedOrigin(null);
      session.locate();
    } else {
      session.pickOriginOnMap(origin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: 23,
            top: 34,
            bottom: 34,
            child: ColoredBox(
              color: colors.outlineVariant,
              child: const SizedBox(width: 2),
            ),
          ),
          Column(
            children: [
              _field(
                context,
                true,
                session.plannedOrigin,
                AppLocalizations.of(context)!.myLocation,
              ),
              Divider(
                height: 1,
                indent: 48,
                endIndent: 12,
                color: colors.outlineVariant,
              ),
              _field(
                context,
                false,
                session.destination,
                AppLocalizations.of(context)!.searchOrMap,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field(
    BuildContext context,
    bool origin,
    LatLng? point,
    String placeholder,
  ) {
    final type = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: session.calculating || session.openingRoute
          ? null
          : () => _choose(context, origin),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
          child: Row(
            children: [
              ColoredBox(
                color: colors.surfaceContainerHigh,
                child: Icon(
                  origin
                      ? Icons.trip_origin_rounded
                      : Icons.location_on_rounded,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      origin
                          ? AppLocalizations.of(context)!.origin
                          : AppLocalizations.of(context)!.destination,
                      style: type.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      point == null
                          ? placeholder
                          : '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
                      style: type.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.expand_more_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlacePicker extends StatefulWidget {
  const _PlacePicker({required this.origin});
  final bool origin;

  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  Timer? _debounce;
  String _query = '';
  String? _inFlight;
  List<Map<Object?, Object?>> _results = [];
  String? _message;
  bool _loading = false;

  void _queryChanged(String value) {
    final query = value.trim();
    if (query == _query) return;
    _debounce?.cancel();
    _debounce = null;
    setState(() {
      _query = query;
      _loading = false;
      _results = [];
      _message = null;
    });
    if (query.length < 3) return;
    _debounce = Timer(const Duration(milliseconds: 400), _search);
  }

  Future<void> _search() async {
    _debounce?.cancel();
    _debounce = null;
    final query = _query;
    if (query.length < 3 || _inFlight != null) return;
    _inFlight = query;
    setState(() {
      _loading = true;
      _results = [];
      _message = null;
    });
    try {
      final result = await navigationChannel
          .invokeListMethod<Map<Object?, Object?>>('findPlaces', {
            'query': query,
          });
      if (!mounted || query != _query) return;
      setState(() {
        _results = result ?? [];
        if (_results.isEmpty) {
          _message = AppLocalizations.of(context)!.noPlaceResults;
        }
      });
    } on PlatformException {
      if (mounted && query == _query) {
        setState(
          () => _message = AppLocalizations.of(context)!.searchUnavailable,
        );
      }
    } finally {
      _inFlight = null;
      if (mounted) {
        if (query == _query) {
          setState(() => _loading = false);
        } else if (_debounce == null) {
          unawaited(_search());
        }
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    widget.origin
                        ? Icons.trip_origin
                        : Icons.location_on_rounded,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.origin
                          ? strings.chooseOrigin
                          : strings.chooseDestinationDialog,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: strings.close,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: _queryChanged,
                maxLength: 200,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  labelText: strings.addressOrPlace,
                  counterText: '',
                  filled: true,
                  fillColor: colors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  suffixIcon: IconButton(
                    onPressed: _loading ? null : _search,
                    tooltip: strings.search,
                    icon: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
              if (_loading) const LinearProgressIndicator(),
              if (_message case final message?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(message),
                ),
              for (final item in _results)
                ListTile(
                  leading: const Icon(Icons.place_outlined),
                  title: Text(item['label'] as String),
                  onTap: () => Navigator.pop(
                    context,
                    LatLng(item['lat'] as double, item['lon'] as double),
                  ),
                ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.origin)
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.my_location_rounded),
                      label: Text(strings.myLocation),
                      onPressed: () => Navigator.pop(context, 'gps'),
                    ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.map_outlined),
                    label: Text(strings.pickOnMap),
                    onPressed: () => Navigator.pop(context, 'map'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
