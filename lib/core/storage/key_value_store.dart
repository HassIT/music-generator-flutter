import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

/// Must be overridden in `main()` (Hive) or in tests (memory store).
final keyValueStoreProvider = Provider<KeyValueStore>((ref) {
  throw UnimplementedError(
    'keyValueStoreProvider must be overridden with a Hive or memory store.',
  );
});

/// Minimal key/value abstraction used for local metadata. Keeps the
/// persistence backend (Hive CE in production, in-memory in tests) swappable.
abstract class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Hive CE backed implementation. Values are stored as JSON strings so no
/// generated type adapters are required.
class HiveKeyValueStore implements KeyValueStore {
  HiveKeyValueStore(this._box);

  final Box<String> _box;

  @override
  Future<String?> read(String key) async => _box.get(key);

  @override
  Future<void> write(String key, String value) async => _box.put(key, value);

  @override
  Future<void> delete(String key) async => _box.delete(key);
}

/// Simple in-memory store, handy for tests and previews.
class MemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}
