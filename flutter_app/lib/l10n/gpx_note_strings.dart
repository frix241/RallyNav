import 'app_localizations.dart';

extension GpxNoteStrings on AppLocalizations {
  bool get _spanish => localeName.startsWith('es');

  String get addGpxNote => _spanish ? 'Añadir nota GPX' : 'Add GPX note';
  String get editGpxNote => _spanish ? 'Editar nota GPX' : 'Edit GPX note';
  String get removeGpxNote => _spanish ? 'Eliminar nota' : 'Remove note';
  String get gpxNoteText => _spanish ? 'Texto de la nota' : 'Note text';
  String get gpxNoteDistance =>
      _spanish ? 'Distancia desde el inicio' : 'Distance from start';
  String get gpxNoteLead => _spanish ? 'Distancia de aviso' : 'Lead distance';
  String get gpxNoteTextRequired =>
      _spanish ? 'Escribe una nota.' : 'Enter a note.';
  String get gpxNoteDistanceInvalid => _spanish
      ? 'Introduce una distancia dentro de la ruta.'
      : 'Enter a distance within the route.';
  String get gpxNoteLeadInvalid => _spanish
      ? 'Introduce un número entero de metros, 0 o más.'
      : 'Enter a whole number of meters, 0 or more.';

  String gpxNoteRouteLength(String distance) =>
      _spanish ? 'Longitud de la ruta: $distance' : 'Route length: $distance';

  String gpxNoteLeadLabel(int meters) => switch (meters) {
    0 => _spanish ? 'Aviso al llegar a la nota' : 'Warn at the note',
    _ => _spanish ? 'Aviso $meters m antes' : 'Warn $meters m before',
  };
}
