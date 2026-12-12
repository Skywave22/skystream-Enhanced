/// Vega provider sources and installed providers, published to the app as
/// CloudStream and Aniyomi providers are:
///
/// - [addSource] reads a shortcode or link ([parseVegaSource]) and keeps the
///   source once its manifest loads;
/// - [install] downloads a provider's modules, [uninstall] removes them;
/// - every installed provider is published to the extension manager, so it
///   shows on Home, in search and in the provider list.
///
/// Nothing is built in: the person adds the sources they want.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../extensions/base_provider.dart';
import '../extensions/extension_manager.dart';
import '../logger/app_logger.dart';
import '../network/dio_client_provider.dart';
import 'vega_provider.dart';
import 'vega_runtime.dart';
import 'vega_settings.dart';
import 'vega_source.dart';

final vegaRepositoryProvider = Provider<VegaRepository>((ref) {
  final repository = VegaRepository(
    publish: (providers) => ref
        .read(extensionManagerProvider.notifier)
        .setExternalProviders(VegaRepository.externalSource, providers),
    expect: () => ref
        .read(extensionManagerProvider.notifier)
        .expectExternalSource(VegaRepository.externalSource),
    fetch: (url, {fresh = false}) async {
      final response = await ref.read(dioClientProvider).get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 20),
          headers: fresh ? const {'Cache-Control': 'no-cache'} : null,
        ),
      );
      return response.data ?? '';
    },
  );
  repository.start();
  ref.onDispose(repository.dispose);
  return repository;
});

/// Fetches [url] as text; [fresh] asks past caches.
typedef VegaFetch = Future<String> Function(String url, {bool fresh});

class VegaRepository extends ChangeNotifier implements VegaHost {
  VegaRepository({
    required void Function(List<SkyStreamProvider> providers) publish,
    required VegaFetch fetch,
    void Function()? expect,
    VegaRuntime? runtime,
    Future<Directory> Function()? root,
  }) : _publish = publish,
       _fetch = fetch,
       _expect = expect,
       _runtime = runtime,
       _root = root ?? _defaultRoot;

  /// The extension manager's name for what this publishes.
  static const String externalSource = 'vega';

  /// Modules every provider has, and those only some have.
  static const requiredModules = ['catalog', 'posts', 'meta', 'stream'];
  static const optionalModules = ['episodes', 'settings'];

  final void Function(List<SkyStreamProvider> providers) _publish;
  final VegaFetch _fetch;
  final void Function()? _expect;
  final Future<Directory> Function() _root;
  VegaRuntime? _runtime;

  /// The sources the person added, in the order added.
  final List<VegaSource> sources = [];

  /// Each source's manifest as last loaded, by source key.
  final Map<String, List<VegaManifestEntry>> manifests = {};

  /// Why a source's manifest didn't load, by source key.
  final Map<String, String> manifestErrors = {};

  /// Installed providers, by provider id.
  final Map<String, VegaInstalled> installed = {};

  /// Providers being installed or updated, by provider id.
  final Set<String> working = {};

  /// Whether Vega providers are published: the screen's switch.
  bool enabled = true;

  final Map<String, VegaProviderState> _states = {};
  final Map<String, VegaProvider> _providers = {};
  final Map<String, String> _code = {};
  final Map<String, ({Map<String, dynamic> urls, DateTime at})> _baseUrls = {};
  final Map<String, Future<Map<String, dynamic>>> _baseUrlsLoading = {};
  Timer? _stateSave;
  final Set<String> _dirtyStates = {};
  Future<void> _writes = Future<void>.value();
  Future<void> _loaded = Future<void>.value();
  bool _disposed = false;

  static Future<Directory> _defaultRoot() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/vega');

  @override
  VegaRuntime get runtime => _runtime ??= VegaRuntime();

  /// Completes once what this device saved has been read and published.
  Future<void> get loaded => _loaded;

  /// Declares the source to the extension manager and reads what is saved,
  /// so a saved active Vega provider is waited for, not forgotten.
  void start() {
    _expect?.call();
    _loaded = load();
  }

  /// The last write [dispose] started, for tests that delete the folder.
  @visibleForTesting
  Future<void> closed = Future.value();

  @override
  void dispose() {
    _disposed = true;
    _stateSave?.cancel();
    unawaited(closed = _flushStates());
    _runtime?.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- persistence

  Future<File> _file(String name) async => File('${(await _root()).path}/$name');

  Future<Object?> _readJson(String name) async {
    try {
      final file = await _file(name);
      if (!await file.exists()) return null;
      return jsonDecode(await file.readAsString());
    } catch (error) {
      talker.warning('[Vega] could not read $name: $error');
      return null;
    }
  }

  /// Writes run one after another, each whole before it replaces the file.
  Future<void> _writeJson(String name, Object? Function() content) =>
      _writes = _writes.then((_) async {
        try {
          final file = await _file(name);
          await file.parent.create(recursive: true);
          final temp = File('${file.path}.tmp');
          await temp.writeAsString(jsonEncode(content()));
          await temp.rename(file.path);
        } catch (error) {
          talker.warning('[Vega] could not write $name: $error');
        }
      });

  /// A file-name-safe name for [id].
  static String _safe(String id) => sha1.convert(utf8.encode(id)).toString();

  Future<void> load() async {
    try {
      final config = await _readJson('config.json');
      if (config is Map && config['enabled'] is bool) {
        enabled = config['enabled'] as bool;
      }
      final savedSources = await _readJson('sources.json');
      sources
        ..clear()
        ..addAll([
          if (savedSources is List)
            for (final item in savedSources) ?VegaSource.fromJson(item),
        ]);
      final savedInstalled = await _readJson('installed.json');
      installed
        ..clear()
        ..addEntries([
          if (savedInstalled is List)
            for (final item in savedInstalled)
              if (VegaInstalled.fromJson(item) case final plugin?)
                MapEntry(plugin.id, plugin),
        ]);
    } finally {
      // Always answer the extension manager, even with nothing installed.
      _publishInstalled();
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _saveSources() =>
      _writeJson('sources.json', () => [for (final s in sources) s.toJson()]);

  Future<void> _saveInstalled() => _writeJson(
    'installed.json',
    () => [for (final plugin in installed.values) plugin.toJson()],
  );

  Future<void> _saveConfig() =>
      _writeJson('config.json', () => {'enabled': enabled});

  // ------------------------------------------------------------- publishing

  void _publishInstalled() {
    final next = <SkyStreamProvider>[];
    if (enabled) {
      for (final plugin in installed.values) {
        final cached = _providers[plugin.id];
        // The same instance while nothing changed: a new one for the active
        // provider would make Home load again.
        if (cached != null &&
            cached.installed.entry.version == plugin.entry.version &&
            cached.installed.source == plugin.source) {
          next.add(cached);
        } else {
          final provider = VegaProvider(installed: plugin, host: this);
          _providers[plugin.id] = provider;
          next.add(provider);
        }
      }
    }
    _providers.removeWhere((id, _) => !installed.containsKey(id));
    _publish(next);
  }

  /// The provider for installed [id], published or not (Vega may be turned
  /// off while its settings are changed); null when [id] isn't installed.
  VegaProvider? providerFor(String id) {
    final plugin = installed[id];
    if (plugin == null) return null;
    final cached = _providers[id];
    // The published instance when it is this install, so a settings change
    // resets what the active provider built.
    if (cached != null &&
        cached.installed.entry.version == plugin.entry.version &&
        cached.installed.source == plugin.source) {
      return cached;
    }
    return VegaProvider(installed: plugin, host: this);
  }

  /// Whether each installed version's settings module declares any field,
  /// by `id@version`, once [learnSettings] asked it.
  final Map<String, bool> _settingsFields = {};
  final Set<String> _settingsAsked = {};
  Future<void>? _learningSettings;

  static String _settingsKey(VegaInstalled plugin) => '${plugin.id}@${plugin.entry.version}';

  /// Whether [plugin] gets a settings gear, the way vega-app decides it
  /// and no wider:
  ///
  /// - it needs a settings module - code defining `getSettingsSchema`,
  ///   which is all vega-app ever calls for the screen;
  /// - once [learnSettings] asked that module, its answer decides: fields,
  ///   a gear; none, no gear;
  /// - until then, or when the module cannot be read, the manifest's
  ///   `hasSettings` decides, as it does in vega-app. A provider that did
  ///   not declare settings and whose schema cannot be read gets none: no
  ///   gear is offered on a guess.
  bool offersSettings(VegaInstalled plugin) {
    if (!plugin.modules.contains('settings')) return false;
    return _settingsFields[_settingsKey(plugin)] ?? plugin.entry.hasSettings;
  }

  /// Asks each installed provider with a settings module, one at a time and
  /// once per version, whether it declares any field. A provider that
  /// declares none loses its gear.
  Future<void> learnSettings() => _learningSettings ??= () async {
    try {
      await _loaded;
      // Until none is left unasked: one installed meanwhile is asked too.
      while (!_disposed) {
        final plugin = installed.values
            .where((p) => p.modules.contains('settings') && !_settingsAsked.contains(_settingsKey(p)))
            .firstOrNull;
        if (plugin == null) break;
        final key = _settingsKey(plugin);
        _settingsAsked.add(key);
        final before = offersSettings(plugin);
        // What an earlier version saved as the module may be a host's page
        // for a file it does not have; that is no settings screen.
        final text = await code(plugin, 'settings');
        if (text == null || !isVegaSettingsModule(text)) {
          _settingsFields[key] = false;
        } else {
          final provider = providerFor(plugin.id);
          if (provider == null) continue;
          try {
            final fields = await provider.settings(personWaiting: false);
            _settingsFields[key] = fields.isNotEmpty;
          } catch (error) {
            // Not known: the manifest's word stands, and a declared
            // provider's dialog shows the error.
            talker.debug('[Vega] settings of ${plugin.id} unreadable: $error');
          }
        }
        if (offersSettings(plugin) != before && !_disposed) notifyListeners();
      }
    } finally {
      _learningSettings = null;
    }
  }();

  void setEnabled(bool value) {
    if (enabled == value) return;
    enabled = value;
    _publishInstalled();
    unawaited(_saveConfig());
    notifyListeners();
  }

  // ---------------------------------------------------------------- sources

  /// Adds the source [input] names (a shortcode or link) once its manifest
  /// loads. Throws [VegaSourceException] for input that names none, one
  /// already added, or a manifest that can't be read.
  Future<VegaSource> addSource(String input) async {
    await _loaded;
    final source = parseVegaSource(input);
    if (sources.any((s) => s.key == source.key)) {
      throw VegaSourceException('${source.key} is already added');
    }
    final entries = await _loadManifest(source, fresh: true);
    sources.add(source);
    manifests[source.key] = entries;
    manifestErrors.remove(source.key);
    await _saveSources();
    notifyListeners();
    return source;
  }

  /// Removes [key]'s source and every provider installed from it.
  Future<void> removeSource(String key) async {
    await _loaded;
    sources.removeWhere((s) => s.key == key);
    manifests.remove(key);
    manifestErrors.remove(key);
    final doomed = [
      for (final plugin in installed.values)
        if (plugin.source.key == key) plugin.id,
    ];
    for (final id in doomed) {
      await _forget(id);
    }
    await _saveSources();
    await _saveInstalled();
    _publishInstalled();
    notifyListeners();
  }

  Future<List<VegaManifestEntry>> _loadManifest(
    VegaSource source, {
    bool fresh = false,
  }) async {
    final url = fresh
        ? '${source.manifest}${source.manifest.contains('?') ? '&' : '?'}'
              't=${DateTime.now().millisecondsSinceEpoch}'
        : source.manifest;
    try {
      return VegaManifestEntry.listFrom(jsonDecode(await _fetch(url, fresh: fresh)));
    } on FormatException {
      throw const VegaSourceException('That address has no Vega manifest');
    } catch (error) {
      throw VegaSourceException('Could not load the manifest: ${_reason(error)}');
    }
  }

  /// How long a failed module download waits before its second try.
  @visibleForTesting
  static Duration retryDelay = const Duration(milliseconds: 800);

  /// [error] says the file is not there (as opposed to not reachable).
  @visibleForTesting
  static bool moduleAbsent(Object error) {
    if (error is FormatException) return true;
    if (error is DioException) {
      final status = error.response?.statusCode;
      return status == 404 || status == 410 || status == 403;
    }
    if (error is HttpException) return error.message.startsWith('404');
    return false;
  }

  static String _reason(Object error) => error is DioException
      ? (error.response?.statusCode != null
            ? 'HTTP ${error.response!.statusCode}'
            : (error.message ?? error.type.name))
      : error.toString();

  /// Loads every source's manifest; returns how many installed providers
  /// have a newer version.
  Future<int> refresh({bool fresh = true}) async {
    await _loaded;
    await Future.wait([
      for (final source in [...sources])
        _loadManifest(source, fresh: fresh).then(
          (entries) {
            manifests[source.key] = entries;
            manifestErrors.remove(source.key);
          },
          onError: (Object error) {
            manifestErrors[source.key] = error.toString();
          },
        ),
    ]);
    if (!_disposed) notifyListeners();
    return updates().length;
  }

  /// Installed providers whose source offers a newer version, by id.
  Map<String, VegaManifestEntry> updates() => {
    for (final plugin in installed.values)
      if (manifests[plugin.source.key]
              ?.where((e) => e.value == plugin.entry.value)
              .firstOrNull
          case final offered?
          when isNewerVegaVersion(offered.version, plugin.entry.version))
        plugin.id: offered,
  };

  // --------------------------------------------------------------- install

  /// Downloads [entry]'s modules from [source] and publishes it; also how a
  /// provider is updated. Throws when a module every provider has is missing.
  Future<void> install(VegaSource source, VegaManifestEntry entry) async {
    await _loaded;
    final id = VegaProvider.idFor(source.key, entry.value);
    if (!working.add(id)) return;
    notifyListeners();
    try {
      final base = vegaProviderFilesUrl(source, entry.value, entry.path);
      final fresh = entry.version;
      final code = <String, String>{};
      Future<void> download(String module, {required bool required}) async {
        Future<String> once() async {
          final text = await _fetch('$base/$module.js?v=$fresh', fresh: true);
          if (text.trim().isEmpty) throw const FormatException('empty file');
          // A host's page for a file it does not have is not code, and a
          // settings file without getSettingsSchema is no settings screen:
          // both count as the module not being there.
          if (!looksLikeVegaModule(text)) {
            throw const FormatException('not a provider module');
          }
          if (module == 'settings' && !isVegaSettingsModule(text)) {
            throw const FormatException('no getSettingsSchema');
          }
          return text;
        }

        try {
          try {
            code[module] = await once();
          } catch (error) {
            // A provider without the module answers "not found"; anything
            // else (a timeout, a 5xx) is the network, worth one more try.
            if (!required && moduleAbsent(error)) return;
            await Future<void>.delayed(retryDelay);
            code[module] = await once();
          }
        } catch (error) {
          // An optional module that is there but did not arrive fails the
          // install too: kept quiet, it left a series without episodes or a
          // provider without its settings until the next update.
          if (!required && moduleAbsent(error)) return;
          throw VegaSourceException(
            '${entry.displayName}: $module.js could not be downloaded '
            '(${_reason(error)})',
          );
        }
      }

      await Future.wait([
        for (final module in requiredModules) download(module, required: true),
        for (final module in optionalModules) download(module, required: false),
      ]);

      final folder = Directory('${(await _root()).path}/code/${_safe(id)}');
      await folder.create(recursive: true);
      for (final module in [...requiredModules, ...optionalModules]) {
        final file = File('${folder.path}/$module.js');
        final text = code[module];
        if (text != null) {
          await file.writeAsString(text);
        } else if (await file.exists()) {
          await file.delete();
        }
      }
      _code.removeWhere((key, _) => key.startsWith('$id|'));
      installed[id] = VegaInstalled(
        source: source,
        entry: entry,
        modules: code.keys.toSet(),
      );
      await _saveInstalled();
      _publishInstalled();
    } finally {
      working.remove(id);
      if (!_disposed) notifyListeners();
    }
  }

  /// Installs the newer version [updates] lists for [id].
  Future<void> update(String id) async {
    final plugin = installed[id];
    final offered = updates()[id];
    if (plugin == null || offered == null) return;
    await install(plugin.source, offered);
  }

  Future<void> uninstall(String id) async {
    await _loaded;
    if (!installed.containsKey(id)) return;
    await _forget(id);
    await _saveInstalled();
    _publishInstalled();
    notifyListeners();
  }

  /// Takes [id] off the device: its modules, its code in memory and what it
  /// kept between calls.
  Future<void> _forget(String id) async {
    installed.remove(id);
    _code.removeWhere((key, _) => key.startsWith('$id|'));
    _states.remove(id);
    _dirtyStates.remove(id);
    try {
      final root = (await _root()).path;
      final code = Directory('$root/code/${_safe(id)}');
      if (await code.exists()) await code.delete(recursive: true);
      final state = File('$root/state/${_safe(id)}.json');
      if (await state.exists()) await state.delete();
    } catch (error) {
      talker.warning('[Vega] could not remove $id: $error');
    }
  }

  // ------------------------------------------------------------ VegaHost

  /// Code of a few providers is kept in memory: one Home load calls the
  /// same module once per row.
  static const int _maxCodeEntries = 24;

  @override
  Future<String?> code(VegaInstalled plugin, String module) async {
    final key = '${plugin.id}|$module';
    final cached = _code.remove(key);
    if (cached != null) return _code[key] = cached;
    if (!plugin.modules.contains(module)) return null;
    try {
      final file = File(
        '${(await _root()).path}/code/${_safe(plugin.id)}/$module.js',
      );
      if (!await file.exists()) return null;
      final text = await file.readAsString();
      _code[key] = text;
      while (_code.length > _maxCodeEntries) {
        _code.remove(_code.keys.first);
      }
      return text;
    } catch (error) {
      talker.warning('[Vega] could not read ${plugin.id} $module: $error');
      return null;
    }
  }

  /// What [providerId] kept, read from disk the first time it is asked for.
  @override
  Future<VegaProviderState> stateOf(String providerId) async {
    final known = _states[providerId];
    if (known != null) return known;
    final saved = await _readJson('state/${_safe(providerId)}.json');
    return _states.putIfAbsent(
      providerId,
      () => VegaProviderState.fromJson(saved),
    );
  }

  @override
  void saveState(String providerId, VegaProviderState state) {
    if (!installed.containsKey(providerId)) return;
    _states[providerId] = state;
    _dirtyStates.add(providerId);
    // Calls come in bursts (a Home load); one write after the burst.
    _stateSave ??= Timer(const Duration(seconds: 2), () {
      _stateSave = null;
      unawaited(_flushStates());
    });
  }

  Future<void> _flushStates() async {
    final ids = [..._dirtyStates];
    _dirtyStates.clear();
    for (final id in ids) {
      final state = _states[id];
      if (state != null) {
        await _writeJson('state/${_safe(id)}.json', state.toJson);
      }
    }
  }

  /// How long a source's site addresses are trusted, as vega-app's cache.
  static const Duration _baseUrlsAge = Duration(hours: 1);

  @override
  Future<Map<String, dynamic>> baseUrls(VegaSource source) {
    final cached = _baseUrls[source.key];
    if (cached != null && DateTime.now().difference(cached.at) < _baseUrlsAge) {
      return Future.value(cached.urls);
    }
    // The callback below has a block body on purpose: `remove` returns this
    // very future, and whenComplete waits for a future its callback returns,
    // so `() => _baseUrlsLoading.remove(...)` would wait on itself forever.
    return _baseUrlsLoading[source.key] ??= () async {
      var urls = cached?.urls ?? const <String, dynamic>{};
      var at = DateTime.now();
      try {
        final decoded = jsonDecode(await _fetch(source.urlsJson));
        if (decoded is Map) urls = Map<String, dynamic>.from(decoded);
      } catch (_) {
        // A source without urls.json: providers find their sites themselves.
        // Asked again in a few minutes rather than an hour.
        at = at.subtract(_baseUrlsAge - const Duration(minutes: 5));
      }
      _baseUrls[source.key] = (urls: urls, at: at);
      return urls;
    }().whenComplete(() {
      _baseUrlsLoading.remove(source.key);
    });
  }
}
