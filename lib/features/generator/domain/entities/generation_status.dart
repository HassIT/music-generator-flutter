/// Domain status state machine for a generation job.
enum GenerationStatus {
  queued,
  processing,
  ready,
  failed;

  bool get isTerminal => this == GenerationStatus.ready || this == GenerationStatus.failed;

  bool get isActive => this == GenerationStatus.queued || this == GenerationStatus.processing;

  bool get isReady => this == GenerationStatus.ready;

  /// Maps the raw status strings of the Music Generator backend
  /// (`queued`, `running`, `done`, `error`, `cancelled`) to the domain enum.
  static GenerationStatus fromBackend(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'queued':
      case 'pending':
        return GenerationStatus.queued;
      case 'running':
      case 'processing':
        return GenerationStatus.processing;
      case 'done':
      case 'ready':
      case 'completed':
        return GenerationStatus.ready;
      case 'error':
      case 'failed':
      case 'cancelled':
      case 'canceled':
      default:
        return GenerationStatus.failed;
    }
  }

  /// Aggregates the status of multiple variants (e.g. `variants > 1`).
  ///
  /// * all terminal and at least one failed -> failed
  /// * all terminal and ready -> ready
  /// * any active -> processing once work has started, otherwise queued
  static GenerationStatus aggregate(Iterable<GenerationStatus> statuses) {
    final list = statuses.toList(growable: false);
    if (list.isEmpty) return GenerationStatus.queued;
    if (list.every((s) => s.isTerminal)) {
      return list.any((s) => s == GenerationStatus.failed)
          ? GenerationStatus.failed
          : GenerationStatus.ready;
    }
    if (list.any(
      (s) =>
          s == GenerationStatus.processing ||
          s == GenerationStatus.ready ||
          s == GenerationStatus.failed,
    )) {
      return GenerationStatus.processing;
    }
    return GenerationStatus.queued;
  }
}
