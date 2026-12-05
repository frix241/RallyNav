import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/preferences.dart';
import '../ui/format.dart';
import 'local_routes.dart';
import 'route.dart';
import 'session.dart';
import '../l10n/app_localizations.dart';

Future<String?> _routeName(BuildContext context, String initial) async {
  var value = initial;
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(AppLocalizations.of(context)!.routeName),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        maxLength: 80,
        onChanged: (text) => value = text.trim(),
        onFieldSubmitted: (text) {
          if (text.trim().isNotEmpty) Navigator.pop(context, text.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context)!.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (value.isNotEmpty) Navigator.pop(context, value);
          },
          child: Text(AppLocalizations.of(context)!.save),
        ),
      ],
    ),
  );
}

Future<void> addToRouteLibrary(
  BuildContext context,
  RoadRoute route,
  bool fromGpx,
) async {
  final name = await _routeName(context, '');
  if (name == null || !context.mounted) return;
  try {
    await navigationChannel.invokeMethod<void>('librarySave', {
      'name': name,
      'route': encodeRoute(route, fromGpx: fromGpx),
    });
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.routeSaved)),
      );
    }
  } on PlatformException {
    if (context.mounted) _error(context);
  }
}

void _error(BuildContext context) => ScaffoldMessenger.of(context).showSnackBar(
  SnackBar(content: Text(AppLocalizations.of(context)!.actionFailed)),
);

class RouteLibrary extends StatefulWidget {
  const RouteLibrary({super.key, required this.session});
  final NavigationSession session;

  @override
  State<RouteLibrary> createState() => _RouteLibraryState();
}

class _RouteLibraryState extends State<RouteLibrary> {
  late var _routes = _list();
  bool _busy = false;

  Future<List<Map<Object?, Object?>>> _list() async =>
      await navigationChannel.invokeListMethod<Map<Object?, Object?>>(
        'libraryList',
      ) ??
      [];

  Future<void> _action(String action, String id, String name) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (action == 'rename') {
        final next = await _routeName(context, name);
        if (next != null && mounted) {
          await navigationChannel.invokeMethod<void>('libraryRename', {
            'id': id,
            'name': next,
          });
          if (mounted) setState(() => _routes = _list());
        }
        return;
      }
      final text = await navigationChannel.invokeMethod<String>(
        'libraryRead',
        id,
      );
      final saved = text == null ? null : decodeRoute(text);
      if (!mounted || saved == null) return;
      if (action == 'share') {
        final notes = [
          name,
          distanceLabel(saved.route.distanceMeters),
          '',
          for (final step in saved.route.steps)
            '${distanceLabel(step.atMeters)} · ${step.instruction}${step.street.isEmpty ? '' : ' — ${step.street}'}',
        ].join('\n');
        await navigationChannel.invokeMethod<void>('shareNotes', notes);
      } else {
        await widget.session.openSaved(saved.route, fromGpx: saved.fromGpx);
        if (mounted) Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) _error(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context)!.savedRoutes)),
    body: SafeArea(
      child: FutureBuilder(
        future: _routes,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() => _routes = _list()),
                child: Text(AppLocalizations.of(context)!.retry),
              ),
            );
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  AppLocalizations.of(context)!.savedRoutesEmpty,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final row = items[index];
              final id = row['id'] as String;
              final name = row['name'] as String;
              return ListTile(
                leading: const Icon(Icons.route_rounded),
                title: Text(name),
                onTap: _busy ? null : () => _action('open', id, name),
                trailing: PopupMenuButton<String>(
                  tooltip: AppLocalizations.of(context)!.routeOptions,
                  enabled: !_busy,
                  onSelected: (action) => _action(action, id, name),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'rename',
                      child: Text(AppLocalizations.of(context)!.rename),
                    ),
                    PopupMenuItem(
                      value: 'share',
                      child: Text(AppLocalizations.of(context)!.shareNotes),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
