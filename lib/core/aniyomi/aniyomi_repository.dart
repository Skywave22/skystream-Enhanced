/// Manages Aniyomi repositories and plugins, exactly as CloudStream does for `.cs3` plugins:
///
/// - [fetchRepositories] checks each added repository's manifest, plugin lists and `.jar`
///   downloads, publishing each repository's plugin list.
/// - [setInstalledPlugins] remembers what is installed on this device, what each `.jar`
///   registered when last loaded, and where its files are.
/// - [publishInstalled] publishes installed plugins to the extension manager so the app can
///   list, enable, disable and run them just like CloudStream plugins.
///
/// Concrete platform code calls [setInstalledPlugins] once at startup and whenever the
/// person installs or removes a `.jar`; [fetchRepositories] is called when the person
/// adds a repository URL or taps "check for updates".
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:html_unescape/html_unescape.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/entity/multimedia_item.dart';
import '../extensions/base_provider.dart';
import '../extensions/extension_manager.dart';
import '../logger/app_logger.dart';
import '../network/dio_client_provider.dart';
import 'aniyomi_engine_host.dart';
import 'aniyomi_models.dart';

/// The index older builds added on their first run. Nothing ships built in any
/// more — the person adds the repositories they want — so this address is only
/// kept to take that seeded entry back out once (see `_migrateOnce`).
const legacySeededAniyomiRepositoryUrl =
    'https://raw.githubusercontent.com/Secozzi/aniyomi-extensions/refs/heads/repo/index.pb';

final aniyomiRepositoryProvider = Provider<AniyomiRepository>((ref) {
  final repository = AniyomiRepository(
    ref,
    ref.read(aniyomiEngineHostProvider),
  );
  // Registers as an external source, listens to the engine, and reads what is
  // installed from disk, so saved Aniyomi providers survive the launch until
  // publishInstalled() has published them.
  repository.start();
  ref.onDispose(repository.dispose);
  return repository;
});

/// Where the person's `.jar` files live on this device: Aniyomi's folder per platform.
abstract interface class AniyomiFolder {
  /// This platform's Aniyomi extensions folder.
  String get folder;

  /// Writes [content] to [file] inside the folder.
  Future<void> writeFile(String file, List<int> content);

  /// Reads [file] from the folder, or returns null when it does not exist.
  Future<List<int>?> readFile(String file);

  /// Deletes [file] from the folder when it exists.
  Future<void> deleteFile(String file);
}

/// Where Aniyomi's extensions live on this device: the app's support folder's
/// `extensions/aniyomi`, beside CloudStream's `extensions/cloudstream`.
class AniyomiPaths {
  static Future<Directory> root() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/extensions/aniyomi')
        .create(recursive: true);
  }
}

/// [AniyomiFolder] on this device's disk: the files under [AniyomiPaths.root].
class AniyomiDiskFolder implements AniyomiFolder {
  AniyomiDiskFolder(Directory root) : _root = root.path.replaceAll('\\', '/');

  final String _root;

  @override
  String get folder => _root;

  /// [file] as it is addressed: already under the folder (the installed
  /// records hold full paths), or a name to place under it.
  String _path(String file) {
    final normalized = file.replaceAll('\\', '/');
    if (normalized == _root || normalized.startsWith('$_root/')) return normalized;
    final trimmed = normalized.startsWith('/')
        ? normalized.substring(1)
        : normalized;
    return '$_root/$trimmed';
  }

  @override
  Future<void> writeFile(String file, List<int> content) async {
    final target = File(_path(file));
    await target.parent.create(recursive: true);
    await target.writeAsBytes(content, flush: true);
  }

  @override
  Future<List<int>?> readFile(String file) async {
    final target = File(_path(file));
    if (!await target.exists()) return null;
    return target.readAsBytes();
  }

  @override
  Future<void> deleteFile(String file) async {
    final target = File(_path(file));
    if (await target.exists()) await target.delete();
  }
}

/// One downloaded `.jar`: its source URL, local file, and bytes taken so far.
class AnDownload {
  const AnDownload({
    required this.id,
    required this.jarUrl,
    required this.file,
    required this.size,
    required this.status,
  });

  final int id;
  final String jarUrl;
  final String file;
  final int size;

  /// `downloading`, `done`, or `failed`.
  final String status;

  Map<String, dynamic> toJson() => {
    'id': id,
    'jarUrl': jarUrl,
    'file': file,
    'size': size,
    'status': status,
  };

  factory AnDownload.fromJson(Map<String, dynamic> json) => AnDownload(
    id: json['id'] as int,
    jarUrl: json['jarUrl'] as String,
    file: json['file'] as String,
    size: json['size'] as int,
    status: json['status'] as String,
  );
}

/// The repositories the person added, their plugin lists, and what is installed,
/// ready to publish to the extension manager.
class AniyomiRepository {
  AniyomiRepository(this._ref, this._host);

  final Ref _ref;
  final AniyomiEngineHost _host;

  /// Every repository the person added, in the order added.
  final List<AnRepository> repositories = [];

  /// Every plugin list every repository offered, by repository URL.
  final Map<String, List<AnPluginInfo>> _pluginLists = {};

  /// Every `.jar` installed on this device, by internal name.
  final Map<String, AnInstalledPlugin> installed = {};

  /// Every download in flight or done, by id.
  final Map<int, AnDownload> downloads = {};

  /// Every screen an opened `.jar` is showing, by session id.
  final Map<int, Map<String, dynamic>> sessions = {};

  /// Every screen a downloaded item opened, by id: its jar and what it needs.
  final Map<int, Map<String, dynamic>> itemSessions = {};

  /// The last error the engine reported, if any.
  String? loadError;

  /// Whether Aniyomi's providers are published: the screen's global toggle.
  bool enabled = true;

  StreamSubscription<Map<String, dynamic>>? _events;

  /// Completes once the saved state has been read; every change waits on it so
  /// a save is never overwritten by a load still in flight.
  Future<void> _loaded = Future<void>.value();

  /// The channel each installed plugin's jar is loaded on, by internal name.
  final Map<String, int> _channels = {};

  /// The providers last published, reused while their plugin is unchanged: a
  /// new instance for the active provider would make Home load again.
  final Map<String, ({AnProviderInfo info, AniyomiProvider provider})>
  _providers = {};

  final _repositoriesFile = _AnJsonFile('repositories.json');
  final _installedFile = _AnJsonFile('installed.json');
  final _configFile = _AnJsonFile('config.json');

  /// The app's Dio, so Aniyomi's fetches share its proxy, DoH and user agent.
  Dio get _dio => _ref.read(dioClientProvider);

  void start() {
    _ref
        .read(extensionManagerProvider.notifier)
        .expectExternalSource(_aniyomiSource);
    _events ??= _host.events.listen(_onEvent);
    _loaded = Future.microtask(load);
  }

  /// Completes once what this device had saved has been read and published.
  Future<void> get loaded => _loaded;

  Future<void> dispose() async {
    await _events?.cancel();
    _events = null;
  }

  /// Reads the repositories, installed `.jar`s and toggle this device had,
  /// then publishes what is installed — always, so the external source that
  /// [start] declared is answered even when there is nothing to publish.
  Future<void> load() async {
    try {
      final root = (await AniyomiPaths.root()).path;
      final rawRepositories = await _repositoriesFile.read();
      final saved = _each(rawRepositories, AnRepository.fromJson);
      final installed = <String, AnInstalledPlugin>{};
      for (final plugin in _each(
        await _installedFile.read(),
        (json) => AnInstalledPlugin.fromJson(json, root),
      )) {
        if (await File(plugin.filePath).exists()) {
          installed[plugin.info.internalName] = plugin;
        } else {
          talker.warning(
            '[Aniyomi] skipped ${plugin.info.name}: its file is gone',
          );
        }
      }
      // Present placeholders older builds saved the way a fresh install does,
      // so they too list under every Home filter and say why they cannot run.
      var upgraded = false;
      for (final name in installed.keys.toList()) {
        final plugin = installed[name]!;
        final providers = <AnProviderInfo>[];
        var changed = false;
        for (final provider in plugin.providers) {
          if (_isLegacyPlaceholder(provider)) {
            providers.add(_placeholderProvider(plugin.info));
            changed = true;
          } else {
            providers.add(provider);
          }
        }
        if (changed) {
          installed[name] = plugin.withProviders(providers);
          upgraded = true;
        }
      }
      final config = await _configFile.read();
      repositories
        ..clear()
        ..addAll(saved);
      _pluginLists
        ..clear()
        ..addAll({
          for (final repository in saved) repository.url: repository.plugins,
        });
      this.installed
        ..clear()
        ..addAll(installed);
      if (upgraded) await _saveInstalled();
      downloads.clear();
      enabled = !(config is Map && config['enabled'] == false);
      if (config is! Map || config[_migrationKey] != true) {
        await _migrateOnce();
        await _saveConfig();
      }
    } catch (error) {
      talker.warning('[Aniyomi] load failed: $error');
    }
    publishInstalled();
  }

  /// One pass over what older builds left behind, on the first launch after
  /// this version:
  ///
  /// - the built-in Secozzi index is dropped — it carried a single utility
  ///   extension and users add their own repositories instead;
  /// - saved `hasSettings` answers are cleared: the engine used to call every
  ///   `ConfigurableAnimeSource` "has settings" and installs kept gears for
  ///   extensions whose screen is empty. Until each plugin is listed again
  ///   (install or first use) the answer is unknown — [null] hides the gear
  ///   rather than showing one that opens nothing.
  Future<void> _migrateOnce() async {
    final builtIn = repositories.where((r) => r.url == legacySeededAniyomiRepositoryUrl).toList();
    for (final repository in builtIn) {
      repositories.remove(repository);
      _pluginLists.remove(repository.url);
    }
    if (builtIn.isNotEmpty) {
      await _saveRepositories();
      talker.info('[Aniyomi] removed the built-in index');
    }
    var flags = 0;
    for (final name in installed.keys.toList()) {
      final plugin = installed[name]!;
      if (plugin.hasSettings == null) continue;
      installed[name] = plugin.withSettings(null);
      flags++;
    }
    if (flags > 0) {
      await _saveInstalled();
      talker.info('[Aniyomi] cleared $flags settings flags until the engine re-answers');
    }
  }

  /// Each entry of [list] that reads; one that does not is skipped, not fatal
  /// to the rest.
  static List<T> _each<T>(
    Object? list,
    T Function(Map<String, dynamic> json) read,
  ) {
    final out = <T>[];
    for (final entry in list is List ? list : const <Object?>[]) {
      if (entry is! Map) continue;
      try {
        out.add(read(Map<String, dynamic>.from(entry)));
      } catch (error) {
        talker.warning('[Aniyomi] skipped an entry that does not read: $error');
      }
    }
    return out;
  }

  Future<void> _saveRepositories() => _repositoriesFile.write(
    () => [for (final repository in repositories) repository.toJson()],
  );

  Future<void> _saveInstalled() async {
    final root = (await AniyomiPaths.root()).path;
    await _installedFile.write(
      () => [for (final plugin in installed.values) plugin.toJson(root)],
    );
  }

  /// Switches Aniyomi's providers on or off: the screen's global toggle. Off
  /// unpublishes them from Home, search and the provider list; the installed
  /// `.jar`s stay on disk and come back when it is switched on again.
  void setEnabled(bool value) {
    if (enabled == value) return;
    enabled = value;
    publishInstalled();
    unawaited(_saveConfig());
  }

  /// Marks a `config.json` written by a build that has run [_migrateOnce]:
  /// every write carries it, so the toggle never re-arms the migration.
  static const _migrationKey = 'migrationV2';

  Future<void> _saveConfig() =>
      _configFile.write(() => {'enabled': enabled, _migrationKey: true});

  /// Sets what is installed on this device: repositories' plugin lists and each `.jar`
  /// where it lives.  Called once at startup and whenever the person installs or removes
  /// a `.jar`.
  void setInstalledPlugins({
    required List<AnRepository> repositories,
    required Map<String, List<AnPluginInfo>> pluginLists,
    required Map<String, AnInstalledPlugin> installed,
    required Map<int, AnDownload> downloads,
  }) {
    this.repositories
      ..clear()
      ..addAll(repositories);
    _pluginLists
      ..clear()
      ..addAll(pluginLists);
    this.installed
      ..clear()
      ..addAll(installed);
    this.downloads
      ..clear()
      ..addAll(downloads);
    _channels.clear();
    publishInstalled();
  }

  /// Publishes every installed `.jar` to the extension manager as [SkyStreamProvider]s
  /// so the app can list, enable, disable and run them like CloudStream plugins.
  /// Nothing is published while [enabled] is off.
  void publishInstalled() {
    final next = <SkyStreamProvider>[];
    final seen = <String>{};
    if (enabled) {
      for (final entry in installed.entries) {
        final plugin = entry.value;
        if (plugin.loadError != null) continue;
        for (final provider in plugin.providers) {
          final id =
              '${entry.key}|${plugin.info.version}|${plugin.filePath}|${provider.name}';
          seen.add(id);
          final cached = _providers[id];
          if (cached != null &&
              jsonEncode(cached.info.toJson()) ==
                  jsonEncode(provider.toJson())) {
            next.add(cached.provider);
          } else {
            final built = AniyomiProvider(
              plugin: plugin,
              provider: provider,
              host: _host,
              ensureLoaded: ensureLoaded,
            );
            _providers[id] = (info: provider, provider: built);
            next.add(built);
          }
        }
      }
    }
    _providers.removeWhere((id, _) => !seen.contains(id));
    _ref
        .read(extensionManagerProvider.notifier)
        .setExternalProviders(_aniyomiSource, next);
  }

  /// The channel the plugin's jar is loaded on, loading it the first time one
  /// of its providers is used: the engine only starts, and the plugin only
  /// loads, when the provider is first asked for anything.
  Future<int> ensureLoaded(AnInstalledPlugin plugin) async {
    final name = plugin.info.internalName;
    final known = _channels[name];
    if (known != null) return known;
    // An engine-side download or an earlier session's event may hold it already.
    for (final jar in loadedJars.values) {
      if (jar.jarUrl == plugin.info.url) return _channels[name] = jar.channelId;
    }
    final int channelId;
    try {
      channelId = await _host.loadJar(plugin.info.url);
    } on Exception catch (error) {
      // The channel's own words are for the log; the person picking this
      // provider on Home gets one line that says what is wrong — with the
      // cause appended, so a screenshot of Error Details is enough to tell
      // a missing engine from a failing one.
      talker.warning('[Aniyomi] ${plugin.info.name} failed to load: $error');
      throw Exception(
        'Aniyomi engine unavailable: ${plugin.info.name} could not be loaded. ($error)',
      );
    }
    _channels[name] = channelId;
    loadedJars.putIfAbsent(
      channelId,
      () => AniyomiLoadedJar(channelId: channelId, jarUrl: plugin.info.url),
    );
    try {
      final listed = await _host.listProviders(plugin.info.url);
      if (listed.isNotEmpty) {
        await _adoptProviders(plugin, [
          for (final entry in listed) AnProviderInfo.fromJson(entry),
        ]);
      }
    } catch (error) {
      talker.warning(
        '[Aniyomi] ${plugin.info.name} listed no providers: $error',
      );
    }
    return channelId;
  }

  /// Replaces what a plugin registered with what [providers] the engine listed,
  /// when they differ, and publishes the change.
  Future<void> _adoptProviders(
    AnInstalledPlugin plugin,
    List<AnProviderInfo> providers,
  ) async {
    final name = plugin.info.internalName;
    if (_sameProviders(plugin.providers, providers)) {
      // The list is unchanged, but the settings answer may still be unknown
      // (cleared by [_migrateOnce], or never asked): it is known now.
      final hasSettings = providers.any((p) => p.hasSettings);
      if (providers.isNotEmpty && plugin.hasSettings != hasSettings) {
        installed[name] = plugin.withSettings(hasSettings);
        await _saveInstalled();
        publishInstalled();
      }
      return;
    }
    // The list is being renamed — a placeholder replaced by the real sources
    // on first load. Follow a selection across the rename instead of dropping
    // Home back to "Select Provider" the first time the extension is used.
    if (providers.isNotEmpty) {
      try {
        final surviving = {
          for (final p in providers)
            AniyomiProvider.packageNameFor(plugin.info, p),
        };
        final target = AniyomiProvider.packageNameFor(
          plugin.info,
          providers.first,
        );
        for (final old in plugin.providers) {
          final oldId = AniyomiProvider.packageNameFor(plugin.info, old);
          if (oldId == target || surviving.contains(oldId)) continue;
          _ref.read(activeProviderProvider.notifier).migrateId(oldId, target);
        }
      } catch (_) {
        // Following the rename is a courtesy: adoption itself must proceed.
      }
    }
    installed[name] = plugin.withProviders(providers);
    await _saveInstalled();
    publishInstalled();
  }

  static bool _sameProviders(List<AnProviderInfo> a, List<AnProviderInfo> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (jsonEncode(a[i].toJson()) != jsonEncode(b[i].toJson())) return false;
    }
    return true;
  }

  /// The extension's own settings screen: what `setupPreferenceScreen`
  /// declares, serialized by the engine from the same prefs file the source
  /// reads at runtime (a Google Drive path, a preferred quality, …).
  ///
  /// [source] picks one of a multi-source extension's sources - each keeps
  /// its own settings, as in Aniyomi; the first configurable one otherwise.
  Future<List<Map<String, dynamic>>> fetchPreferences(
    AnInstalledPlugin plugin, {
    AnProviderInfo? source,
  }) async {
    final channel = await ensureLoaded(plugin);
    final result = await _host.uiAction(
      channel,
      0,
      'preferences',
      null,
      source?.name,
      source?.lang,
    );
    return _preferenceList(result);
  }

  /// Writes one setting through the preference's own change pipeline (so an
  /// extension's listener runs) and returns the screen as it stands.
  ///
  /// [accepted] is false when the extension's listener turned the value
  /// down; the screen then still shows the stored value. An engine that
  /// doesn't say counts as accepting.
  Future<({bool accepted, List<Map<String, dynamic>> preferences})>
  setPluginPreference(
    AnInstalledPlugin plugin,
    String key,
    Object? value, {
    AnProviderInfo? source,
  }) async {
    final channel = await ensureLoaded(plugin);
    final result = await _host.uiAction(
      channel,
      0,
      'setPreference',
      {'key': key, 'value': value},
      source?.name,
      source?.lang,
    );
    return (
      accepted: result['ok'] != false,
      preferences: _preferenceList(result),
    );
  }

  static List<Map<String, dynamic>> _preferenceList(
    Map<String, dynamic> result,
  ) => [
    for (final entry in (result['preferences'] as List?) ?? const [])
      if (entry is Map) Map<String, dynamic>.from(entry),
  ];

  /// Adds [url] as a repository, checks its manifest and lists its plugins.
  /// Rethrows a failed check after keeping the repository (with its error) in
  /// the list, so the screen can say what went wrong. Returns the repository
  /// as it stands, so the screen can say what was added.
  Future<AnRepository> addRepository(String url) async {
    await _loaded;
    final trimmed = _cleanIndexInput(url);
    if (trimmed.isEmpty) {
      throw Exception('Enter a repository index URL');
    }
    // Remove any existing entry for this URL so re-adding refreshes it instead of duplicating.
    repositories.removeWhere((r) => r.url == trimmed);
    Object? failure;
    AnRepository repository;
    try {
      final fetched = await _fetchIndexPlugins(trimmed);
      final uri = Uri.tryParse(trimmed);
      final host = uri?.host ?? '';
      final repoName = host.isNotEmpty ? host : trimmed;
      repository = AnRepository(
        url: trimmed,
        name: fetched.name ?? repoName,
        description: fetched.description,
        plugins: fetched.plugins,
        website: fetched.website,
      );
      repositories.add(repository);
      _pluginLists[trimmed] = fetched.plugins;
    } catch (e) {
      failure = e;
      repository = AnRepository(url: trimmed, name: trimmed, error: '$e');
      repositories.add(repository);
    }
    await _saveRepositories();
    publishInstalled();
    if (failure != null) {
      throw Exception('Could not add $trimmed: $failure');
    }
    return repository;
  }

  /// The address as typed, minus what a copy-paste drags along: control and
  /// zero-width characters, bidi marks, and any line before the one that
  /// carries a scheme (the garbled row's shape: a stray fragment on its own
  /// line above the real index URL).
  static String _cleanIndexInput(String input) {
    // Raw strings hand the escapes to the regex engine, which reads \uXXXX
    // itself; a Dart string would turn them into literal control characters.
    final junk = RegExp(
      r'[\u0000-\u0008\u000B-\u001F\u007F-\u009F'
      r'\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]',
    );
    final lines = input
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll(junk, '').trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '';
    return lines.firstWhere(
      (line) => line.contains('://'),
      orElse: () => lines.first,
    );
  }

  /// Forgets a repository: the entry leaves the list and stays gone across
  /// launches. Its plugins go with it — the remove dialog says so, and a
  /// plugin whose list is gone could never be updated again.
  Future<void> removeRepository(String url) async {
    await _loaded;
    final doomed = [
      for (final plugin in installed.values)
        if (plugin.info.repositoryUrl == url) plugin.info.internalName,
    ];
    for (final internalName in doomed) {
      try {
        await removePlugin(internalName);
      } catch (error) {
        talker.warning(
          '[Aniyomi] removing $internalName with its repository failed: $error',
        );
      }
    }
    repositories.removeWhere((r) => r.url == url);
    await _saveRepositories();
    publishInstalled();
  }

  /// Re-checks every added repository for new plugin lists.
  Future<void> fetchRepositories() async {
    await _loaded;
    for (var i = 0; i < repositories.length; i++) {
      final repository = repositories[i];
      try {
        final fetched = await _fetchIndexPlugins(repository.url);
        final plugins = fetched.plugins;
        _pluginLists[repository.url] = plugins;
        repositories[i] = AnRepository(
          url: repository.url,
          // What the repository calls itself now, once it says.
          name: fetched.name ?? repository.name,
          description: fetched.description ?? repository.description,
          iconUrl: repository.iconUrl,
          plugins: plugins,
          website: fetched.website ?? repository.website,
        );
      } catch (e) {
        repositories[i] = repository.withError('$e');
      }
    }
    await _saveRepositories();
    publishInstalled();
  }

  /// Fetches an Aniyomi `index.min.json` / `index.json` over HTTP and parses its plugins.
  /// The plugins one repository lists, plus the name and description it
  /// declares when its format carries them (the protobuf index does).
  Future<_FetchedIndex> _fetchIndexPlugins(
    String repoUrl, {
    int hops = 0,
  }) async {
    const headers = {
      'User-Agent': 'SkyStream/1.0',
      'Accept': 'application/json, text/plain, */*',
    };
    Response<List<int>> response;
    try {
      // Bytes, not text: the protobuf index is binary, and a String round
      // trip corrupts it before it ever reaches the parser.
      response = await _dio.get<List<int>>(
        repoUrl,
        options: Options(responseType: ResponseType.bytes, headers: headers),
      );
    } on DioException {
      final mirror = _rawGithubToJsDelivr(repoUrl);
      if (mirror == null) rethrow;
      response = await _dio.get<List<int>>(
        mirror,
        options: Options(responseType: ResponseType.bytes, headers: headers),
      );
    }
    final bytes = response.data ?? const <int>[];
    if (bytes.isEmpty) throw const FormatException('Empty repository response');
    // A gzip member (1f 8b) is the protobuf index; anything else is JSON.
    if (bytes.length > 1 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
      return _protobufIndex(gzip.decode(bytes), repoUrl);
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
    } on FormatException catch (jsonError) {
      // Not JSON: a bare protobuf, with the gzip layer stripped before it
      // landed here. Same walk as the magic-byte branch, one level down.
      try {
        return _protobufIndex(bytes, repoUrl);
      } on FormatException {
        throw jsonError;
      }
    }
    final baseUri = Uri.parse(repoUrl);

    if (decoded is List) {
      final out = <AnPluginInfo>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final pkg = entry['pkg'] as String? ?? '';
        final rawName = entry['name'] as String? ?? pkg;
        final name = rawName.startsWith('Aniyomi: ')
            ? rawName.substring('Aniyomi: '.length)
            : rawName;
        final apk = entry['apk'] as String? ?? '';
        if (pkg.isEmpty && name.isEmpty) continue;
        final pluginUrl = apk.isNotEmpty
            ? baseUri.resolve('apk/$apk').toString()
            : repoUrl;
        final iconUrl = pkg.isNotEmpty
            ? baseUri.resolve('icon/$pkg.png').toString()
            : null;
        final lang = entry['lang'] as String?;
        final code = entry['code'];
        final version = code is num ? code.toInt() : 0;
        final sources = AnSourceInfo.listFrom(entry['sources']);
        final languages = {
          if (lang != null && lang.isNotEmpty) lang,
          for (final source in sources)
            if (source.lang.isNotEmpty) source.lang,
        };
        // `all` stands for every language; the sources' own say which.
        if (languages.length > 1) languages.remove('all');
        out.add(
          AnPluginInfo(
            internalName: pkg.isNotEmpty ? pkg : name,
            name: name,
            url: pluginUrl,
            repositoryUrl: repoUrl,
            version: version,
            versionName: entry['version']?.toString(),
            languages: languages.toList(),
            iconUrl: iconUrl,
            description: _sourcesLine(name, sources),
            nsfw: entry['nsfw'] == 1 || entry['nsfw'] == true,
            torrent: entry['torrent'] == 1 || entry['torrent'] == true,
            sources: sources,
          ),
        );
      }
      return (
        plugins: out,
        name: null,
        description: null,
        website: null,
      );
    }

    if (decoded is Map<String, dynamic>) {
      // A `repo.json`: the repository's card, pointing at its index. The JSON
      // index beside it is read first - it is the one that carries the adult
      // and torrent marks - and the protobuf one it names after that.
      final meta = decoded['meta'];
      if (meta is Map || decoded['index_v2'] is String) {
        if (hops > 0) {
          throw const FormatException('The repository points at itself');
        }
        final named = meta is Map ? meta['name'] : null;
        final website = meta is Map ? meta['website'] : null;
        final candidates = <String>{
          baseUri.resolve('index.min.json').toString(),
          if (decoded['index_v2'] case final String v2 when v2.isNotEmpty)
            baseUri.resolve(v2).toString(),
        };
        Object? lastError;
        for (final candidate in candidates) {
          try {
            final index = await _fetchIndexPlugins(candidate, hops: hops + 1);
            return (
              plugins: index.plugins,
              name: named is String && named.isNotEmpty ? named : index.name,
              description: index.description,
              website: website is String && website.isNotEmpty
                  ? website
                  : index.website,
            );
          } catch (error) {
            lastError = error;
          }
        }
        throw FormatException('The repository card names no readable index: $lastError');
      }
      final repo = AnRepository.fromJson({'url': repoUrl, ...decoded});
      return (
        plugins: repo.plugins,
        name: null,
        description: null,
        website: null,
      );
    }

    throw const FormatException('Unsupported repository JSON format');
  }

  // -- the protobuf index (`index.pb`, gzipped on the wire) ----------------

  /// Reads [bytes] — a decompressed `index.pb` — into its plugins, plus the
  /// repository's own name and description when it declares them.
  ///
  /// The shape it walks: a top-level message with `description` (1),
  /// `name` (2) and a block (101) holding the extensions (1); an extension
  /// carries `name` (1), `package` (2), `files{ apk (1), icon (2) }` (3),
  /// `versionCode` (5) and its source labels/languages under 9. A block
  /// that is itself an extension, or extensions repeated at the top level,
  /// read too — indexes in the wild disagree on that one nesting.
  static _FetchedIndex _protobufIndex(List<int> bytes, String repoUrl) {
    final top = _pbFields(bytes);
    // The header is the repository's `meta`: name (1), short name (2), the
    // signing key's fingerprint (3) and its links (4: website 1, discord 2).
    String? name;
    String? shortName;
    String? website;
    for (final field in top) {
      if (field.bytes == null) continue;
      if (field.field == 1 && (field.text?.isNotEmpty ?? false)) {
        name ??= field.text;
      } else if (field.field == 2 && (field.text?.isNotEmpty ?? false)) {
        shortName ??= field.text;
      } else if (field.field == 4) {
        try {
          for (final link in _pbFields(field.bytes!)) {
            final text = link.text;
            if (link.field == 1 && text != null && text.startsWith('http')) {
              website ??= text;
            }
          }
        } on FormatException {
          // Not the links message; nothing to take from it.
        }
      }
    }
    final out = <AnPluginInfo>[];
    for (final field in top) {
      if (field.field != 101 || field.bytes == null) continue;
      final inner = _pbFields(field.bytes!);
      final children = inner
          .where((child) => child.field == 1 && child.bytes != null)
          .toList();
      // A block wrapping extensions reads `pkg` (2, dotted) under its first
      // child; a block that is itself an extension does not, and is taken as-is.
      var wrapped = false;
      if (children.isNotEmpty) {
        try {
          wrapped = _pbFields(children.first.bytes!)
              .any((c) => c.field == 2 && (c.text?.contains('.') ?? false));
        } on FormatException {
          wrapped = false;
        }
      }
      if (wrapped) {
        for (final child in children) {
          final plugin = _pbExtension(child, repoUrl);
          if (plugin != null) out.add(plugin);
        }
      } else {
        final plugin = _pbExtension(field, repoUrl);
        if (plugin != null) out.add(plugin);
      }
    }
    // Extensions repeated at the top level (no block wrapper at all).
    if (out.isEmpty) {
      for (final field in top) {
        if (field.field != 1 || field.bytes == null) continue;
        final plugin = _pbExtension(field, repoUrl);
        if (plugin != null) out.add(plugin);
      }
    }
    if (out.isEmpty) {
      throw const FormatException('The repository lists no extensions');
    }
    return (
      plugins: out,
      name: name ?? shortName,
      description: null,
      website: website,
    );
  }

  /// One extension message: null when it names no apk to download.
  static AnPluginInfo? _pbExtension(_PbField field, String repoUrl) {
    final m = _pbFields(field.bytes ?? const <int>[]);
    String? text(int tag) {
      for (final f in m) {
        if (f.field == tag && (f.text?.isNotEmpty ?? false)) return f.text;
      }
      return null;
    }

    int? number(int tag) {
      for (final f in m) {
        if (f.field == tag && f.varint != null) return f.varint;
      }
      return null;
    }

    String? apk;
    String? icon;
    for (final f in m) {
      if (f.field != 3 || f.bytes == null) continue;
      for (final inner in _pbFields(f.bytes!)) {
        if (inner.field == 1) apk ??= inner.text;
        if (inner.field == 2) icon ??= inner.text;
      }
    }
    final pkg = text(2);
    if (pkg == null || pkg.isEmpty || apk == null || apk.isEmpty) return null;
    // Each source: id (1), name (2), language (3), site (4).
    final sources = <AnSourceInfo>[];
    for (final f in m) {
      if (f.field != 9 || f.bytes == null) continue;
      String? label;
      var lang = '';
      var baseUrl = '';
      var id = '';
      for (final source in _pbFields(f.bytes!)) {
        final value = source.text;
        if (source.field == 1 && source.varint != null) {
          // Unsigned on the wire; Dart reads the top bit as the sign.
          id = BigInt.from(source.varint!).toUnsigned(64).toString();
        } else if (value == null || value.isEmpty) {
          continue;
        } else if (source.field == 2) {
          label = value;
        } else if (source.field == 3) {
          lang = value;
        } else if (source.field == 4) {
          baseUrl = value;
        }
      }
      if (label != null) {
        sources.add(
          AnSourceInfo(name: label, lang: lang, baseUrl: baseUrl, id: id),
        );
      }
    }
    final rawName = text(1) ?? pkg;
    final name = rawName.startsWith('Aniyomi: ')
        ? rawName.substring('Aniyomi: '.length)
        : rawName;
    final languages = {
      for (final source in sources)
        if (source.lang.isNotEmpty) source.lang,
    };
    if (languages.length > 1) languages.remove('all');
    return AnPluginInfo(
      internalName: pkg,
      name: name,
      url: apk,
      repositoryUrl: repoUrl,
      version: number(5) ?? 0,
      versionName: text(6),
      description: _sourcesLine(name, sources),
      languages: languages.toList(),
      iconUrl: icon,
      // The content rating (7): 1 is safe, 2 suggestive, 3 adult.
      nsfw: (number(7) ?? 1) > 1,
      torrent: (number(8) ?? 0) == 1,
      sources: sources,
    );
  }

  /// One protobuf field of either wire form: a varint (0) or a length
  /// delimited blob (2). Fixed width fields (1/5) are skipped whole.
  static List<_PbField> _pbFields(List<int> bytes) {
    final out = <_PbField>[];
    var i = 0;
    while (i < bytes.length) {
      final tag = _pbVarint(bytes, i);
      i = tag.end;
      final field = tag.value >> 3;
      final wire = tag.value & 7;
      if (wire == 0) {
        final value = _pbVarint(bytes, i);
        i = value.end;
        out.add(_PbField(field, varint: value.value));
      } else if (wire == 2) {
        final length = _pbVarint(bytes, i);
        i = length.end;
        if (i + length.value > bytes.length) {
          throw const FormatException('a field runs past the end');
        }
        out.add(_PbField(field, bytes: bytes.sublist(i, i + length.value)));
        i += length.value;
      } else if (wire == 5) {
        i += 4;
      } else if (wire == 1) {
        i += 8;
      } else {
        throw FormatException('unsupported wire type $wire');
      }
    }
    return out;
  }

  static ({int value, int end}) _pbVarint(List<int> bytes, int start) {
    var value = 0;
    var shift = 0;
    var i = start;
    while (i < bytes.length) {
      final byte = bytes[i];
      i++;
      value |= (byte & 0x7f) << shift;
      if ((byte & 0x80) == 0) return (value: value, end: i);
      shift += 7;
      if (shift > 63) throw const FormatException('a varint is too long');
    }
    throw const FormatException('a varint is cut short');
  }

  static String? _rawGithubToJsDelivr(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host != 'raw.githubusercontent.com') return null;
    final parts = uri.pathSegments;
    if (parts.length < 4) return null;
    final owner = parts[0];
    final repo = parts[1];
    final branch = parts[2];
    final rest = parts.sublist(3).join('/');
    return 'https://cdn.jsdelivr.net/gh/$owner/$repo@$branch/$rest';
  }

  /// Downloads [plugin]'s `.apk`/`.jar` over HTTP, saves it to this device's
  /// Aniyomi folder and marks it installed, then asks the engine what it
  /// registers (see [learnPlugin]) so its sources and its settings gear show
  /// at once. Until the engine answers - or when it can't - the plugin
  /// carries one placeholder provider so it shows up as installed.
  ///
  /// Over an installed copy (an update, or a reinstall) the engine lets go
  /// of the old one first and forgets its cached package: an update served
  /// from the same URL would otherwise load the old version again.
  Future<void> installPluginFromUrl(AnPluginInfo plugin) async {
    await _loaded;
    final previous = installed[plugin.internalName];
    final response = await _dio.get<List<int>>(
      plugin.url,
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    final bytes = response.data ?? const <int>[];
    if (bytes.isEmpty) throw StateError('The download of ${plugin.name} was empty');
    final folder = AniyomiDiskFolder(await AniyomiPaths.root());
    final file = '${folder.folder}/${plugin.internalName}.jar';
    await folder.writeFile(file, bytes);
    if (previous != null) {
      await _release(previous.info.url, forget: true);
      if (previous.info.url != plugin.url) {
        await _release(plugin.url, forget: true);
      }
    }
    installed[plugin.internalName] = AnInstalledPlugin(
      info: plugin,
      filePath: file,
      // An update keeps what the old version registered, so Home's pick
      // survives until the engine says otherwise.
      providers: previous?.providers ?? [_placeholderProvider(plugin)],
    );
    await _saveInstalled();
    publishInstalled();
    await learnPlugin(plugin.internalName);
  }

  /// Unloads [jarUrl] on the engine and forgets its channel here; [forget]
  /// drops the engine's cached package too. Best effort.
  Future<void> _release(String jarUrl, {bool forget = false}) async {
    _channels.removeWhere(
      (name, _) => installed[name]?.info.url == jarUrl,
    );
    loadedJars.removeWhere((_, jar) => jar.jarUrl == jarUrl);
    try {
      await _host.unloadJar(jarUrl, forget: forget);
    } catch (error) {
      talker.warning('[Aniyomi] unloading $jarUrl failed: $error');
    }
  }

  bool _learnedUnknown = false;

  /// Reads, once a session, the installed plugins whose settings answer is
  /// still unknown - installed before installs read them, or cleared by the
  /// upgrade migration - so each one's settings gear shows (or doesn't)
  /// without the viewer first using it. One at a time; see [learnPlugin].
  Future<void> learnUnknown() async {
    if (_learnedUnknown) return;
    _learnedUnknown = true;
    await _loaded;
    final unknown = [
      for (final plugin in installed.values)
        if (plugin.hasSettings == null && plugin.loadError == null)
          plugin.info.internalName,
    ];
    var failed = false;
    for (final name in unknown) {
      if (!await learnPlugin(name)) failed = true;
    }
    // One the engine could not read yet (still starting, a network blip)
    // is asked again the next time the page opens, not after a restart.
    if (failed) _learnedUnknown = false;
  }

  /// Loads an installed plugin once to learn what it registers - its sources
  /// and whether it has a settings screen - then lets it go again unless it
  /// was in use, so installing many at once doesn't hold them all in memory.
  /// The engine keeps its cached package, so first use is quick. Failures are
  /// logged only: the plugin stays installed with what it had. Answers
  /// whether the engine could read it.
  Future<bool> learnPlugin(String internalName) async {
    final plugin = installed[internalName];
    if (plugin == null) return true;
    final wasLoaded = _channels.containsKey(internalName);
    try {
      await ensureLoaded(plugin);
    } catch (error) {
      talker.warning('[Aniyomi] ${plugin.info.name} could not be read: $error');
      return false;
    }
    if (!wasLoaded) {
      _channels.remove(internalName);
      loadedJars.removeWhere((_, jar) => jar.jarUrl == plugin.info.url);
      try {
        await _host.unloadJar(plugin.info.url);
      } catch (_) {
        // Still loaded: first use finds it there.
      }
    }
    return true;
  }

  /// Downloads [plugin]'s `.jar` to this device's Aniyomi folder and installs it.
  Future<void> installPlugin(AnPluginInfo plugin, AniyomiFolder folder) async {
    await _loaded;
    await _host.download(plugin.url, {
      'internalName': plugin.internalName,
      'name': plugin.name,
      'version': plugin.version,
      'jarUrl': plugin.url,
    });
    final file = '${folder.folder}/${plugin.internalName}.jar';
    if (await folder.readFile(file) == null) {
      throw StateError('${plugin.name} did not save to $file');
    }
    var providers = const <AnProviderInfo>[];
    try {
      final listed = await _host.listProviders(plugin.url);
      providers = [for (final entry in listed) AnProviderInfo.fromJson(entry)];
    } catch (error) {
      talker.warning('[Aniyomi] ${plugin.name} listed no providers: $error');
    }
    installed[plugin.internalName] = AnInstalledPlugin(
      info: plugin,
      filePath: file,
      providers: providers.isEmpty ? [_placeholderProvider(plugin)] : providers,
      // The engine listed nothing (still starting, or it failed): unknown,
      // not "no settings", so [learnUnknown] asks again and a source with
      // a preference screen does not lose its gear for good.
      hasSettings: providers.isEmpty ? null : providers.any((p) => p.hasSettings),
    );
    await _saveInstalled();
    publishInstalled();
  }

  /// The one provider a plugin shows with before the engine has said what it
  /// really registers: its own name, so it lists as installed and can be run.
  static AnProviderInfo _placeholderProvider(
    AnPluginInfo plugin,
  ) => AnProviderInfo(
    name: plugin.name,
    // No language of its own: the placeholder stands for the whole plugin,
    // and [AniyomiProvider.packageName] appends the language to keep sources
    // that share a name apart — a language here would suffix every id.
    lang: null,
    // Until the engine speaks: claim every category, so the install lists
    // under any Home filter, and offer a home page, so picking it attempts a
    // load and Home reports the engine instead of rendering an empty screen.
    types: const ['ANIME', 'MOVIE', 'TVSERIES', 'LIVE'],
    hasMainPage: true,
  );

  /// What an older build saved for that placeholder: no types, no sections,
  /// no engine-registered main URL and no home — which hid the install behind
  /// a Home filter and left an empty screen when it was picked.
  static bool _isLegacyPlaceholder(AnProviderInfo provider) =>
      provider.types.isEmpty &&
      provider.sections.isEmpty &&
      provider.mainUrl.isEmpty &&
      !provider.hasMainPage;

  /// Removes [plugin]'s `.jar` from this device and from the extension manager.
  Future<void> removePlugin(String internalName) async {
    await _loaded;
    final plugin = installed.remove(internalName);
    _channels.remove(internalName);
    if (plugin != null) {
      loadedJars.removeWhere((_, jar) => jar.jarUrl == plugin.info.url);
      try {
        // Forget the cached package too: a reinstall gets a fresh copy.
        await _host.unloadJar(plugin.info.url, forget: true);
      } catch (error) {
        talker.warning(
          '[Aniyomi] unloading ${plugin.info.name} failed: $error',
        );
      }
      try {
        final folder = AniyomiDiskFolder(await AniyomiPaths.root());
        await folder.deleteFile(plugin.filePath);
      } catch (error) {
        talker.warning('[Aniyomi] deleting ${plugin.info.name} failed: $error');
      }
    }
    await _saveInstalled();
    publishInstalled();
  }

  void _onEvent(Map<String, dynamic> event) {
    switch (event['event']) {
      case 'jarLoaded':
        final channelId = (event['channelId'] as num?)?.toInt() ?? -1;
        final jarUrl = event['jarUrl'] as String? ?? '';
        loadedJars[channelId] = AniyomiLoadedJar(
          channelId: channelId,
          jarUrl: jarUrl,
          providers: [],
        );
        // The engine loaded a jar by its URL: its providers address it from
        // now on without loading it again.
        for (final entry in installed.entries) {
          if (entry.value.info.url == jarUrl) _channels[entry.key] = channelId;
        }
      case 'providersListed':
        final channelId = (event['channelId'] as num?)?.toInt() ?? -1;
        final jar = loadedJars[channelId];
        if (jar != null) {
          // Codec maps are `Map<Object?, Object?>`; the cast this carried
          // threw on the first read of a provider.
          jar.providers = [
            for (final entry in (event['providers'] as List?) ?? const [])
              if (entry is Map) Map<String, dynamic>.from(entry),
          ];
          _adoptFromJar(jar);
        }
      case 'downloadProgress':
      case 'downloadFinished':
      case 'downloadFailed':
        _onDownloadEvent(event);
      case 'uiOpened':
      case 'uiClosed':
      case 'restartRequested':
        _onUiEvent(event);
    }
  }

  /// Takes what [jar] registered as what the installed plugin it came from
  /// registers, when they differ.
  void _adoptFromJar(AniyomiLoadedJar jar) {
    if (jar.providers.isEmpty) return;
    final providers = [
      for (final entry in jar.providers) AnProviderInfo.fromJson(entry),
    ];
    for (final entry in installed.entries) {
      if (entry.value.info.url == jar.jarUrl) {
        unawaited(_adoptProviders(entry.value, providers));
        return;
      }
    }
  }

  void _onDownloadEvent(Map<String, dynamic> event) {
    final id = (event['id'] as num?)?.toInt();
    if (id == null) return;
    switch (event['event']) {
      case 'downloadProgress':
        downloads[id] = AnDownload(
          id: id,
          jarUrl: event['jarUrl'] as String? ?? '',
          file: event['file'] as String? ?? '',
          size: (event['size'] as num?)?.toInt() ?? 0,
          status: 'downloading',
        );
      case 'downloadFinished':
        downloads[id] = AnDownload(
          id: id,
          jarUrl: event['jarUrl'] as String? ?? '',
          file: event['file'] as String? ?? '',
          size: (event['size'] as num?)?.toInt() ?? 0,
          status: 'done',
        );
      case 'downloadFailed':
        downloads[id] = AnDownload(
          id: id,
          jarUrl: event['jarUrl'] as String? ?? '',
          file: event['file'] as String? ?? '',
          size: (event['size'] as num?)?.toInt() ?? 0,
          status: 'failed',
        );
        loadError = event['error'] as String?;
    }
  }

  void _onUiEvent(Map<String, dynamic> event) {
    switch (event['event']) {
      case 'uiOpened':
        final session = (event['session'] as num?)?.toInt();
        if (session == null) return;
        sessions[session] = {
          'jarUrl': event['jarUrl'] as String?,
          'provider': event['provider'] as String?,
        };
      case 'uiClosed':
        final session = (event['session'] as num?)?.toInt();
        if (session != null) sessions.remove(session);
      case 'restartRequested':
        break;
    }
  }

  /// Loaded jars the engine is holding, by channel id.
  final Map<int, AniyomiLoadedJar> loadedJars = {};

  /// The extension manager source this publication belongs to.
  String get _aniyomiSource => 'aniyomi';
}

/// One Aniyomi provider (a `.jar`'s registered `Source`) as a SkyStream provider, so home,
/// search, details, the player and downloads use it like any other.
///
/// Built from what the plugin registered at install time; the engine only starts, and the
/// plugin only loads, when the provider is first used.
class AniyomiProvider extends SkyStreamProvider {
  AniyomiProvider({
    required this.plugin,
    required this.provider,
    required AniyomiEngineHost host,
    required Future<int> Function(AnInstalledPlugin plugin) ensureLoaded,
  }) : _host = host,
       _ensureLoaded = ensureLoaded;

  static const String idPrefix = 'aniyomi:';

  static String idFor(String internalName, String providerName) =>
      '$idPrefix$internalName/$providerName';

  /// The id of [provider] under [info]'s extension — the same computation
  /// [packageName] does, callable without an instance so ids can be matched
  /// across provider-list rebuilds (placeholder replaced by real sources).
  static String packageNameFor(AnPluginInfo info, AnProviderInfo provider) =>
      idFor(
        info.internalName,
        provider.lang == null || provider.lang!.isEmpty
            ? provider.name
            : '${provider.name} (${provider.lang})',
      );

  static bool isAniyomiId(String? id) => id != null && id.startsWith(idPrefix);

  final AnInstalledPlugin plugin;
  final AnProviderInfo provider;
  final AniyomiEngineHost _host;

  /// The channel the plugin's jar is loaded on, loading it on first use; see
  /// [AniyomiRepository.ensureLoaded].
  final Future<int> Function(AnInstalledPlugin plugin) _ensureLoaded;

  @override
  // One jar can register several sources under the same display name (a
  // language each: "AnimeWorld India" × bn/en/hi/…). The id carries the
  // language so every source is its own provider: a unique radio in the
  // selector and a restorable active-provider id.
  String get packageName => packageNameFor(plugin.info, provider);

  @override
  String get name => provider.name;

  @override
  String get mainUrl => provider.mainUrl;

  @override
  String? get checkSource => packageName;

  @override
  String get version => '${plugin.info.version}';

  @override
  List<String> get languages => switch (provider.lang) {
    // An empty language would read "Name ()" in the picker.
    final lang? when lang.isNotEmpty => [lang],
    _ => plugin.info.languages,
  };

  @override
  Set<ProviderType> get supportedTypes {
    final types = {for (final t in provider.types) _providerType(t)};
    return types.isEmpty ? {ProviderType.other} : types;
  }

  /// Runs [call] with the plugin's jar loaded, handing the engine the channel
  /// its screens and provider calls address — not a per-launch hash that means
  /// nothing to the engine. [kind] is the provider call it makes.
  Future<Map<String, dynamic>> _call(
    Future<Map<String, dynamic>> Function(AniyomiEngineHost engine, int channel)
    call, {
    String kind = 'call',
  }) async {
    try {
      final channel = await _ensureLoaded(plugin);
      return await call(_host, channel);
    } catch (error) {
      talker.warning('[Aniyomi] $name $kind failed: $error');
      rethrow;
    }
  }

  @override
  Future<List<MultimediaItem>> search(
    String query, {
    CancelToken? cancelToken,
  }) async {
    try {
      final result = await _call(
        (e, channel) => e.uiAction(
          channel,
          0,
          'search',
          query,
          provider.name,
          provider.lang,
        ),
        kind: 'search',
      );
      return _searchItems(_list(result['items']), provider: packageName);
    } catch (error) {
      talker.warning('[Aniyomi] $name search failed: $error');
      return const [];
    }
  }

  @override
  Future<Map<String, List<MultimediaItem>>> getHome() async {
    if (!provider.hasMainPage) return const {};
    final sections = provider.sections.isEmpty
        ? <String?>[null]
        : provider.sections.cast<String?>();
    final pages = List<Map<String, List<MultimediaItem>>>.filled(
      sections.length,
      const {},
    );
    Object? failure;
    List<String>? engineNames;
    // Rows the engine answered, even with nothing in them: an empty row is an
    // answer, not a failure to retry.
    final answered = <String>{};

    Future<Map<String, List<MultimediaItem>>> fetchSection(
      String? section,
    ) async {
      try {
        final result = await _call(
          (e, channel) => e.uiAction(
            channel,
            0,
            'home',
            section,
            provider.name,
            provider.lang,
          ),
          kind: 'home',
        );
        // The engine names every row it can serve once a page has been
        // fetched: AnimeStream-family sources only build their filter lists
        // then, so genre rows are named here and not in the descriptor.
        final names = <String>[];
        for (final value in _list(result['names'])) {
          final name = _text(value);
          if (name != null && name.isNotEmpty) names.add(name);
        }
        if (names.isNotEmpty) engineNames = names;
        final page = <String, List<MultimediaItem>>{};
        for (final resultSection in _list(result['sections'])) {
          final items = _list(resultSection['items']);
          final sectionName = _text(resultSection['name']) ?? provider.name;
          final error = resultSection['error'];
          if (error == null) answered.add(sectionName);
          if (error != null) {
            // A failed section is why Home would render nothing; keep it
            // so an empty result reports the reason instead of silently
            // showing a blank screen.
            failure ??= Exception('$sectionName: $error');
            talker.warning(
              '[Aniyomi] $name home section $sectionName failed: $error',
            );
            continue;
          }
          if (items.isNotEmpty) {
            page[sectionName] = _searchItems(items);
          }
        }
        return page;
      } catch (error) {
        failure ??= error;
        talker.warning('[Aniyomi] $name home section $section failed: $error');
        return const {};
      }
    }

    var next = 0;
    Future<void> worker() async {
      while (next < sections.length) {
        final index = next++;
        pages[index] = await fetchSection(sections[index]);
      }
    }

    await Future.wait([for (var i = 0; i < sections.length; i++) worker()]);
    final home = {for (final page in pages) ...page};

    // Second wave: rows the engine only named after the first fetch (the
    // genre rows above), and any base row whose first attempt failed — not
    // rows that answered empty, which would cost every Home load a second
    // round trip for nothing.
    final missing = [
      for (final name in engineNames ?? const <String>[])
        if (!home.containsKey(name) && !answered.contains(name)) name,
    ];
    if (missing.isNotEmpty) {
      final extra = await Future.wait([
        for (final name in missing) fetchSection(name),
      ]);
      for (final page in extra) {
        home.addAll(page);
      }
    }

    if (home.isEmpty) {
      // HomeSuccess with nothing in it draws a blank screen; every empty
      // path must surface as the error state instead.
      throw failure ?? Exception('$name returned no home content');
    }
    return home;
  }

  @override
  Future<HomeSectionPage?> getHomeSection(String section, int page) async {
    if (!provider.hasMainPage) return null;
    final result = await _call(
      (e, channel) => e.uiAction(
        channel,
        0,
        'homePage',
        {'section': section, 'page': page},
        provider.name,
        provider.lang,
      ),
      kind: 'home',
    );
    return HomeSectionPage(
      items: _searchItems(_list(result['items'])),
      hasNext: result['hasNext'] == true,
    );
  }

  @override
  Future<MultimediaItem> getDetails(String url) async {
    final result = await _call(
      (e, channel) =>
          e.uiAction(channel, 0, 'details', url, provider.name, provider.lang),
      kind: 'load',
    );
    return _details(
      result,
      url: url,
      packageName: packageName,
      providerName: provider.name,
    );
  }

  static MultimediaItem _details(
    Map<String, dynamic> result, {
    required String url,
    required String packageName,
    required String providerName,
  }) {
    final type = _contentType(result['type'] as String?);
    final title = result['name'] as String? ?? '';
    final episodes = <Episode>[];

    final dataUrl = (result['dataUrl'] as String?)?.trim();
    final magnet = result['magnet'] as String? ?? result['torrent'] as String?;
    if (dataUrl != null && dataUrl.isNotEmpty) {
      episodes.add(
        Episode(name: title, url: _token(dataUrl), season: 1, episode: 1),
      );
    } else if (magnet != null) {
      episodes.add(
        Episode(
          name: title,
          url: _token(magnet, torrent: true),
          season: 1,
          episode: 1,
        ),
      );
    } else {
      final raw = _list(result['episodes']);
      for (var i = 0; i < raw.length; i++) {
        final episode = _episode(raw[i], i);
        if (episode != null) episodes.add(episode);
      }
    }

    final poster = _text(result['posterUrl']);
    final background = _text(result['backgroundPosterUrl']);
    final syncIds = <String, String>{
      for (final entry in ((result['syncIds'] as Map?) ?? const {}).entries)
        '${entry.key}': '${entry.value}',
    };
    final imdb = syncIds['imdb'];

    return MultimediaItem(
      title: title,
      url: url,
      posterUrl: poster ?? background ?? '',
      bannerUrl: background,
      logoUrl: _text(result['logoUrl']),
      description: _decode(result['plot'] as String?),
      contentType: type,
      provider: packageName,
      headers: _stringMap(result['posterHeaders']),
      year: (result['year'] as num?)?.toInt(),
      score: (result['score'] as num?)?.toDouble(),
      duration: (result['duration'] as num?)?.toInt(),
      status: switch (result['showStatus']) {
        'Completed' => ShowStatus.completed,
        'Ongoing' => ShowStatus.ongoing,
        _ => ShowStatus.unknown,
      },
      tags: [...?(result['tags'] as List?)?.whereType<String>()],
      contentRating: _text(result['contentRating']),
      cast: [for (final actor in _list(result['actors'])) _actor(actor)],
      trailers: [
        for (final trailer in _list(result['trailers']))
          if (_text(trailer['url']) != null) _trailer(trailer),
      ],
      recommendations: _searchItems([
        for (final rec in _list(result['recommendations']))
          if (rec['apiName'] == providerName) rec,
      ], provider: packageName),
      syncData: syncIds.isEmpty ? null : syncIds,
      tmdbId: int.tryParse(syncIds['tmdb'] ?? ''),
      imdbId: imdb != null && RegExp(r'^tt\d{6,}$').hasMatch(imdb)
          ? imdb
          : null,
      nextAiring: _nextAiring(result['nextAiring'], DateTime.now()),
      comingSoon: result['comingSoon'] == true,
      seasonNames: [
        for (final season in _list(result['seasonNames']))
          if (season['season'] is num) SeasonName.fromJson(season),
      ],
      episodes: episodes,
      episodesError: result['episodesError'] as String?,
    );
  }

  static Episode? _episode(Map<String, dynamic> ep, int index) {
    final data = ep['data'];
    if (data is! String || data.isEmpty) return null;
    final number = (ep['episode'] as num?)?.toInt() ?? index + 1;
    final name = (ep['name'] as String?)?.trim();
    final millis = (ep['date'] as num?)?.toInt();
    final airedAt = millis == null || millis.abs() > _maxDateMs
        ? null
        : DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
    return Episode(
      name: name != null && name.isNotEmpty
          ? _unescape.convert(name)
          : 'Episode $number',
      url: _token(data),
      season: (ep['season'] as num?)?.toInt() ?? 1,
      episode: number,
      description: _decode(ep['description'] as String?),
      posterUrl: ep['posterUrl'] as String?,
      rating: (ep['score'] as num?)?.toDouble(),
      runtime: (ep['runTime'] as num?)?.toInt(),
      airedAt: airedAt,
      airDate: airedAt?.toIso8601String().substring(0, 10),
      dubStatus: switch ((ep['dub'] as String?)?.toLowerCase()) {
        'dubbed' => DubStatus.dubbed,
        'subbed' => DubStatus.subbed,
        _ => DubStatus.none,
      },
    );
  }

  static Actor _actor(Map<String, dynamic> actor) {
    final role = _text(actor['role']);
    final voice = actor['voiceActor'] is Map
        ? Map<String, dynamic>.from(actor['voiceActor'] as Map)
        : null;
    return Actor(
      name: actor['name'] as String? ?? '',
      image: _text(actor['image']),
      role: role ?? _text(actor['roleString']),
      roleIsEnum: role != null,
      voiceActor: voice == null
          ? null
          : Actor(
              name: voice['name'] as String? ?? '',
              image: _text(voice['image']),
            ),
    );
  }

  static Trailer _trailer(Map<String, dynamic> trailer) {
    final referer = _text(trailer['referer']);
    final headers = _stringMap(trailer['headers']) ?? <String, String>{};
    if (referer != null && !headers.keys.any((k) => k.toLowerCase() == 'referer')) headers['Referer'] = referer;
    return Trailer(
      url: (trailer['url'] as String).trim(),
      raw: trailer['raw'] == true,
      referer: referer,
      headers: headers.isEmpty ? null : headers,
    );
  }

  static const _maxDateMs = 8640000000000000;

  static NextAiring? _nextAiring(Object? value, DateTime now) {
    if (value is! Map) return null;
    final unixTime = (value['unixTime'] as num?)?.toInt();
    final episode = (value['episode'] as num?)?.toInt();
    if (unixTime == null || episode == null || unixTime.abs() > _maxDateMs ~/ 1000) return null;
    if (unixTime * 1000 <= now.millisecondsSinceEpoch) return null;
    return NextAiring(
      episode: episode,
      unixTime: unixTime,
      season: (value['season'] as num?)?.toInt(),
    );
  }

  static String? _text(Object? value) {
    final text = value is String ? value.trim() : null;
    return text == null || text.isEmpty ? null : text;
  }

  static String? _decode(String? text) =>
      text == null ? null : _unescape.convert(text);

  static Map<String, String>? _stringMap(Object? value) {
    if (value is! Map || value.isEmpty) return null;
    return {
      for (final entry in value.entries) '${entry.key}': '${entry.value}',
    };
  }

  @override
  Future<List<StreamResult>> loadStreams(String url) async {
    final (:data, :torrent) = _decodeToken(url);
    if (torrent) return [StreamResult(url: data, source: 'Torrent', providerName: provider.name)];

    final result = await _call(
      (e, channel) => e.uiAction(
        channel,
        0,
        'loadStreams',
        data,
        provider.name,
        provider.lang,
      ),
      kind: 'loadLinks',
    );

    final links = _list(result['links']);
    if (links.isEmpty && result['fullScreen'] == true) throw const ExtensionScreenEnded();
    final subtitles = await _subtitles(_list(result['subtitles']));
    final streams = <StreamResult>[];
    for (final link in links) {
      final target = link['url'];
      if (target is! String || target.isEmpty) continue;
      streams.add(
        StreamResult(
          url: target,
          source: _label(link),
          providerName: provider.name,
          quality: _adaptiveQuality(link),
          headers: _headers(link),
          subtitles: subtitles,
          drmKid: (link['drm'] as Map?)?['kid'] as String?,
          drmKey: (link['drm'] as Map?)?['key'] as String?,
          licenseUrl: (link['drm'] as Map?)?['licenseUrl'] as String?,
        ),
      );
    }
    return streams;
  }

  static List<MultimediaItem> _searchItems(
    List<Map<String, dynamic>> raw, {
    String? provider,
  }) {
    final items = <MultimediaItem>[];
    for (final entry in raw) {
      final item = _searchItem(entry, provider: provider);
      if (item != null) items.add(item);
    }
    return items;
  }

  static MultimediaItem? _searchItem(
    Map<String, dynamic> entry, {
    String? provider,
  }) {
    final url = entry['url'];
    if (url is! String || url.isEmpty) return null;
    final name = entry['name'];
    final poster = entry['posterUrl'];
    final type = entry['type'];
    return MultimediaItem(
      title: name is String ? name : '',
      url: url,
      posterUrl: poster is String ? poster : '',
      contentType: _contentType(type is String ? type : null),
      provider: provider,
      year: (entry['year'] as num?)?.toInt(),
      headers: _stringMap(entry['posterHeaders']),
    );
  }

  static String token(String data, {bool torrent = false}) =>
      _token(data, torrent: torrent);

  static ({String data, bool torrent}) decodeToken(String token) =>
      _decodeToken(token);

  static String label(Map<String, dynamic> link) => _label(link);

  static int? adaptiveQuality(Map<String, dynamic> link) =>
      _adaptiveQuality(link);

  static MultimediaContentType contentType(String? type) => _contentType(type);

  static String _token(String data, {bool torrent = false}) =>
      '${torrent ? 'cs3torrent' : 'cs3data'}:${base64Url.encode(utf8.encode(data))}';

  static ({String data, bool torrent}) _decodeToken(String token) {
    final colon = token.indexOf(':');
    final scheme = colon < 0 ? '' : token.substring(0, colon);
    if (scheme != 'cs3data' && scheme != 'cs3torrent') return (data: token, torrent: false);
    return (
      data: utf8.decode(base64Url.decode(token.substring(colon + 1))),
      torrent: scheme == 'cs3torrent',
    );
  }

  static String _label(Map<String, dynamic> link) {
    final raw = link['name'];
    final source = link['source'];
    final name = raw is String && raw.trim().isNotEmpty
        ? raw
        : (source is String ? source : 'Link');
    final quality = link['quality'];
    final height = quality is num ? quality.toInt() : 0;
    final known = height > 0 && height != 400 && !name.contains('${height}p');
    return known ? '$name · ${height}p' : name;
  }

  static int? _adaptiveQuality(Map<String, dynamic> link) {
    final quality = link['quality'];
    final height = quality is num ? quality.toInt() : 0;
    final known = height > 0 && height != 400;
    // The height the plugin gave is the stream's quality; only an M3U8 that
    // names none is the player's adaptive `0`.
    if (known) return height;
    return link['type'] == 'M3U8' && !_labelStatesQuality(_label(link))
        ? 0
        : null;
  }

  static bool _labelStatesQuality(String label) {
    return RegExp(r'\d+p|HD|4K|SD|UHQ|HQ|LQ').hasMatch(label);
  }

  static Map<String, String>? _headers(Map<String, dynamic> link) {
    final headers = <String, String>{
      ...?(link['headers'] as Map?)?.map((k, v) => MapEntry('$k', '$v')),
    };
    final referer = link['referer'] as String?;
    if (referer != null &&
        referer.isNotEmpty &&
        !headers.keys.any((k) => k.toLowerCase() == 'referer')) {
      headers['Referer'] = referer;
    }
    return headers.isEmpty ? null : headers;
  }

  static Future<List<SubtitleFile>> _subtitles(
    List<Map<String, dynamic>> raw,
  ) async {
    final files = <SubtitleFile>[];
    for (final sub in raw) {
      final address = sub['url'];
      if (address is! String || address.isEmpty) continue;
      // A subtitle's own headers have nowhere to ride yet: SubtitleFile carries
      // only the address, so the player fetches it as it is.
      final lang = _text(sub['lang']) ?? 'Unknown';
      files.add(SubtitleFile(url: address, label: lang, lang: lang));
    }
    return files;
  }

  static List<Map<String, dynamic>> _list(Object? value) => [
    for (final entry in (value as List?) ?? const [])
      if (entry is Map) Map<String, dynamic>.from(entry),
  ];

  /// The type [type] names, whichever way it is spelled: items carry
  /// CloudStream's names (`Anime`, `Movie`), sources their own (`ANIME`,
  /// `LIVE`), and neither should read as `other` because of its case.
  static MultimediaContentType _contentType(String? type) =>
      switch (type?.toLowerCase()) {
        'tvseries' ||
        'cartoon' ||
        'asiandrama' ||
        'documentary' => MultimediaContentType.series,
        'anime' || 'ova' => MultimediaContentType.anime,
        'live' => MultimediaContentType.livestream,
        'movie' ||
        'animemovie' ||
        'torrent' ||
        'nsfw' ||
        'video' => MultimediaContentType.movie,
        _ => MultimediaContentType.other,
      };

  static ProviderType _providerType(String type) =>
      switch (_contentType(type)) {
        MultimediaContentType.movie => ProviderType.movie,
        MultimediaContentType.series => ProviderType.series,
        MultimediaContentType.anime => ProviderType.anime,
        MultimediaContentType.livestream => ProviderType.livestream,
        MultimediaContentType.other => ProviderType.other,
      };
}

/// One index read: its plugins, plus what the repository says of itself
/// when its format carries that (the protobuf index and `repo.json` do).
typedef _FetchedIndex = ({
  List<AnPluginInfo> plugins,
  String? name,
  String? description,
  String? website,
});

/// The line under an extension naming its sources; null when its one source
/// is the extension itself under the same name.
String? _sourcesLine(String name, List<AnSourceInfo> sources) {
  final names = <String>{
    for (final source in sources)
      if (source.name.isNotEmpty) source.name,
  }.toList();
  if (names.isEmpty) return null;
  if (names.length == 1 && names.single.toLowerCase() == name.toLowerCase()) {
    return null;
  }
  return names.join(', ');
}

final _unescape = HtmlUnescape();

/// One of Aniyomi's saved JSON files under [AniyomiPaths.root]: written
/// through a temp file and a rename, so a save never leaves half a file, and
/// one write at a time, so two saves cannot interleave.
class _AnJsonFile {
  _AnJsonFile(this.name);

  final String name;
  Future<void> _writing = Future<void>.value();

  Future<File> _file() async =>
      File('${(await AniyomiPaths.root()).path}/$name');

  /// The file's content, or null if there is none or it does not read.
  Future<Object?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      return jsonDecode(await file.readAsString());
    } catch (error) {
      talker.warning('[Aniyomi] $name does not read: $error');
      return null;
    }
  }

  Future<void> write(Object? Function() content) =>
      _writing = _writing.then((_) async {
        try {
          final file = await _file();
          final temp = File('${file.path}.tmp');
          await temp.writeAsString(jsonEncode(content()), flush: true);
          await temp.rename(file.path);
        } catch (error) {
          talker.warning('[Aniyomi] saving $name failed: $error');
        }
      });
}

/// One decoded protobuf field: a tag with whichever value its wire type held.
class _PbField {
  const _PbField(this.field, {this.varint, this.bytes});

  final int field;
  final int? varint;
  final List<int>? bytes;

  /// The field as text when it was length delimited and decodes as UTF-8.
  String? get text {
    final raw = bytes;
    if (raw == null) return null;
    try {
      return utf8.decode(raw);
    } on FormatException {
      return null;
    }
  }
}
