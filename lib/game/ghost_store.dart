import 'package:flutter/foundation.dart';
import 'package:just_racing_kit/just_racing_kit.dart';
import 'package:just_storage/just_storage.dart';

/// Where the time trial keeps its ghost — the best lap driven, every pose of
/// it — between runs: the device's standard storage, or memory (tests, and
/// where there is no storage).
abstract class GhostStore {
  /// Keeps the ghost in the device's storage (files in the app's support
  /// folder; `localStorage` on the web), under [key]. In memory, when the
  /// storage can't be opened.
  static Future<GhostStore> standard({String key = defaultKey}) async {
    try {
      return _Stored(await JustStorage.standard(), key);
    } on Object catch (e) {
      debugPrint('No storage here, the ghost lasts until the game closes: $e');
      return MemoryGhostStore();
    }
  }

  /// The key the circuit's ghost is saved under.
  static const String defaultKey = 'just_2d_racing_template.ghost.coral_bay';

  /// The saved best lap, or null when there is none (or it can't be read).
  Future<GhostLap?> load();

  /// Keeps [lap] as the best.
  Future<void> save(GhostLap lap);
}

final class _Stored implements GhostStore {
  _Stored(this._storage, this._key);

  final JustKeyValueStorage _storage;
  final String _key;

  @override
  Future<GhostLap?> load() async {
    try {
      final text = await _storage.read(_key);
      return text == null ? null : GhostLap.decode(text);
    } on Object catch (e) {
      debugPrint('The ghost could not be read: $e');
      return null;
    }
  }

  @override
  Future<void> save(GhostLap lap) async {
    try {
      await _storage.write(_key, lap.encode());
    } on Object catch (e) {
      debugPrint('The ghost could not be saved: $e');
    }
  }
}

/// A ghost kept in memory only, as the text the storage would hold.
final class MemoryGhostStore implements GhostStore {
  /// Empty, or holding [text].
  MemoryGhostStore([this.text]);

  /// What was saved last ([GhostLap.encode]), or null.
  String? text;

  @override
  Future<GhostLap?> load() async {
    final t = text;
    return t == null ? null : GhostLap.decode(t);
  }

  @override
  Future<void> save(GhostLap lap) async => text = lap.encode();
}
