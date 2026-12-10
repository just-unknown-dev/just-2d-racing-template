// The Asset Store's generated registries — the editor modules and engine
// extensions the installed items bring — must match just_store.lock.json:
// a stale file registers the wrong modules, or misses a kit's components.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_asset_store/just_asset_store.dart';

void main() {
  test("the store's generated files match the lockfile", () {
    expect(
      StoreRegistry.outdated(StoreProject('.')),
      isEmpty,
      reason: 'Run `dart run just_asset_store:just_plugin store generate`.',
    );
  });

  test('the first-party packages are listed as store items', () {
    final items = StoreProject('.').readLock().items;
    expect(items.keys, containsAll(['just_asset_store', 'just_game_engine_editor', 'just_racing_kit']));
    // The editor itself: never uninstalled.
    for (final id in ['just_asset_store', 'just_game_engine_editor']) {
      expect(items[id]!.system, isTrue, reason: id);
      expect(items[id]!.kind, ItemKind.editorExtension, reason: id);
    }
    // The racing kit: the game's, so it ships.
    expect(items['just_racing_kit']!.kind, ItemKind.kit);
    expect(items['just_racing_kit']!.isDevDependency, isFalse);
  });

  test('the registries list what the game and the editor use', () {
    final extensions = File('lib/game/store_extensions.g.dart').readAsStringSync();
    expect(extensions, contains('RacingKit.extension'));
    final modules = File('lib/editor/store_modules.g.dart').readAsStringSync();
    expect(modules, contains('RacingModule()'));
  });
}
