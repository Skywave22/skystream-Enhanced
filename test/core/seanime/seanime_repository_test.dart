/// The Seanime repository with its downloads faked and its files in a
/// temporary folder: sources added and removed, extensions installed from
/// inline or linked code, updated with their settings kept, and all of it
/// read back on the next launch.
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/extensions/base_provider.dart';
import 'package:skystream/core/seanime/seanime_anilist.dart';
import 'package:skystream/core/seanime/seanime_extension.dart';
import 'package:skystream/core/seanime/seanime_provider.dart';
import 'package:skystream/core/seanime/seanime_repository.dart';

const _market = 'https://raw.githubusercontent.com/o/r/main/marketplace.json';
const _code = 'class Provider { getSettings() { return { episodeServers: [], supportsDub: false } } }';

Map<String, Object?> _manifest(
  String id, {
  String version = '1.0.0',
  String type = 'onlinestream-provider',
  String? payload,
  int configVersion = 1,
}) => {
  'id': id,
  'name': id.toUpperCase(),
  'version': version,
  'type': type,
  'language': 'javascript',
  'manifestURI': 'https://example.com/$id.json',
  'payloadURI': 'https://example.com/$id.js',
  'payload': ?payload,
  'userConfig': {
    'version': configVersion,
    'fields': [
      {'type': 'text', 'name': 'domain', 'label': 'Domain', 'default': 'a.to'},
    ],
  },
};

void main() {
  late Directory root;
  late Map<String, String> web;
  late List<List<SkyStreamProvider>> published;
  late bool loggedIn;

  SeanimeRepository make() {
    final repo = SeanimeRepository(
      publish: published.add,
      fetch: (url, {fresh = false}) async {
        final key = url.replaceFirst(RegExp(r'[?&]t=\d+$'), '');
        final body = web[key];
        if (body == null) throw Exception('404 $key');
        return body;
      },
      loggedIn: () async => loggedIn,
      aniList: SeanimeAniList(dio: Dio(), token: () async => null),
      root: () async => root,
    )..start();
    addTearDown(() async {
      repo.dispose();
      await repo.idle;
    });
    return repo;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('seanime_repo_test');
    published = [];
    loggedIn = true;
    web = {
      _market: jsonEncode([
        _manifest('inline', payload: _code),
        _manifest('linked'),
        _manifest('manga', type: 'manga-provider'),
      ]),
      'https://example.com/linked.js': _code,
      // The inline one's own manifest is missing: the marketplace's stands.
    };
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('a source is added once, by its link', () async {
    final repo = make();
    await repo.loaded;
    expect(published.single, isEmpty, reason: 'answered even with nothing');

    final source = await repo.addSource('https://github.com/o/r/blob/main/marketplace.json');
    expect(source.url, _market);
    expect(repo.manifests[_market]!.map((m) => m.id), ['inline', 'linked', 'manga']);
    await expectLater(repo.addSource(_market), throwsA(isA<SeanimeSourceException>()));
    await expectLater(
      repo.addSource('https://example.com/nothing.json'),
      throwsA(isA<SeanimeSourceException>()),
    );
  });

  test('extensions install from inline or linked code, and only runnable kinds', () async {
    final repo = make();
    final source = await repo.addSource(_market);
    final listed = repo.manifests[_market]!;

    await repo.install(source, listed[0]);
    await repo.install(source, listed[1]);
    await expectLater(repo.install(source, listed[2]), throwsA(isA<SeanimeSourceException>()));

    expect(repo.installed.keys, ['seanime:inline', 'seanime:linked']);
    expect(published.last.map((p) => p.packageName), ['seanime:inline', 'seanime:linked']);
    final provider = published.last.first as SeanimeProvider;
    expect(await repo.code(provider.installed), _code);
    expect(repo.working, isEmpty);

    repo.setEnabled(false);
    expect(published.last, isEmpty);
    repo.setEnabled(true);
    expect(published.last, hasLength(2));
  });

  test('an update keeps the settings; a new form asks for one save, as in Seanime', () async {
    final repo = make();
    final source = await repo.addSource(_market);
    await repo.install(source, repo.manifests[_market]![1]);
    await repo.setPreferences('seanime:linked', {'domain': 'b.to'});
    expect(repo.installed['seanime:linked']!.effectivePrefs, {'domain': 'b.to'});

    web[_market] = jsonEncode([_manifest('linked', version: '1.1.0')]);
    expect(await repo.refresh(), 1);
    await repo.update('seanime:linked');
    expect(repo.installed['seanime:linked']!.manifest.version, '1.1.0');
    expect(repo.installed['seanime:linked']!.prefs, {'domain': 'b.to'});
    expect(repo.updates(), isEmpty);

    expect(repo.installed['seanime:linked']!.needsSetup, isFalse);

    web[_market] = jsonEncode([_manifest('linked', version: '2.0.0', configVersion: 2)]);
    await repo.refresh();
    await repo.update('seanime:linked');
    final updated = repo.installed['seanime:linked']!;
    expect(updated.prefs, {'domain': 'b.to'}, reason: 'what was typed is not lost');
    expect(updated.configOutdated, isTrue);
    expect(updated.needsSetup, isTrue, reason: 'Seanime: "user config is incompatible"');

    // Saved again - an emptied field takes its default, as Seanime saves it.
    await repo.setPreferences('seanime:linked', {'domain': '', 'stale': 'x'});
    final saved = repo.installed['seanime:linked']!;
    expect(saved.prefs, {'domain': 'a.to'});
    expect(saved.prefsVersion, 2);
    expect(saved.needsSetup, isFalse);
  });

  test('what was set up is read back on the next launch', () async {
    final first = make();
    final source = await first.addSource(_market);
    await first.install(source, first.manifests[_market]![1]);
    first
      ..setIncludeDub(true)
      ..setEnabled(true);
    await first.setPreferences('seanime:linked', {'domain': 'c.to'});
    await first.idle;

    published.clear();
    final second = make();
    await second.loaded;
    expect(second.sources.single.url, _market);
    expect(second.includeDub, isTrue);
    expect(second.installed['seanime:linked']!.prefs, {'domain': 'c.to'});
    expect(second.installed['seanime:linked']!.prefsVersion, 1,
        reason: 'the form version the settings were saved for');
    expect(published.last.single.packageName, 'seanime:linked');
  });

  test('removing a source takes its extensions and their files along', () async {
    final repo = make();
    final source = await repo.addSource(_market);
    await repo.install(source, repo.manifests[_market]![1]);
    final codeDir = Directory('${root.path}/code');
    expect(codeDir.listSync(), hasLength(1));

    await repo.removeSource(_market);
    expect(repo.sources, isEmpty);
    expect(repo.installed, isEmpty);
    expect(published.last, isEmpty);
    expect(codeDir.listSync(), isEmpty);
  });

  test('without an AniList login, browsing asks for it', () async {
    loggedIn = false;
    final repo = make();
    final source = await repo.addSource(_market);
    await repo.install(source, repo.manifests[_market]![1]);
    final provider = published.last.single;
    await expectLater(provider.getHome(), throwsA(isA<SeanimeLoginRequired>()));
    await expectLater(provider.search('frieren'), throwsA(isA<SeanimeLoginRequired>()));
  });

  test('a payload declares its Provider as Seanime runs it, however written', () {
    for (final code in [
      'class Provider { }',
      'var Provider = class { };',
      ';(globalThis as any).Provider = ProviderImpl',
      'globalThis.Provider=Impl;',
      'function Provider() {}',
    ]) {
      expect(SeanimeRepository.declaresProvider(code), isTrue, reason: code);
    }
    for (final code in ['class ProviderImpl {}', 'if (Provider == null) {}', 'const x = 1;']) {
      expect(SeanimeRepository.declaresProvider(code), isFalse, reason: code);
    }
  });
}
