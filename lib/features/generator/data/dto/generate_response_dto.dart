import '../../domain/entities/generate_request.dart';

/// Response of `POST /api/generate`: `{ "group_id": "...", "ids": [...] }`.
class GenerateResponseDto {
  const GenerateResponseDto({required this.groupId, required this.ids});

  factory GenerateResponseDto.fromJson(Map<String, dynamic> json) {
    final rawIds = json['ids'];
    final ids = rawIds is List
        ? rawIds.where((e) => e != null).map((e) => e.toString()).toList()
        : const <String>[];
    final groupId = json['group_id'];
    return GenerateResponseDto(
      groupId: groupId is String ? groupId : '',
      ids: ids,
    );
  }

  final String groupId;
  final List<String> ids;

  GenerateResult toEntity() => GenerateResult(groupId: groupId, ids: ids);
}
