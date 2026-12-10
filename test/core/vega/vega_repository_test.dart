/// What the person does with Vega sources: add one by shortcode, install a
/// provider from it, find it published (and still there after a restart),
/// update it, switch Vega off, and remove the source with its providers.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/extensions/base_provider.dart';
import 'package:skystream/core/vega/vega_provider.dart';
import 'package:skystream/core/vega/vega_repository.dart';
import 'package:skystream/core/vega/vega_source.dart';

const _base =
    'https://raw.githubusercontent.com/Zenda-Cross/vega-providers/refs/heads/main';

void main() {
  late Directory root;
  late Map<String, String> site;
  late List<String> fetched;
  late List<List<SkyStreamProvider>> published;

  setUp(() async {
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
    fetch: (url, {fresh = false}) async {
      fetched.add(url);
      final path = url.split('?').first;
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
}
