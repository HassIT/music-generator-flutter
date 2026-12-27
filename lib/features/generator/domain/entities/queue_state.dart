/// Currently running job from `GET /api/queue`.
class RunningJob {
  const RunningJob({required this.id, this.message, this.caption});

  final String id;
  final String? message;
  final String? caption;
}

/// Queue summary (`GET /api/queue`): one running job plus the number of
/// queued jobs.
class QueueState {
  const QueueState({this.running = const <RunningJob>[], this.queued = 0});

  static const QueueState empty = QueueState();

  final List<RunningJob> running;
  final int queued;

  bool get isBusy => running.isNotEmpty || queued > 0;

  RunningJob? get current => running.isEmpty ? null : running.first;

  /// True when the identity or queued count changed compared to [previous].
  bool hasProgressedSince(QueueState? previous) {
    if (previous == null) return false;
    final wasBusy = previous.isBusy;
    if (!wasBusy) return false;
    final oldId = previous.current?.id;
    final newId = current?.id;
    return oldId != newId || previous.queued != queued;
  }
}
