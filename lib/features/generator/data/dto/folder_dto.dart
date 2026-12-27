import '../../domain/entities/folder.dart';

class FolderDto {
  const FolderDto({required this.id, required this.name, this.count = 0});

  factory FolderDto.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id == null || id.toString().isEmpty) {
      throw const FormatException('Folder JSON enthält keine id.');
    }
    final count = json['count'];
    return FolderDto(
      id: id.toString(),
      name: json['name']?.toString() ?? '',
      count: count is num ? count.toInt() : 0,
    );
  }

  final String id;
  final String name;
  final int count;

  Folder toEntity() => Folder(id: id, name: name, count: count);
}

/// Response of `GET /api/folders`:
/// `{ "folders": [...], "all": 12, "none": 3 }`.
class FolderListDto {
  const FolderListDto({
    required this.folders,
    required this.all,
    required this.none,
  });

  factory FolderListDto.fromJson(Map<String, dynamic> json) {
    final rawFolders = json['folders'];
    final folders = <FolderDto>[];
    if (rawFolders is List) {
      for (final entry in rawFolders.whereType<Map>()) {
        try {
          folders.add(
            FolderDto.fromJson(Map<String, dynamic>.from(entry)),
          );
        } catch (_) {
          // Skip corrupt folder entries instead of dropping the whole list.
        }
      }
    }
    return FolderListDto(
      folders: folders,
      all: _asInt(json['all']),
      none: _asInt(json['none']),
    );
  }

  final List<FolderDto> folders;
  final int all;
  final int none;

  FolderList toEntity() => FolderList(
    folders: folders.map((f) => f.toEntity()).toList(),
    allCount: all,
    noneCount: none,
  );
}

int _asInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}
