String distanceLabel(double meters, {bool miles = false}) {
  if (miles) {
    return meters < 160.934
        ? '${(meters * 3.28084).round()} ft'
        : '${(meters / 1609.344).toStringAsFixed(1).replaceAll('.', ',')} mi';
  }
  return meters < 1000
      ? '${meters.round()} m'
      : '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

String timeLabel(double seconds) {
  final minutes = (seconds / 60).ceil();
  if (minutes < 60) return '$minutes min';
  return '${minutes ~/ 60} h ${minutes % 60} min';
}
