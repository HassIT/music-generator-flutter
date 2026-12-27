/// Library folder (`GET /api/folders`).
class Folder {
  const Folder({required this.id, required this.name, this.count = 0});

  final String id;
  final String name;
  final int count;

  Folder copyWith({String? id, String? name, int? count}) {
    return Folder(id: id ?? this.id, name: name ?? this.name, count: count ?? this.count);
  }

  @override
  bool operator ==(Object other) =>
      other is Folder && other.id == id && other.name == name && other.count == count;

  @override
  int get hashCode => Object.hash(id, name, count);
}

/// Response of `GET /api/folders`: folders plus counters for all/unsorted.
class FolderList {
  const FolderList({
    this.folders = const <Folder>[],
    this.allCount = 0,
    this.noneCount = 0,
  });

  final List<Folder> folders;
  final int allCount;
  final int noneCount;

  String folderName(String? id) {
    if (id == null || id.isEmpty) return 'Unsortiert';
    for (final folder in folders) {
      if (folder.id == id) return folder.name;
    }
    return 'Unsortiert';
  }
}
