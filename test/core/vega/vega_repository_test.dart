/// What the person does with Vega sources: add one by shortcode, install a
/// provider from it, find it published (and still there after a restart),
/// update it, switch Vega off, and remove the source with its providers.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/extensions/base_provider.dart';
import 'package:skystream/core/vega/vega_provider.dart';
import 'package:skystream/core/vega/vega_repository.dart';
import 'package:skystream/core/vega/vega_runtime.dart';
import 'package:skystream/core/vega/vega_settings.dart';
import 'package:skystream/core/vega/vega_source.dart';

/// Answers each provider's settings schema from [schemas], by provider id.
class _SchemaRuntime implements VegaRuntime {
  _SchemaRuntime(this.schemas);
  final Map<String, Object?> schemas;
  final asked = <String>[];

  @override
  Future<VegaRunResult> run({
    required String code,
    required String providerId,
    required String source,
    String? exportName,
    List<String> resolve = const [],
    Map<String, dynamic> args = const {},
    VegaProviderState state = const VegaProviderState(),
    Map<String, dynamic> baseUrls = const {},
    Duration timeout = VegaRuntime.defaultTimeout,
    bool personWaiting = false,
  }) async {
    asked.add('$providerId:$exportName:$personWaiting');
    final schema = schemas[providerId];
    if (schema is Exception) return VegaRunResult(state: state, error: '$schema');
    return VegaRunResult(value: schema, state: state);
  }

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _base =
    'https://raw.githubusercontent.com/Zenda-Cross/vega-providers/refs/heads/main';

void main() {
  late Directory root;
  late Map<String, String> site;
  late List<String> fetched;
  late List<List<SkyStreamProvider>> published;
  late Map<String, int> failOnce;
  VegaRuntime? runtime;

  setUp(() async {
    VegaRepository.retryDelay = Duration.zero;
    failOnce = {};
    runtime = null;
    root = await Directory.systemTemp.createTemp('vega_repo_test');
    fetched = [];
    published = [];
    site = {
      '$_base/manifest.json': '''[
        {"display_name": "VMovies", "value": "vega", "version": "1.0", "icon": "", "type": "global", "disabled": false},
        {"display_name": "Elsewhere", "value": "moved", "version": "1.0", "path": "other/moved"}
      ]''',
      for (final module in ['catalog', 'posts', 'meta', 'stream', 'episodes'])
        '$_base/dist/vega/$module.js': '/* vega $module */',
      for (final module in ['catalog', 'posts', 'meta'])
        '$_base/other/moved/$module.js': '/* moved $module */',
    };
  });

  tearDown(() async {
    if (root.existsSync()) await root.delete(recursive: true);
  });

  VegaRepository open() => VegaRepository(
    root: () async => root,
    publish: published.add,
    runtime: runtime,
    fetch: (url, {fresh = false}) async {
      fetched.add(url);
      final path = url.split('?').first;
      // A network that drops the next N requests for this file.
      final drops = failOnce[path] ?? 0;
      if (drops > 0) {
        failOnce[path] = drops - 1;
        throw const SocketException('Connection reset by peer');
      }
      final body = site[path];
      if (body == null) throw HttpException('404 $path');
      return body;
    },
  );

  Future<VegaRepository> started() async {
    final repository = open()..start();
    await repository.loaded;
    return repository;
  }

  test('nothing saved still answers the extension manager', () async {
    final repository = await started();
    addTearDown(repository.dispose);
    expect(published.single, isEmpty);
  });

  test('a source is added, a provider installed and published', () async {
    final repository = await started();
    addTearDown(repository.dispose);

    final source = await repository.addSource('Zenda-Cross');
    expect(source.key, 'Zenda-Cross');
    expect(fetched.single, startsWith('$_base/manifest.json?t='));
    final entries = repository.manifests['Zenda-Cross']!;
    expect(entries.map((e) => e.value), ['vega', 'moved']);

    await expectLater(
      repository.addSource('@Zenda-Cross'),
      throwsA(isA<VegaSourceException>()),
      reason: 'the same source twice',
    );

    await repository.install(source, entries.first);
    final provider = published.last.single as VegaProvider;
    expect(provider.packageName, 'vega:Zenda-Cross/vega');
    expect(provider.name, 'VMovies');
    final plugin = repository.installed[provider.packageName]!;
    expect(plugin.modules, containsAll(['catalog', 'posts', 'meta', 'stream', 'episodes']));
    expect(plugin.modules, isNot(contains('settings')));
    expect(await repository.code(plugin, 'meta'), '/* vega meta */');
    expect(await repository.code(plugin, 'settings'), isNull);
  });

  test('a provider missing a module every provider needs is refused', () async {
    final repository = await started();
    addTearDown(repository.dispose);
    final source = await repository.addSource('Zenda-Cross');
    await expectLater(
      repository.install(source, repository.manifests[source.key]!.last),
      throwsA(predicate((e) => '$e'.contains('stream'))),
    );
    expect(repository.installed, isEmpty);
    expect(repository.working, isEmpty);
    expect(
      fetched.any((url) => url.startsWith('$_base/other/moved/meta.js')),
      isTrue,
      reason: "files come from the manifest's path",
    );
  });

  test('what was installed is there after a restart', () async {
    final first = await started();
    final source = await first.addSource('Zenda-Cross');
    await first.install(source, first.manifests[source.key]!.first);
    first.dispose();

    final again = await started();
    addTearDown(again.dispose);
    expect(again.sources.single.key, 'Zenda-Cross');
    expect(published.last.single.packageName, 'vega:Zenda-Cross/vega');
    final plugin = again.installed.values.single;
    expect(await again.code(plugin, 'stream'), '/* vega stream */');
  });

  test('a newer version is offered and installed', () async {
    final repository = await started();
    addTearDown(repository.dispose);
    final source = await repository.addSource('Zenda-Cross');
    await repository.install(source, repository.manifests[source.key]!.first);
    final before = published.last.single;

    expect(await repository.refresh(), 0);
    site['$_base/manifest.json'] =
        '[{"display_name": "VMovies", "value": "vega", "version": "1.1"}]';
    site['$_base/dist/vega/stream.js'] = '/* vega stream 1.1 */';
    expect(await repository.refresh(), 1);
    final id = repository.updates().keys.single;

    await repository.update(id);
    expect(repository.updates(), isEmpty);
    expect(repository.installed[id]!.entry.version, '1.1');
    expect(
      await repository.code(repository.installed[id]!, 'stream'),
      '/* vega stream 1.1 */',
    );
    expect(published.last.single, isNot(same(before)), reason: 'a new version, a new provider');
  });

  test('switching Vega off unpublishes it; on, the same provider returns', () async {
    final repository = await started();
    addTearDown(repository.dispose);
    final source = await repository.addSource('Zenda-Cross');
    await repository.install(source, repository.manifests[source.key]!.first);
    final provider = published.last.single;

    repository.setEnabled(false);
    expect(published.last, isEmpty);
    repository.setEnabled(true);
    expect(published.last.single, same(provider), reason: "Home needn't reload");
  });

  test('a manifest that does not load is reported, not fatal', () async {
    final repository = await started();
    addTearDown(repository.dispose);
    await expectLater(
      repository.addSource('https://example.com/nothing'),
      throwsA(isA<VegaSourceException>()),
    );
    expect(repository.sources, isEmpty);

    final source = await repository.addSource('Zenda-Cross');
    site.remove('$_base/manifest.json');
    await repository.refresh();
    expect(repository.manifestErrors[source.key], isNotNull);
    expect(repository.sources, hasLength(1));
  });

  test('removing a source removes its providers and their files', () async {
    final repository = await started();
    addTearDown(repository.dispose);
    final source = await repository.addSource('Zenda-Cross');
    await repository.install(source, repository.manifests[source.key]!.first);
    expect(Directory('${root.path}/code').listSync(), isNotEmpty);

    await repository.removeSource(source.key);
    expect(repository.sources, isEmpty);
    expect(repository.installed, isEmpty);
    expect(published.last, isEmpty);
    expect(Directory('${root.path}/code').listSync(), isEmpty);
  });

  test('the site addresses load, are shared and cached', () async {
    final repository = await started();
    addTearDown(repository.dispose);
    final source = await repository.addSource('Zenda-Cross');
    site['$_base/urls.json'] =
        '{"vega": {"name": "VMovies", "url": "https://vega.example"}}';

    // Two providers asking at once share one request, and both get answers:
    // a loader that waited on itself once hung every Home row forever.
    final both = await Future.wait([
      repository.baseUrls(source),
      repository.baseUrls(source),
    ]).timeout(const Duration(seconds: 5));
    expect(both.first['vega'], {'name': 'VMovies', 'url': 'https://vega.example'});
    expect(identical(both.first, both.last), isTrue);
    expect(fetched.where((url) => url.contains('urls.json')), hasLength(1));

    final again = await repository
        .baseUrls(source)
        .timeout(const Duration(seconds: 5));
    expect(again['vega'], isNotNull);
    expect(fetched.where((url) => url.contains('urls.json')), hasLength(1));
  });

  test('a source without site addresses still answers', () async {
    final repository = await started();
    addTearDown(repository.dispose);
    final source = await repository.addSource('Zenda-Cross');
    final urls = await repository
        .baseUrls(source)
        .timeout(const Duration(seconds: 5));
    expect(urls, isEmpty);
  });

  group('optional modules', () {
    test('"not found" is a provider without it; a dropped download is tried again', () async {
      site['$_base/dist/vega/settings.js'] = 'export const getSettingsSchema = () => []';
      failOnce['$_base/dist/vega/settings.js'] = 1;
      final repository = await started();
      addTearDown(repository.dispose);
      final source = await repository.addSource('Zenda-Cross');
      await repository.install(source, repository.manifests[source.key]!.first);
      final plugin = repository.installed.values.single;
      expect(plugin.modules, contains('settings'));
      expect(
        fetched.where((url) => url.startsWith('$_base/dist/vega/settings.js')),
        hasLength(2),
      );
    });

    test('one that is there but never arrives fails the install, not the series', () async {
      failOnce['$_base/dist/vega/episodes.js'] = 2;
      final repository = await started();
      addTearDown(repository.dispose);
      final source = await repository.addSource('Zenda-Cross');
      await expectLater(
        repository.install(source, repository.manifests[source.key]!.first),
        throwsA(predicate((e) => '$e'.contains('episodes.js'))),
      );
      expect(repository.installed, isEmpty);
    });

    test('what counts as absent', () {
      expect(VegaRepository.moduleAbsent(const HttpException('404 x')), isTrue);
      expect(VegaRepository.moduleAbsent(const FormatException('empty file')), isTrue);
      expect(VegaRepository.moduleAbsent(const SocketException('reset')), isFalse);
      expect(VegaRepository.moduleAbsent(TimeoutException('slow')), isFalse);
    });
  });

  test("the gear: a real settings module's fields, else the manifest's word", () async {
    // a: fields, not declared (anikoto's case)   b: declared, empty schema
    // c: declared, schema throws                 e: not declared, throws
    // d: declared, no settings file at all       f: a page served as settings.js
    // g: a settings file without getSettingsSchema   h: nothing to configure
    site['$_base/manifest.json'] = '''[
      {"display_name": "A", "value": "a", "version": "1.0"},
      {"display_name": "B", "value": "b", "version": "1.0", "hasSettings": true},
      {"display_name": "C", "value": "c", "version": "1.0", "hasSettings": true},
      {"display_name": "D", "value": "d", "version": "1.0", "hasSettings": true},
      {"display_name": "E", "value": "e", "version": "1.0"},
      {"display_name": "F", "value": "f", "version": "1.0"},
      {"display_name": "G", "value": "g", "version": "1.0"},
      {"display_name": "H", "value": "h", "version": "1.0"}
    ]''';
    const ids = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];
    for (final p in ids) {
      for (final m in ['catalog', 'posts', 'meta', 'stream']) {
        site['$_base/dist/$p/$m.js'] = '/* $p $m */';
      }
      if ('abce'.contains(p)) {
        site['$_base/dist/$p/settings.js'] =
            '// @vega-provider $p\nexports.getSettingsSchema = () => [];';
      }
    }
    site['$_base/dist/f/settings.js'] =
        '<!DOCTYPE html><html><body>Page not found</body></html>';
    site['$_base/dist/g/settings.js'] = 'exports.somethingElse = 1;';
    final schemas = _SchemaRuntime({
      'vega:Zenda-Cross/a': [
        {'key': 'q', 'type': 'toggle', 'label': 'Q'},
      ],
      'vega:Zenda-Cross/b': <Object>[],
      'vega:Zenda-Cross/c': Exception('site down'),
      'vega:Zenda-Cross/e': Exception('site down'),
    });
    runtime = schemas;
    final repository = await started();
    addTearDown(() async {
      repository.dispose();
      await repository.closed;
    });
    final source = await repository.addSource('Zenda-Cross');
    for (final entry in repository.manifests[source.key]!) {
      await repository.install(source, entry);
    }
    VegaInstalled plugin(String p) => repository.installed['vega:Zenda-Cross/$p']!;
    Map<String, bool> gears() => {for (final p in ids) p: repository.offersSettings(plugin(p))};

    expect(plugin('f').modules, isNot(contains('settings')), reason: 'a page is not code');
    expect(plugin('g').modules, isNot(contains('settings')), reason: 'no getSettingsSchema');
    expect(plugin('h').modules, isNot(contains('settings')));
    expect(repository.installed, hasLength(8), reason: 'installing still works for all');

    // Not asked yet: the manifest's word, where there is a module to open.
    expect(gears(), {
      'a': false, 'b': true, 'c': true, 'd': false,
      'e': false, 'f': false, 'g': false, 'h': false,
    });

    var notified = 0;
    repository.addListener(() => notified++);
    await repository.learnSettings();
    expect(gears(), {
      'a': true, // its schema has a field: it really has settings
      'b': false, // declared, but nothing on the screen
      'c': true, // declared and unreadable: the dialog shows the error
      'd': false, 'e': false, 'f': false, 'g': false, 'h': false,
    });
    expect(notified, greaterThanOrEqualTo(2), reason: 'a and b changed on screen');
    expect(schemas.asked, hasLength(4));
    expect(schemas.asked.every((a) => a.endsWith(':getSettingsSchema:false')), isTrue,
        reason: 'the background check puts no bot check in front of anyone');

    await repository.learnSettings();
    expect(schemas.asked, hasLength(4), reason: 'once per version');
  });

  test('looksLikeVegaModule and isVegaSettingsModule', () {
    expect(looksLikeVegaModule('// @vega-provider x\n"use strict";'), isTrue);
    expect(looksLikeVegaModule('\uFEFF  /* x */'), isTrue);
    expect(looksLikeVegaModule(''), isFalse);
    expect(looksLikeVegaModule('  <!doctype html><html>'), isFalse);
    expect(looksLikeVegaModule('404: Not Found'), isFalse);
    expect(looksLikeVegaModule('Not Found'), isFalse);
    expect(isVegaSettingsModule('exports.getSettingsSchema=()=>[]'), isTrue);
    expect(isVegaSettingsModule('exports.getPosts=()=>[]'), isFalse);
    expect(isVegaSettingsModule('<html>getSettingsSchema</html>'), isFalse);
  });
}
