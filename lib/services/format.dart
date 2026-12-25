/// Formatierung von Strecken, Zeiten und Uhrzeiten auf Deutsch.
String formatDistance(double meters) {
  if (meters < 0) meters = 0;
  if (meters < 1000) {
    final step = meters < 100 ? 10 : 50;
    final r = (meters / step).round() * step;
    return '$r m';
  }
  if (meters < 10000) {
    return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }
  return '${(meters / 1000).round()} km';
}

/// Strecke für die Sprachansage ("300 Metern", "1,5 Kilometern").
String spokenDistance(double meters) {
  if (meters < 1000) {
    final step = meters < 100 ? 10 : (meters < 500 ? 50 : 100);
    final r = ((meters / step).round() * step).clamp(step, 1000);
    if (r >= 1000) return 'einem Kilometer';
    return '$r Metern';
  }
  final km = (meters / 1000);
  final rounded = km < 10 ? (km * 2).round() / 2 : km.roundToDouble();
  if (rounded == 1) return 'einem Kilometer';
  final txt = rounded == rounded.roundToDouble()
      ? rounded.round().toString()
      : rounded.toStringAsFixed(1).replaceAll('.', ',');
  return '$txt Kilometern';
}

String formatDuration(double seconds) {
  final totalMin = (seconds / 60).round();
  if (totalMin < 1) return '< 1 Min.';
  if (totalMin < 60) return '$totalMin Min.';
  final h = totalMin ~/ 60, m = totalMin % 60;
  return m == 0 ? '$h Std.' : '$h Std. $m Min.';
}

String formatClock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Size of a file, e.g. "85 MB".
String formatSize(int bytes) => bytes == 0 ? '0 MB' : bytes < 1000000 ? '1 MB' : '${(bytes / 1000000).round()} MB';

/// Month of a day "2026-12-23": "12.2026".
String formatMonth(String date) {
  final d = DateTime.tryParse(date);
  return d == null ? date : '${d.month.toString().padLeft(2, '0')}.${d.year}';
}
