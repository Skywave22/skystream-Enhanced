/// Aniyomi's repository against a fake network and a fake engine: what an
/// index reads as, what installing saves, what comes back on the next launch,
/// what the toggle and removal do, and what the engine's events change.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/aniyomi/aniyomi_engine_host.dart';
import 'package:skystream/core/aniyomi/aniyomi_models.dart';
import 'package:skystream/core/aniyomi/aniyomi_repository.dart';
import 'package:skystream/core/domain/entity/multimedia_item.dart';
import 'package:skystream/core/extensions/base_provider.dart';
import 'package:skystream/core/extensions/extension_manager.dart';
import 'package:skystream/core/network/dio_client_provider.dart';

const _repoUrl = 'https://repo.test/index.min.json';
const _internalName = 'aniyomi.test.ext';

/// Serves one Aniyomi index and the `.apk` it lists; [failIndex] makes the
/// index fail, and every `raw.githubusercontent.com` address fails, so the
/// jsDelivr mirror has something to fall back from.
class _FakeIndex implements HttpClientAdapter {
  final List<String> requested = [];
  bool failIndex = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final url = options.uri.toString();
    requested.add(url);
    if (options.uri.host == 'raw.githubusercontent.com') {
      return ResponseBody.fromString('down', 500);
    }
    if (url == 'https://pb.test/index.pb') {
      return ResponseBody.fromBytes(gzip.encode(_yuzonoLikeIndex()), 200);
    }
    if (url.endsWith('/repo.json')) {
      // A repository card, as yuzono's: its name and site, and the
      // protobuf index it names (the JSON one beside it is read first).
      return ResponseBody.fromString(
        jsonEncode({
          'index_v2': 'https://card.test/index.pb',
          'meta': {
            'name': 'Yūzōnō',
            'shortName': 'Yū',
            'website': 'https://yuzono.github.io',
          },
        }),
        200,
      );
    }
    if (url.endsWith('/index.min.json')) {
      if (failIndex) return ResponseBody.fromString('down', 500);
      return ResponseBody.fromString(
        jsonEncode([
          {
            'pkg': _internalName,
            'name': 'Aniyomi: Test Ext',
            'apk': 'test-1.0.0.apk',
            'lang': 'en',
            'code': 7,
            'version': '14.7',
            'nsfw': 0,
            'torrent': 1,
            'sources': [
              {'name': 'TestSource', 'lang': 'en', 'id': '8542735178285060053', 'baseUrl': 'https://test.site'},
              {'name': 'TestSource ES', 'lang': 'es', 'id': 2},
            ],
          },
        ]),
        200,
      );
    }
    if (url.endsWith('.apk')) {
      return ResponseBody.fromString('PK fake jar bytes', 200);
    }
    return ResponseBody.fromString('not found', 404);
  }

  @override
  void close({bool force = false}) {}
}

/// A protobuf field: the tag, then a varint or length-delimited payload.
List<int> _pb(int field, Object value) {
  List<int> varint(BigInt v) {
    final out = <int>[];
    var rest = v;
    do {
      var byte = (rest & BigInt.from(0x7f)).toInt();
      rest = rest >> 7;
      if (rest > BigInt.zero) byte |= 0x80;
      out.add(byte);
    } while (rest > BigInt.zero);
    return out;
  }

  if (value is int || value is BigInt) {
    final v = value is BigInt ? value : BigInt.from(value as int);
    return [...varint(BigInt.from(field << 3)), ...varint(v)];
  }
  final bytes = value is String ? utf8.encode(value) : value as List<int>;
  return [
    ...varint(BigInt.from((field << 3) | 2)),
    ...varint(BigInt.from(bytes.length)),
    ...bytes,
  ];
}

/// yuzono's `index.pb` in miniature, laid out as the real one is.
List<int> _yuzonoLikeIndex() => [
  ..._pb(1, 'Yūzōnō'),
  ..._pb(2, 'Yū'),
  ..._pb(3, 'cbec121aa82e'),
  ..._pb(4, [..._pb(1, 'https://yuzono.github.io'), ..._pb(2, 'https://discord.gg/x')]),
  ..._pb(101, [
    ..._pb(1, [
      ..._pb(1, 'AnimeOnsen'),
      ..._pb(2, 'eu.kanade.tachiyomi.animeextension.all.animeonsen'),
      ..._pb(3, [..._pb(1, 'https://cdn.test/animeonsen.apk'), ..._pb(2, 'https://cdn.test/icon.png')]),
      ..._pb(4, '16'),
      ..._pb(5, 12),
      ..._pb(6, '16.12'),
      ..._pb(7, 3),
      ..._pb(8, 1),
      ..._pb(9, [
        ..._pb(1, BigInt.parse('9033626646636195598')),
        ..._pb(2, 'AnimeOnsen'),
        ..._pb(3, 'all'),
        ..._pb(4, 'https://www.animeonsen.xyz'),
      ]),
    ]),
  ]),
];

/// An engine host whose events the test sends and whose calls are recorded;
/// nothing ever starts by itself.
class _FakeHost implements AniyomiEngineHost {
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final loaded = <String>[];
  final unloaded = <String>[];
  final forgotten = <String>[];
  final actions = <({
    int session,
    int node,
    String action,
    Object? value,
    String? sourceName,
    String? sourceLang,
  })>[];

  /// What [listProviders] answers.
  List<Map<String, Object?>> providers = const [];

  /// What [uiAction] answers.
  Map<String, dynamic> answer = const {};

  /// Where [download] saves, so an engine-side install has a file to find.
  String? saveTo;

  /// When set, [loadJar] fails with it — the engine is not on this device.
  Object? loadFailure;

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  void send(Map<String, dynamic> event) => _events.add(event);

  @override
  Future<int> loadJar(String jarUrl) async {
    loaded.add(jarUrl);
    final failure = loadFailure;
    if (failure != null) throw failure;
    return 42;
  }

  @override
  Future<List<Map<String, dynamic>>> listProviders(String jarUrl) async => providers;

  @override
  Future<Map<String, dynamic>> uiAction(
    int session,
    int node,
    String action, [
    Object? value,
    String? sourceName,
    String? sourceLang,
  ]) async {
    actions.add((
      session: session,
      node: node,
      action: action,
      value: value,
      sourceName: sourceName,
      sourceLang: sourceLang,
    ));
    return answer;
  }

  @override
  Future<void> download(String jarUrl, Map<String, dynamic> item) async {
    final to = saveTo;
    if (to != null) {
      await File('$to/${item['internalName']}.jar').writeAsBytes([1, 2, 3]);
    }
  }

  @override
  Future<void> unloadJar(String jarUrl, {bool forget = false}) async {
    unloaded.add(jarUrl);
    if (forget) forgotten.add(jarUrl);
  }

  @override
  Future<void> openSource(int sourceId, int node) async {}

  @override
  Future<void> navigate(int page, Map<String, dynamic> details) async {}

  @override
  Future<void> closeUi(int session, {bool force = false}) async {}

  @override
  Future<void> typeText(int session, int node, String text) async {}

  @override
  Future<void> dispose() async {}
}

/// No JS plugins, but the real handling of other extension systems' providers.
class _NoopExtensionManager extends ExtensionManager {
  @override
  List<SkyStreamProvider> build() => const <SkyStreamProvider>[];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late _FakeIndex network;
  late _FakeHost host;

  setUp(() {
    support = Directory.systemTemp.createTempSync('aniyomi_repository_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => support.path,
    );
    network = _FakeIndex();
    host = _FakeHost();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (support.existsSync()) support.deleteSync(recursive: true);
  });

  ProviderContainer boot() {
    final container = ProviderContainer(
      overrides: [
        dioClientProvider.overrideWithValue(Dio()..httpClientAdapter = network),
        extensionManagerProvider.overrideWith(_NoopExtensionManager.new),
        aniyomiEngineHostProvider.overrideWithValue(host),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// The repository of a fresh launch, with everything it had saved read back.
  Future<({ProviderContainer container, AniyomiRepository repo})> launch() async {
    final container = boot();
    final repo = container.read(aniyomiRepositoryProvider);
    await repo.loaded;
    return (container: container, repo: repo);
  }

  Future<AnPluginInfo> addPlugin(AniyomiRepository repo) async {
    await repo.addRepository(_repoUrl);
    return repo.repositories.single.plugins.single;
  }

  test('a fresh launch ships no repository of its own', () async {
    final (:container, :repo) = await launch();

    expect(repo.repositories, isEmpty, reason: 'the person adds their own');
    expect(repo.installed, isEmpty);
    expect(network.requested, isEmpty, reason: 'nothing is fetched behind their back');
    expect(container.read(extensionManagerProvider), isEmpty);
  });

  test('the first launch after upgrading drops the seeded index and stale gears', () async {
    final first = await launch();
    final plugin = await addPlugin(first.repo);
    await first.repo.installPluginFromUrl(plugin);
    await pumpEventQueue();

    // What an older build left: the index it seeded beside the person's own,
    // a gear saved for every ConfigurableAnimeSource, and no migration mark.
    final root = (await AniyomiPaths.root()).path;
    final repositories = File('$root/repositories.json');
    repositories.writeAsStringSync(jsonEncode([
      ...(jsonDecode(repositories.readAsStringSync()) as List),
      {'url': legacySeededAniyomiRepositoryUrl, 'name': 'Jellyfin, Stremio, and Torbox', 'plugins': <Object?>[]},
    ]));
    final installed = File('$root/installed.json');
    final saved = (jsonDecode(installed.readAsStringSync()) as List).cast<Map<String, dynamic>>();
    for (final entry in saved) {
      entry['hasSettings'] = true;
    }
    installed.writeAsStringSync(jsonEncode(saved));
    File('$root/config.json').writeAsStringSync(jsonEncode({'enabled': true}));

    final (:container, :repo) = await launch();
    expect(repo.repositories.map((r) => r.url), [_repoUrl], reason: "the person's own stays");
    expect(repo.installed[_internalName]!.hasSettings, isNull,
        reason: 'unknown until the engine probes the screen again');
    expect(repo.installed, hasLength(1), reason: 'what they installed is theirs');
    final config = jsonDecode(File('$root/config.json').readAsStringSync()) as Map;
    expect(config['migrationV2'], isTrue);
  });

  test('the toggle keeps the migration mark, so a re-added index stays', () async {
    final first = await launch();
    first.repo.setEnabled(false);
    await pumpEventQueue();

    // The person adds that index on purpose after the migration ran.
    final root = (await AniyomiPaths.root()).path;
    File('$root/repositories.json').writeAsStringSync(jsonEncode([
      {'url': legacySeededAniyomiRepositoryUrl, 'name': 'Secozzi', 'plugins': <Object?>[]},
    ]));

    final (:container, :repo) = await launch();
    expect(repo.enabled, isFalse);
    expect(repo.repositories.single.url, legacySeededAniyomiRepositoryUrl);
  });

  test('adding a repository reads its index and lists its plugins', () async {
    final (:container, :repo) = await launch();
    final plugin = await addPlugin(repo);

    final repository = repo.repositories.single;
    expect(repository.error, isNull);
    expect(repository.name, 'repo.test');
    expect(plugin.internalName, _internalName);
    expect(plugin.name, 'Test Ext', reason: "Aniyomi's own prefix is stripped");
    expect(plugin.version, 7);
    expect(plugin.versionLabel, '14.7', reason: "the author's version is shown");
    expect(plugin.languages, ['en', 'es'], reason: "each source's language");
    expect(plugin.url, 'https://repo.test/apk/test-1.0.0.apk');
    expect(plugin.iconUrl, 'https://repo.test/icon/$_internalName.png');
    expect(plugin.description, 'TestSource, TestSource ES');
    expect(plugin.torrent, isTrue);
    expect(plugin.nsfw, isFalse);
    expect(plugin.sources.first.baseUrl, 'https://test.site');
    expect(plugin.sources.first.id, '8542735178285060053');

    // The external source that was expected at launch has now reported.
    expect(container.read(extensionManagerProvider.notifier).hasPendingExternalSources(), isFalse);
  });

  test("a repo.json card is followed to its index, with the repository's name", () async {
    final (:container, :repo) = await launch();
    final repository = await repo.addRepository('https://card.test/repo.json');

    expect(repository.error, isNull);
    expect(repository.name, 'Yūzōnō', reason: 'its full name, not the short one');
    expect(repository.website, 'https://yuzono.github.io');
    expect(repository.plugins.single.internalName, _internalName);
    expect(network.requested, contains('https://card.test/index.min.json'));

    // What was read comes back on the next launch, the new details included.
    final again = await launch();
    final saved = again.repo.repositories.single;
    expect(saved.website, 'https://yuzono.github.io');
    expect(saved.plugins.single.torrent, isTrue);
    expect(saved.plugins.single.sources, hasLength(2));
  });

  test("a protobuf index: the repository's name and site, each extension's rating and sources", () async {
    final (:container, :repo) = await launch();
    final repository = await repo.addRepository('https://pb.test/index.pb');

    expect(repository.name, 'Yūzōnō', reason: 'field 1 is the name, 2 the short one');
    expect(repository.description, isNull);
    expect(repository.website, 'https://yuzono.github.io');
    final plugin = repository.plugins.single;
    expect(plugin.name, 'AnimeOnsen');
    expect(plugin.version, 12);
    expect(plugin.versionLabel, '16.12');
    expect(plugin.nsfw, isTrue, reason: 'content rating 3');
    expect(plugin.torrent, isTrue);
    expect(plugin.description, isNull, reason: 'its one source is itself');
    expect(plugin.languages, ['all']);
    final source = plugin.sources.single;
    expect(source.baseUrl, 'https://www.animeonsen.xyz');
    expect(source.id, '9033626646636195598');
  });

  test('the index details survive a save', () {
    const info = AnPluginInfo(
      internalName: 'x',
      name: 'X',
      url: 'https://r/x.apk',
      repositoryUrl: 'https://r/index.min.json',
      versionName: '16.12',
      nsfw: true,
      sources: [AnSourceInfo(name: 'X', lang: 'all', baseUrl: 'https://x.site')],
    );
    final back = AnPluginInfo.fromJson(info.toJson(), info.repositoryUrl);
    expect(back.versionLabel, '16.12');
    expect(back.nsfw, isTrue);
    expect(back.torrent, isFalse);
    expect(back.sources.single.baseUrl, 'https://x.site');
  });

  test('a repository that cannot be read says so and is kept', () async {
    network.failIndex = true;
    final (:repo, :container) = await launch();
    await expectLater(repo.addRepository(_repoUrl), throwsA(isA<Exception>()));

    expect(repo.repositories.single.error, isNotNull);
    expect(repo.repositories.single.plugins, isEmpty);
    // Answered even on the failure path: nothing waits on it forever.
    expect(container.read(extensionManagerProvider.notifier).hasPendingExternalSources(), isFalse);
  });

  test('a raw.githubusercontent index falls back to its jsDelivr mirror', () async {
    final launched = await launch();
    final repo = launched.repo;
    await repo.addRepository('https://raw.githubusercontent.com/owner/repo/master/index.min.json');

    expect(
      network.requested,
      contains('https://cdn.jsdelivr.net/gh/owner/repo@master/index.min.json'),
    );
    expect(repo.repositories.single.plugins, hasLength(1));
  });

  test("installing saves the jar under Aniyomi's folder and publishes it", () async {
    final (:container, :repo) = await launch();
    final plugin = await addPlugin(repo);

    await repo.installPluginFromUrl(plugin);

    final installed = repo.installed[plugin.internalName]!;
    expect(installed.filePath, startsWith('${support.path}/extensions/aniyomi/'));
    expect(installed.filePath, endsWith('.jar'));
    final file = File(installed.filePath);
    expect(file.existsSync(), isTrue);
    expect(file.readAsBytesSync(), isNotEmpty);
    // The engine has not said what it registers yet: one placeholder, so it
    // lists as installed and can be run.
    expect(installed.providers.single.name, 'Test Ext');
    // It must list under every Home filter and offer a home page, so picking
    // it attempts a load and Home reports the engine instead of an empty
    // screen.
    expect(installed.providers.single.hasMainPage, isTrue);

    final published = container.read(extensionManagerProvider);
    expect(published.single.packageName, 'aniyomi:$_internalName/Test Ext');
    expect(
      published.single.supportedTypes,
      {
        ProviderType.anime,
        ProviderType.movie,
        ProviderType.series,
        ProviderType.livestream,
      },
    );
  });

  test('a placeholder an older build saved lists like a fresh install', () async {
    final first = await launch();
    final plugin = await addPlugin(first.repo);
    await first.repo.installPluginFromUrl(plugin);

    // What older builds wrote to disk: no types and no home — which hid the
    // install behind a Home filter and left an empty screen when it was picked.
    final file = File('${(await AniyomiPaths.root()).path}/installed.json');
    final saved =
        (jsonDecode(file.readAsStringSync()) as List).cast<Map<String, dynamic>>();
    for (final entry in saved) {
      for (final provider
          in (entry['providers'] as List).cast<Map<String, dynamic>>()) {
        provider
          ..['types'] = <String>[]
          ..['sections'] = <String>[]
          ..['hasMainPage'] = false;
      }
    }
    file.writeAsStringSync(jsonEncode(saved));

    final (:container, :repo) = await launch();
    final upgraded = repo.installed[_internalName]!.providers.single;
    expect(upgraded.hasMainPage, isTrue);
    expect(upgraded.types, isNotEmpty);
    expect(
      container.read(extensionManagerProvider).single.supportedTypes,
      contains(ProviderType.anime),
    );
  });

  test('a jar the engine cannot load says so where Home shows it', () async {
    final (:container, :repo) = await launch();
    final plugin = await addPlugin(repo);
    await repo.installPluginFromUrl(plugin);
    host.loadFailure = Exception('no implementation found');

    final provider =
        container.read(extensionManagerProvider).single as AniyomiProvider;
    await expectLater(
      provider.getHome(),
      throwsA(
        predicate(
          (e) => e.toString().contains('Aniyomi engine unavailable'),
        ),
      ),
    );
  });

  test('what is installed and what was added are back on the next launch', () async {
    final first = await launch();
    final plugin = await addPlugin(first.repo);
    await first.repo.installPluginFromUrl(plugin);

    final (:container, :repo) = await launch();
    expect(repo.repositories.single.plugins, hasLength(1));
    final installed = repo.installed[_internalName]!;
    expect(File(installed.filePath).existsSync(), isTrue);
    expect(container.read(extensionManagerProvider).single.packageName, 'aniyomi:$_internalName/Test Ext');
  });

  test('removing takes the file, the provider, and the next launch with them', () async {
    final first = await launch();
    final plugin = await addPlugin(first.repo);
    await first.repo.installPluginFromUrl(plugin);
    final file = first.repo.installed[plugin.internalName]!.filePath;

    await first.repo.removePlugin(plugin.internalName);

    expect(first.repo.installed, isEmpty);
    expect(File(file).existsSync(), isFalse);
    // Once after the install had read it, once to remove it - and only the
    // removal forgets the engine's cached package.
    expect(host.unloaded, [plugin.url, plugin.url]);
    expect(host.forgotten, [plugin.url]);
    expect(first.container.read(extensionManagerProvider), isEmpty);

    final (:container, :repo) = await launch();
    expect(repo.installed, isEmpty);
    expect(container.read(extensionManagerProvider), isEmpty);
  });

  test('the toggle unpublishes, and comes back off on the next launch', () async {
    final first = await launch();
    final plugin = await addPlugin(first.repo);
    await first.repo.installPluginFromUrl(plugin);

    first.repo.setEnabled(false);
    expect(first.container.read(extensionManagerProvider), isEmpty);
    await pumpEventQueue();

    final (:container, :repo) = await launch();
    expect(repo.enabled, isFalse);
    expect(container.read(extensionManagerProvider), isEmpty);

    repo.setEnabled(true);
    expect(container.read(extensionManagerProvider), hasLength(1));
    // The toggle's save is fire-and-forget; let it land before the temp
    // directory this test runs in is torn down.
    await pumpEventQueue();
  });

  test("what the engine's jarLoaded and providersListed events say is what is installed",
      () async {
    final first = await launch();
    final plugin = await addPlugin(first.repo);
    await first.repo.installPluginFromUrl(plugin);

    host.send({'event': 'jarLoaded', 'channelId': 42, 'jarUrl': plugin.url});
    host.send({
      'event': 'providersListed',
      'channelId': 42,
      'providers': [
        {
          'name': 'RealSource',
          'mainUrl': 'https://real.test',
          'lang': 'en',
          'types': ['ANIME'],
          'hasMainPage': true,
          'sections': ['Latest'],
        },
      ],
    });
    await pumpEventQueue();

    // Adoption writes the jar's record to disk before it publishes, so wait
    // for the publish instead of guessing how many queue turns the write needs
    // while other test files compete for the disk.
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    bool adopted() {
      final list = first.container.read(extensionManagerProvider);
      return list.length == 1 && list.single.name == 'RealSource';
    }

    while (!adopted() && DateTime.now().isBefore(deadline)) {
      await pumpEventQueue(times: 2);
    }

    final installed = first.repo.installed[_internalName]!;
    expect(installed.providers.single.name, 'RealSource');
    final published = first.container.read(extensionManagerProvider);
    expect(published.single.name, 'RealSource');

    // And it is saved as such, for the next launch.
    final (:container, :repo) = await launch();
    expect(repo.installed[_internalName]!.providers.single.name, 'RealSource');
    expect(container.read(extensionManagerProvider).single.name, 'RealSource');
  });

  test('a selection follows the placeholder onto the real sources', () async {
    final first = await launch();
    final plugin = await addPlugin(first.repo);
    await first.repo.installPluginFromUrl(plugin);

    // The install published the placeholder the engine had not answered for
    // yet; that is what Home lands on.
    final placeholder = first.container.read(extensionManagerProvider).single;
    expect(placeholder.name, 'Test Ext');
    await first.container.read(activeProviderProvider.notifier).set(placeholder);
    await pumpEventQueue();

    host.send({'event': 'jarLoaded', 'channelId': 42, 'jarUrl': plugin.url});
    host.send({
      'event': 'providersListed',
      'channelId': 42,
      'providers': [
        {
          'name': 'RealSource',
          'mainUrl': 'https://real.test',
          'lang': 'en',
          'types': ['ANIME'],
          'hasMainPage': true,
          'sections': <String>[],
        },
      ],
    });

    SkyStreamProvider? active() => first.container.read(activeProviderProvider);
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (active()?.name != 'RealSource' && DateTime.now().isBefore(deadline)) {
      await pumpEventQueue(times: 2);
    }

    final selected = first.container.read(activeProviderProvider);
    expect(selected, isNotNull, reason: 'the selection survives the rename');
    expect(selected!.name, 'RealSource');
    expect(selected.mainUrl, 'https://real.test');
  });

  test("a plugin's settings read and write through the engine", () async {
    final first = await launch();
    final plugin = await addPlugin(first.repo);
    await first.repo.installPluginFromUrl(plugin);
    final installed = first.repo.installed[_internalName]!;

    host.answer = {
      'preferences': [
        {
          'key': 'drivePath',
          'title': 'Drive path',
          'type': 'editText',
          'value': '/old',
          'summary': '',
          'enabled': true,
        },
      ],
    };
    final prefs = await first.repo.fetchPreferences(installed);
    expect(prefs.single['key'], 'drivePath');
    expect(host.actions.last.action, 'preferences');

    host.answer = {
      'ok': true,
      'preferences': [
        {
          'key': 'drivePath',
          'title': 'Drive path',
          'type': 'editText',
          'value': '/new',
          'summary': '',
          'enabled': true,
        },
      ],
    };
    final after = await first.repo.setPluginPreference(installed, 'drivePath', '/new');
    expect(after.accepted, isTrue);
    expect(after.preferences.single['value'], '/new');
    final write = host.actions.last;
    expect(write.action, 'setPreference');
    expect((write.value as Map)['key'], 'drivePath');
    expect((write.value as Map)['value'], '/new');
    expect(write.sourceName, isNull, reason: 'no source named: the first');

    // A multi-language extension keeps settings per source: the one asked
    // for is the one read and written.
    const spanish = AnProviderInfo(name: 'Example', lang: 'es', hasSettings: true);
    await first.repo.fetchPreferences(installed, source: spanish);
    expect(host.actions.last.sourceName, 'Example');
    expect(host.actions.last.sourceLang, 'es');
    await first.repo.setPluginPreference(installed, 'drivePath', '/es', source: spanish);
    expect(host.actions.last.action, 'setPreference');
    expect(host.actions.last.sourceLang, 'es');

    // The extension's own check turned the value down: said, not hidden.
    host.answer = {
      'ok': false,
      'preferences': [
        {'key': 'drivePath', 'type': 'editText', 'value': '/new'},
      ],
    };
    final rejected = await first.repo.setPluginPreference(installed, 'drivePath', 'bad');
    expect(rejected.accepted, isFalse);
    expect(rejected.preferences.single['value'], '/new', reason: 'the stored value');
  });

  test('a provider call loads the jar once and addresses it by its channel', () async {
    final (:container, :repo) = await launch();
    final plugin = await addPlugin(repo);
    await repo.installPluginFromUrl(plugin);
    host.answer = {
      'items': [
        {'url': 'https://real.test/x', 'name': 'X', 'type': 'Anime'},
      ],
    };

    final provider = container.read(extensionManagerProvider).single as AniyomiProvider;
    final results = await provider.search('first');
    expect(results.single.title, 'X');
    expect(results.single.contentType, MultimediaContentType.anime);
    // Once by the install, to read what it registers, and released; once
    // by the first call.
    expect(host.loaded, [plugin.url, plugin.url], reason: 'loaded from its URL');
    expect(host.actions.single.session, 42, reason: "the jar's channel, not a hash code");
    expect(host.actions.single.action, 'search');
    expect(host.actions.single.value, 'first');

    await provider.search('second');
    expect(host.loaded, hasLength(2), reason: 'the second call reuses the channel');
    expect(host.actions, hasLength(2));
  });

  test('an engine-side install saves where the folder put it and takes what it lists', () async {
    final (:container, :repo) = await launch();
    final plugin = await addPlugin(repo);
    host.saveTo = '${support.path}/extensions/aniyomi';
    host.providers = const [
      {
        'name': 'EngineSource',
        'mainUrl': 'https://engine.test',
        'lang': 'en',
        'types': ['ANIME'],
        'hasMainPage': false,
        'sections': <String>[],
      },
    ];
    final folder = AniyomiDiskFolder(await AniyomiPaths.root());

    await repo.installPlugin(plugin, folder);

    final installed = repo.installed[plugin.internalName]!;
    expect(File(installed.filePath).readAsBytesSync(), isNotEmpty);
    expect(installed.providers.single.name, 'EngineSource');
    expect(installed.hasSettings, isFalse, reason: 'listed, and without settings');
    expect(container.read(extensionManagerProvider).single.name, 'EngineSource');
  });

  test('an engine-side install the engine lists nothing for stays unknown, not gearless', () async {
    final (:container, :repo) = await launch();
    final plugin = await addPlugin(repo);
    host.saveTo = '${support.path}/extensions/aniyomi';
    host.providers = const [];

    await repo.installPlugin(plugin, AniyomiDiskFolder(await AniyomiPaths.root()));

    expect(repo.installed[plugin.internalName]!.hasSettings, isNull,
        reason: 'asked again by learnUnknown; null hides the gear meanwhile');
  });

  test('an install whose file never arrives fails instead of pretending', () async {
    final launched = await launch();
    final repo = launched.repo;
    final plugin = await addPlugin(repo);
    // saveTo stays null: the engine downloads nothing.

    await expectLater(repo.installPlugin(plugin, AniyomiDiskFolder(await AniyomiPaths.root())),
        throwsA(isA<StateError>()));
    expect(repo.installed, isEmpty);
  });

  group('install reads the plugin at once', () {
    Map<String, Object?> source({required bool settings}) => {
      'name': 'Real Source',
      'lang': 'en',
      'mainUrl': 'https://real.test',
      'types': ['ANIME'],
      'hasSettings': settings,
    };

    test('its sources and its settings gear show without a first use', () async {
      final (:container, :repo) = await launch();
      final plugin = await addPlugin(repo);
      host.providers = [source(settings: true)];

      await repo.installPluginFromUrl(plugin);

      final installed = repo.installed[plugin.internalName]!;
      expect(installed.hasSettings, isTrue);
      expect(installed.providers.single.name, 'Real Source');
      // Read and let go again, keeping the engine's cached package.
      expect(host.loaded, [plugin.url]);
      expect(host.unloaded, [plugin.url]);
      expect(host.forgotten, isEmpty);
    });

    test('an extension without settings says so rather than staying unknown', () async {
      final (:container, :repo) = await launch();
      final plugin = await addPlugin(repo);
      host.providers = [source(settings: false)];
      await repo.installPluginFromUrl(plugin);
      expect(repo.installed[plugin.internalName]!.hasSettings, isFalse);

      // As the upgrade migration leaves it: same sources, answer cleared.
      repo.installed[plugin.internalName] = repo.installed[plugin.internalName]!
          .withSettings(null);
      await repo.learnPlugin(plugin.internalName);
      expect(repo.installed[plugin.internalName]!.hasSettings, isFalse);
    });

    test('an engine that cannot load it leaves the install in place', () async {
      final (:container, :repo) = await launch();
      final plugin = await addPlugin(repo);
      host.loadFailure = Exception('no engine');
      await repo.installPluginFromUrl(plugin);
      final installed = repo.installed[plugin.internalName]!;
      expect(installed.providers.single.name, plugin.name);
      expect(installed.hasSettings, isNull);
    });

    test("an update forgets the engine's cached copy and keeps the sources", () async {
      final (:container, :repo) = await launch();
      final plugin = await addPlugin(repo);
      host.providers = [source(settings: true)];
      await repo.installPluginFromUrl(plugin);
      host.unloaded.clear();

      // The same URL serving a newer build.
      host.providers = const [];
      await repo.installPluginFromUrl(plugin);

      expect(host.forgotten, [plugin.url]);
      final installed = repo.installed[plugin.internalName]!;
      expect(installed.providers.single.name, 'Real Source');
    });
  });
}
