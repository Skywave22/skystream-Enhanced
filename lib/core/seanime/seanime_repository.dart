/// Seanime extension sources and installed extensions, published to the app
/// as Vega, CloudStream and Aniyomi providers are:
///
/// - [addSource] reads a marketplace or manifest link and keeps the source
///   once it loads;
/// - [install] downloads an extension's code (TypeScript is turned into
///   JavaScript once, here), [uninstall] removes it;
/// - every installed extension is published to the extension manager, so it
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
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/tracking/data/anilist_service.dart';
import '../extensions/base_provider.dart';
import '../extensions/extension_manager.dart';
import '../logger/app_logger.dart';
import '../network/dio_client_provider.dart';
import 'seanime_anilist.dart';
import 'seanime_extension.dart';
import 'seanime_provider.dart';
import 'seanime_runtime.dart';

final seanimeRepositoryProvider = Provider<SeanimeRepository>((ref) {
  final dio = ref.read(dioClientProvider);
  final repository = SeanimeRepository(
    publish: (providers) => ref
        .read(extensionManagerProvider.notifier)
        .setExternalProviders(SeanimeRepository.externalSource, providers),
    expect: () => ref
        .read(extensionManagerProvider.notifier)
        .expectExternalSource(SeanimeRepository.externalSource),
    fetch: (url, {fresh = false}) async {
      final response = await dio.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 25),
          headers: fresh ? const {'Cache-Control': 'no-cache'} : null,
        ),
      );
      return response.data ?? '';
    },
    // Read each time: logging in or out on the Accounts screen shows at once.
    loggedIn: () => ref.read(aniListServiceProvider).isLoggedIn,
    aniList: SeanimeAniList(
      dio: dio,
      token: () => ref.read(aniListServiceProvider).accessToken,
    ),
  );
  repository.start();
  ref.onDispose(repository.dispose);
  return repository;
});

/// Fetches [url] as text; [fresh] asks past caches.
typedef SeanimeFetch = Future<String> Function(String url, {bool fresh});

class SeanimeRepository extends ChangeNotifier implements SeanimeHost {
  SeanimeRepository({
    required void Function(List<SkyStreamProvider> providers) publish,
    required SeanimeFetch fetch,
    required Future<bool> Function() loggedIn,
    required SeanimeAniList aniList,
    void Function()? expect,
    SeanimeRuntime? runtime,
    Future<Directory> Function()? root,
  }) : _publish = publish,
       _fetch = fetch,
       _loggedIn = loggedIn,
       _aniList = aniList,
       _expect = expect,
       _runtime = runtime,
       _root = root ?? _defaultRoot;

  /// The extension manager's name for what this publishes.
  static const String externalSource = 'seanime';

  /// The TypeScript stripper (sucrase, MIT), bundled with the app.
  static const String stripperAsset = 'assets/seanime/typescript.js';

  final void Function(List<SkyStreamProvider> providers) _publish;
  final SeanimeFetch _fetch;
  final Future<bool> Function() _loggedIn;
  final SeanimeAniList _aniList;
  final void Function()? _expect;
  final Future<Directory> Function() _root;
  SeanimeRuntime? _runtime;

  /// The sources the person added, in the order added.
  final List<SeanimeSource> sources = [];

  /// Each source's extensions as last loaded, by source key.
  final Map<String, List<SeanimeManifest>> manifests = {};

  /// Why a source didn't load, by source key.
  final Map<String, String> manifestErrors = {};

  /// Installed extensions, by provider id.
  final Map<String, SeanimeInstalled> installed = {};

  /// Extensions being installed or updated, by provider id.
  final Set<String> working = {};

  /// Whether Seanime extensions are published: the screen's switch.
  bool enabled = true;

  /// Whether dubbed sources are looked for too (one more search per
  /// episode, on extensions that have dubs).
  @override
  bool includeDub = false;

  /// Code that came inline in a marketplace, by `<source>|<id>`.
  final Map<String, String> _inline = {};
  final Map<String, SeanimeExtensionState> _states = {};
  final Map<String, SeanimeProvider> _providers = {};
  final Map<String, String> _code = {};
  Timer? _stateSave;
  final Set<String> _dirtyStates = {};
  Future<void> _writes = Future<void>.value();
  Future<void> _loaded = Future<void>.value();
  bool _disposed = false;

  static Future<Directory> _defaultRoot() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/seanime');

  @override
  SeanimeRuntime get runtime => _runtime ??= SeanimeRuntime(
    stripper: () => rootBundle.loadString(stripperAsset),
  );

  @override
  SeanimeAniList get aniList => _aniList;

  @override
  Future<bool> loggedIn() => _loggedIn();

  /// Completes once what this device saved has been read and published.
  Future<void> get loaded => _loaded;

  /// Completes once every write queued so far is on disk.
  Future<void> get idle => _writes;

  /// Declares the source to the extension manager and reads what is saved,
  /// so a saved active Seanime extension is waited for, not forgotten.
  void start() {
    _expect?.call();
    _loaded = load();
  }

  @override
  void dispose() {
    _disposed = true;
    _stateSave?.cancel();
    unawaited(_flushStates());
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
      talker.warning('[Seanime] could not read $name: $error');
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
          talker.warning('[Seanime] could not write $name: $error');
        }
      });

  /// A file-name-safe name for [id].
  static String _safe(String id) => sha1.convert(utf8.encode(id)).toString();

  Future<void> load() async {
    try {
      final config = await _readJson('config.json');
      if (config is Map) {
        if (config['enabled'] is bool) enabled = config['enabled'] as bool;
        if (config['dub'] is bool) includeDub = config['dub'] as bool;
      }
      final savedSources = await _readJson('sources.json');
      sources
        ..clear()
        ..addAll([
          if (savedSources is List)
            for (final item in savedSources) ?SeanimeSource.fromJson(item),
        ]);
      final savedInstalled = await _readJson('installed.json');
      installed
        ..clear()
        ..addEntries([
          if (savedInstalled is List)
            for (final item in savedInstalled)
              if (SeanimeInstalled.fromJson(item) case final ext?)
                MapEntry(ext.id, ext),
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
    () => [for (final ext in installed.values) ext.toJson()],
  );

  Future<void> _saveConfig() => _writeJson(
    'config.json',
    () => {'enabled': enabled, 'dub': includeDub},
  );

  // ------------------------------------------------------------- publishing

  void _publishInstalled() {
    final next = <SkyStreamProvider>[];
    if (enabled) {
      for (final ext in installed.values) {
        final cached = _providers[ext.id];
        // The same instance while nothing changed: a new one for the active
        // provider would make Home load again.
        if (cached != null && identical(cached.installed, ext)) {
          next.add(cached);
        } else {
          final provider = SeanimeProvider(installed: ext, host: this);
          _providers[ext.id] = provider;
          next.add(provider);
        }
      }
    }
    _providers.removeWhere((id, _) => !installed.containsKey(id));
    _publish(next);
  }

  void setEnabled(bool value) {
    if (enabled == value) return;
    enabled = value;
    _publishInstalled();
    unawaited(_saveConfig());
    notifyListeners();
  }

  void setIncludeDub(bool value) {
    if (includeDub == value) return;
    includeDub = value;
    unawaited(_saveConfig());
    notifyListeners();
  }

  // ---------------------------------------------------------------- sources

  /// Adds the marketplace or manifest [input] links to, once it loads.
  /// Throws [SeanimeSourceException] for input that links to neither, one
  /// already added, or a list that can't be read.
  Future<SeanimeSource> addSource(String input) async {
    await _loaded;
    final candidates = seanimeSourceCandidates(input);
    Object? lastError;
    for (final url in candidates) {
      if (sources.any((s) => s.url == url)) {
        throw const SeanimeSourceException('That source is already added');
      }
      try {
        final (entries, single) = await _loadSource(url, fresh: true);
        final suggested = seanimeSuggestedSources
            .where((s) => s.url == url)
            .firstOrNull;
        final source = SeanimeSource(
          url: url,
          name: suggested?.name ?? (single ? entries.first.name : ''),
        );
        sources.add(source);
        manifests[source.key] = entries;
        manifestErrors.remove(source.key);
        await _saveSources();
        notifyListeners();
        return source;
      } catch (error) {
        lastError = error;
      }
    }
    if (lastError is SeanimeSourceException) throw lastError;
    throw SeanimeSourceException('Could not load that link: $lastError');
  }

  /// Removes [key]'s source and every extension installed from it.
  Future<void> removeSource(String key) async {
    await _loaded;
    sources.removeWhere((s) => s.key == key);
    manifests.remove(key);
    manifestErrors.remove(key);
    _inline.removeWhere((k, _) => k.startsWith('$key|'));
    final doomed = [
      for (final ext in installed.values)
        if (ext.source.key == key) ext.id,
    ];
    for (final id in doomed) {
      await _forget(id);
    }
    await _saveSources();
    await _saveInstalled();
    _publishInstalled();
    notifyListeners();
  }

  /// [url]'s extensions, and whether it is a single manifest rather than a
  /// marketplace.
  Future<(List<SeanimeManifest>, bool)> _loadSource(
    String url, {
    bool fresh = false,
  }) async {
    final address = fresh
        ? '$url${url.contains('?') ? '&' : '?'}'
              't=${DateTime.now().millisecondsSinceEpoch}'
        : url;
    Object? decoded;
    try {
      decoded = jsonDecode(await _fetch(address, fresh: fresh));
    } on FormatException {
      throw const SeanimeSourceException(
        'That link has no Seanime marketplace or manifest',
      );
    } catch (error) {
      throw SeanimeSourceException('Could not load the list: ${_reason(error)}');
    }
    final entries = SeanimeManifest.listFrom(decoded);
    if (entries.isEmpty) {
      throw const SeanimeSourceException(
        'That link has no Seanime extensions',
      );
    }
    for (final item in decoded is List ? decoded : [decoded]) {
      final manifest = SeanimeManifest.fromJson(item);
      final payload = SeanimeManifest.payloadOf(item);
      if (manifest != null && payload != null) {
        _inline['$url|${manifest.id}'] = payload;
      }
    }
    return (entries, decoded is Map);
  }

  static String _reason(Object error) => error is DioException
      ? (error.response?.statusCode != null
            ? 'HTTP ${error.response!.statusCode}'
            : (error.message ?? error.type.name))
      : error.toString();

  /// Loads every source; returns how many installed extensions have a newer
  /// version.
  Future<int> refresh({bool fresh = true}) async {
    await _loaded;
    await Future.wait([
      for (final source in [...sources])
        _loadSource(source.url, fresh: fresh).then(
          (loaded) {
            manifests[source.key] = loaded.$1;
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

  /// Installed extensions whose source offers a newer version, by id.
  Map<String, SeanimeManifest> updates() => {
    for (final ext in installed.values)
      if (manifests[ext.source.key]
              ?.where((m) => m.id == ext.manifest.id)
              .firstOrNull
          case final offered?
          when isNewerSeanimeVersion(offered.version, ext.manifest.version))
        ext.id: offered,
  };

  // --------------------------------------------------------------- install

  /// Downloads [listed]'s code from its manifest and publishes it; also how
  /// an extension is updated. Throws when the code can't be had or run.
  Future<void> install(SeanimeSource source, SeanimeManifest listed) async {
    await _loaded;
    if (!listed.isSupported) {
      throw SeanimeSourceException(
        '${listed.name}: this kind of Seanime extension does not run in SkyStream',
      );
    }
    final id = SeanimeProvider.idFor(listed.id);
    if (!working.add(id)) return;
    notifyListeners();
    try {
      var manifest = listed;
      String? payload = _inline['${source.url}|${listed.id}'];
      // The extension's own manifest is the latest word on its code.
      if (listed.manifestUri.startsWith('http')) {
        try {
          final decoded = jsonDecode(
            await _fetch(listed.manifestUri, fresh: true),
          );
          final own = SeanimeManifest.fromJson(decoded);
          if (own != null && own.id == listed.id) {
            manifest = own;
            payload = SeanimeManifest.payloadOf(decoded) ?? payload;
          }
        } catch (error) {
          talker.warning('[Seanime] ${listed.name} manifest: $error');
        }
      }
      if (payload == null || payload.trim().isEmpty) {
        final uri = manifest.payloadUri.isNotEmpty
            ? manifest.payloadUri
            : listed.payloadUri;
        if (!uri.startsWith('http')) {
          throw SeanimeSourceException('${listed.name} has no code to download');
        }
        try {
          payload = await _fetch(uri, fresh: true);
        } catch (error) {
          throw SeanimeSourceException(
            '${listed.name}: the code could not be downloaded (${_reason(error)})',
          );
        }
      }
      if (!manifest.isSupported) {
        throw SeanimeSourceException(
          '${manifest.name}: this kind of Seanime extension does not run in SkyStream',
        );
      }
      if (!declaresProvider(payload)) {
        throw SeanimeSourceException(
          '${manifest.name}: the code has no Provider class',
        );
      }
      final code = manifest.isTypeScript
          ? await runtime.stripTypes(payload)
          : payload;

      final file = await _file('code/${_safe(id)}.js');
      await file.parent.create(recursive: true);
      await file.writeAsString(code);
      _code.remove(id);

      final previous = installed[id];
      installed[id] = SeanimeInstalled(
        source: source,
        manifest: manifest,
        // Settings carry over, as Seanime keeps them. Saved for another
        // form, they wait to be saved again (SeanimeInstalled.configOutdated)
        // with what was typed still filled in - an API key is not lost.
        prefs: previous?.prefs ?? const {},
        prefsVersion: previous == null || previous.prefs.isEmpty
            ? null
            : previous.prefsVersion ?? previous.manifest.configVersion,
      );
      await _saveInstalled();
      _publishInstalled();
    } finally {
      working.remove(id);
      if (!_disposed) notifyListeners();
    }
  }

  /// Whether [payload] declares the `Provider` Seanime runs: as a class, a
  /// class expression (`var Provider = class`, what bundlers write) or a
  /// global (`globalThis.Provider = Impl`).
  @visibleForTesting
  static bool declaresProvider(String payload) => RegExp(
    r'\bclass\s+Provider\b|\bfunction\s+Provider\b|\bProvider\s*=(?!=)',
  ).hasMatch(payload);

  /// Installs the newer version [updates] lists for [id].
  Future<void> update(String id) async {
    final ext = installed[id];
    final offered = updates()[id];
    if (ext == null || offered == null) return;
    await install(ext.source, offered);
  }

  Future<void> uninstall(String id) async {
    await _loaded;
    if (!installed.containsKey(id)) return;
    await _forget(id);
    await _saveInstalled();
    _publishInstalled();
    notifyListeners();
  }

  /// Saves the person's values for [id]'s settings, the way Seanime saves
  /// its form (see SeanimeManifest.configToSave), for the form it has now,
  /// and republishes it.
  Future<void> setPreferences(String id, Map<String, String> prefs) async {
    final ext = installed[id];
    if (ext == null) return;
    installed[id] = ext.copyWith(
      prefs: Map.unmodifiable(ext.manifest.configToSave(prefs)),
      prefsVersion: ext.manifest.configVersion,
    );
    await _saveInstalled();
    _publishInstalled();
    notifyListeners();
  }

  /// Takes [id] off the device: its code, and what it kept between calls.
  Future<void> _forget(String id) async {
    installed.remove(id);
    _code.remove(id);
    _states.remove(id);
    _dirtyStates.remove(id);
    try {
      final root = (await _root()).path;
      for (final path in ['$root/code/${_safe(id)}.js', '$root/state/${_safe(id)}.json']) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
    } catch (error) {
      talker.warning('[Seanime] could not remove $id: $error');
    }
  }

  // ----------------------------------------------------------- SeanimeHost

  /// The code of a few extensions is kept in memory.
  static const int _maxCodeEntries = 12;

  @override
  Future<String?> code(SeanimeInstalled ext) async {
    final cached = _code.remove(ext.id);
    if (cached != null) return _code[ext.id] = cached;
    try {
      final file = await _file('code/${_safe(ext.id)}.js');
      if (!await file.exists()) return null;
      final text = await file.readAsString();
      _code[ext.id] = text;
      while (_code.length > _maxCodeEntries) {
        _code.remove(_code.keys.first);
      }
      return text;
    } catch (error) {
      talker.warning('[Seanime] could not read ${ext.id}: $error');
      return null;
    }
  }

  @override
  Future<SeanimeExtensionState> stateOf(String extensionId) async {
    final known = _states[extensionId];
    if (known != null) return known;
    final saved = await _readJson('state/${_safe(extensionId)}.json');
    return _states.putIfAbsent(
      extensionId,
      () => SeanimeExtensionState.fromJson(saved),
    );
  }

  @override
  void saveState(String extensionId, SeanimeExtensionState state) {
    if (!installed.containsKey(extensionId)) return;
    _states[extensionId] = state;
    _dirtyStates.add(extensionId);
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
}
