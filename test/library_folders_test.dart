import 'dart:io';

import 'package:custom_music_player/core/library/library_model.dart';
import 'package:custom_music_player/platform/library_folders.dart';
import 'package:custom_music_player/platform/library_source.dart';
import 'package:custom_music_player/platform/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory music;
  late Directory extra;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    music = await Directory.systemTemp.createTemp('music');
    extra = await Directory.systemTemp.createTemp('extra');
  });

  tearDown(() async {
    await music.delete(recursive: true);
    await extra.delete(recursive: true);
  });

  test('an added folder is scanned, remembered and restored', () async {
    final settings = await SettingsStore.open();
    final source = DirectoryLibrarySource(music);
    final folders = LibraryFolders(
      settings,
      source,
      LibraryModel(source),
      pick: () async => extra.path,
    );

    expect(await folders.add(), AddFolderResult.added);
    expect(folders.added, [extra.path]);
    expect(source.roots.map((d) => d.path), [music.path, extra.path]);

    // The next launch reads it back before scanning.
    final again = DirectoryLibrarySource(music);
    final restored = LibraryFolders(settings, again, LibraryModel(again));
    await restored.restore();
    expect(restored.added, [extra.path]);
    expect(again.added.single.path, extra.path);

    await restored.remove(extra.path);
    expect(restored.added, isEmpty);
    expect(settings.addedFolders, isEmpty);
  });

  test('a folder already in the library is not added twice', () async {
    final settings = await SettingsStore.open();
    final inside = await Directory('${music.path}/Albums').create();
    final source = DirectoryLibrarySource(music);
    final folders = LibraryFolders(
      settings,
      source,
      LibraryModel(source),
      pick: () async => inside.path,
    );
    expect(await folders.add(), AddFolderResult.alreadyIncluded);
    expect(folders.added, isEmpty);
  });

  test('a cancelled pick changes nothing', () async {
    final settings = await SettingsStore.open();
    final source = DirectoryLibrarySource(music);
    final folders = LibraryFolders(
      settings,
      source,
      LibraryModel(source),
      pick: () async => null,
    );
    expect(await folders.add(), AddFolderResult.cancelled);
    expect(settings.addedFolders, isEmpty);
  });

  test('on Android there is no folder to add', () async {
    final settings = await SettingsStore.open();
    final folders = LibraryFolders(
      settings,
      null,
      LibraryModel(DirectoryLibrarySource(music)),
    );
    expect(folders.supported, isFalse);
    expect(await folders.add(), AddFolderResult.failed);
  });
}
