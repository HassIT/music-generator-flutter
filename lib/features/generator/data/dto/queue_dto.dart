import '../../domain/entities/queue_state.dart';

class QueueStateDto {
  const QueueStateDto({required this.running, required this.queued});

  factory QueueStateDto.fromJson(Map<String, dynamic> json) {
    final rawRunning = json['running'];
    final running = rawRunning is List
        ? rawRunning.whereType<Map>().map((entry) {
            final map = Map<String, dynamic>.from(entry);
            return RunningJob(
              id: map['id']?.toString() ?? '',
              message: map['message']?.toString(),
              caption: map['caption']?.toString(),
            );
          }).where((job) => job.id.isNotEmpty).toList()
        : <RunningJob>[];
    final queuedRaw = json['queued'];
    final queued = queuedRaw is num
        ? queuedRaw.toInt()
        : int.tryParse(queuedRaw?.toString() ?? '') ?? 0;
    return QueueStateDto(running: running, queued: queued);
  }

  final List<RunningJob> running;
  final int queued;

  QueueState toEntity() => QueueState(running: running, queued: queued);
}
