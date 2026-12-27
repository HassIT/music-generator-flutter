/// Formats a duration in seconds as `m:ss` (e.g. `1:30`), matching the iOS
/// `formatTime` helper.
String formatTime(num seconds) {
  if (!seconds.isFinite || seconds < 0) return '0:00';
  final total = seconds.round();
  final minutes = total ~/ 60;
  final rest = total % 60;
  return '$minutes:${rest.toString().padLeft(2, '0')}';
}

String formatDuration(Duration duration) {
  if (duration.isNegative) return '0:00';
  return formatTime(duration.inMilliseconds / 1000);
}
