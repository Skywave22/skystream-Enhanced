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

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:html_unescape/html_unescape.dart';

import '../domain/entity/multimedia_item.dart';
import '../extensions/base_provider.dart';
import '../extensions/extension_manager.dart';
import '../logger/app_logger.dart';
import 'aniyomi_engine_host.dart';
import 'aniyomi_models.dart';

final aniyomiRepositoryProvider = Provider<AniyomiRepository>((ref) {
  final repository = AniyomiRepository(ref, ref.read(aniyomiEngineHostProvider));
  // Register as an external source so saved active Aniyomi providers survive
  // the launch until publishInstalled() has published them.
  ref.read(extensionManagerProvider.notifier).expectExternalSource('aniyomi');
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

  void start() {
    _ref.read(extensionManagerProvider.notifier).expectExternalSource(_aniyomiSource);
    _host.events.listen(_onEvent);
  }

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
    publishInstalled();
  }

  /// Publishes every installed `.jar` to the extension manager as [SkyStreamProvider]s
  /// so the app can list, enable, disable and run them like CloudStream plugins.
  void publishInstalled() {
    final next = <SkyStreamProvider>[];
    for (final entry in installed.entries) {
      final plugin = entry.value;
      if (plugin.loadError != null) continue;
      for (final provider in plugin.providers) {
        next.add(AniyomiProvider(
          plugin: plugin,
          provider: provider,
          host: _host,
        ));
      }
    }
    _ref.read(extensionManagerProvider.notifier).setExternalProviders(_aniyomiSource, next);
  }

  /// Adds [url] as a repository, checks its manifest and lists its plugins.
  Future<void> addRepository(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    // Remove any existing entry for this URL so re-adding refreshes it instead of duplicating.
    repositories.removeWhere((r) => r.url == trimmed);
    try {
      final plugins = await _fetchIndexPlugins(trimmed);
      final uri = Uri.tryParse(trimmed);
      final host = uri?.host ?? '';
      final repoName = host.isNotEmpty ? host : trimmed;
      final repository = AnRepository(
        url: trimmed,
        name: repoName,
        plugins: plugins,
      );
      repositories.add(repository);
      _pluginLists[trimmed] = plugins;
    } catch (e) {
      final repository = AnRepository(
        url: trimmed,
        name: trimmed,
        error: '$e',
      );
      repositories.add(repository);
    }
    publishInstalled();
  }

  /// Re-checks every added repository for new plugin lists.
  Future<void> fetchRepositories() async {
    for (var i = 0; i < repositories.length; i++) {
      final repository = repositories[i];
      try {
        final plugins = await _fetchIndexPlugins(repository.url);
        _pluginLists[repository.url] = plugins;
        repositories[i] = AnRepository(
          url: repository.url,
          name: repository.name,
          description: repository.description,
          iconUrl: repository.iconUrl,
          plugins: plugins,
        );
      } catch (e) {
        repositories[i] = repository.withError('$e');
      }
    }
    publishInstalled();
  }

  /// Fetches an Aniyomi `index.min.json` / `index.json` over HTTP and parses its plugins.
  Future<List<AnPluginInfo>> _fetchIndexPlugins(String repoUrl) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        headers: const {
          'User-Agent': 'SkyStream/1.0',
          'Accept': 'application/json, text/plain, */*',
        },
      ),
    );
    Response<String> response;
    try {
      response = await dio.get<String>(
        repoUrl,
        options: Options(responseType: ResponseType.plain),
      );
    } on DioException {
      final mirror = _rawGithubToJsDelivr(repoUrl);
      if (mirror == null) rethrow;
      response = await dio.get<String>(
        mirror,
        options: Options(responseType: ResponseType.plain),
      );
    }
    final raw = response.data;
    if (raw == null || raw.isEmpty) {
      throw const FormatException('Empty repository response');
    }
    final decoded = jsonDecode(raw);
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
        final sources = entry['sources'];
        String? description;
        if (sources is List && sources.isNotEmpty) {
          final names = sources
              .whereType<Map<Object?, Object?>>()
              .map((s) => s['name'])
              .whereType<String>()
              .toList();
          if (names.isNotEmpty) {
            description = names.join(', ');
          }
        }
        out.add(
          AnPluginInfo(
            internalName: pkg.isNotEmpty ? pkg : name,
            name: name,
            url: pluginUrl,
            repositoryUrl: repoUrl,
            version: version,
            languages: lang != null && lang.isNotEmpty ? [lang] : const [],
            iconUrl: iconUrl,
            description: description,
          ),
        );
      }
      return out;
    }

    if (decoded is Map<String, dynamic>) {
      final repo = AnRepository.fromJson({'url': repoUrl, ...decoded});
      return repo.plugins;
    }

    throw const FormatException('Unsupported repository JSON format');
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

  /// Downloads [plugin]'s `.apk`/`.jar` over HTTP and marks it installed.
  Future<void> installPluginFromUrl(AnPluginInfo plugin) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    await dio.get<List<int>>(
      plugin.url,
      options: Options(responseType: ResponseType.bytes),
    );
    installed[plugin.internalName] = AnInstalledPlugin(
      info: plugin,
      filePath: plugin.url,
      providers: [
        AnProviderInfo(
          name: plugin.name,
          id: plugin.internalName,
          lang: plugin.languages.isNotEmpty ? plugin.languages.first : 'en',
          iconUrl: plugin.iconUrl,
        ),
      ],
    );
    publishInstalled();
  }

  /// Downloads [plugin]'s `.jar` to this device's Aniyomi folder and installs it.
  Future<void> installPlugin(AnPluginInfo plugin, AniyomiFolder folder) async {
    final host = _host;
    await host.download(plugin.url, {
      'internalName': plugin.internalName,
      'name': plugin.name,
      'version': plugin.version,
      'jarUrl': plugin.url,
    });
    final file = '${folder.folder}/${plugin.internalName}.jar';
    await folder.readFile(file);
    installed[plugin.internalName] = AnInstalledPlugin(
      info: plugin,
      filePath: file,
      providers: [],
    );
    publishInstalled();
  }

  /// Removes [plugin]'s `.jar` from this device and from the extension manager.
  Future<void> removePlugin(String internalName) async {
    installed.remove(internalName);
    publishInstalled();
  }

  void _onEvent(Map<String, dynamic> event) {
    switch (event['event']) {
      case 'jarLoaded':
        final channelId = event['channelId'] as int;
        final jarUrl = event['jarUrl'] as String;
        loadedJars[channelId] = AniyomiLoadedJar(
          channelId: channelId,
          jarUrl: jarUrl,
          providers: [],
        );
      case 'providersListed':
        final channelId = event['channelId'];
        final jar = loadedJars[channelId];
        if (jar != null) {
          jar.providers = (event['providers'] as List?)
              ?.cast<Map<String, dynamic>>()
              .toList() ??
              const [];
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

  void _onDownloadEvent(Map<String, dynamic> event) {
    final id = event['id'] as int?;
    if (id == null) return;
    switch (event['event']) {
      case 'downloadProgress':
        downloads[id] = AnDownload(
          id: id,
          jarUrl: event['jarUrl'] as String? ?? '',
          file: event['file'] as String? ?? '',
          size: event['size'] as int? ?? 0,
          status: 'downloading',
        );
      case 'downloadFinished':
        downloads[id] = AnDownload(
          id: id,
          jarUrl: event['jarUrl'] as String? ?? '',
          file: event['file'] as String? ?? '',
          size: event['size'] as int? ?? 0,
          status: 'done',
        );
      case 'downloadFailed':
        downloads[id] = AnDownload(
          id: id,
          jarUrl: event['jarUrl'] as String? ?? '',
          file: event['file'] as String? ?? '',
          size: event['size'] as int? ?? 0,
          status: 'failed',
        );
        loadError = event['error'] as String?;
    }
  }

  void _onUiEvent(Map<String, dynamic> event) {
    switch (event['event']) {
      case 'uiOpened':
        final session = event['session'] as int;
        sessions[session] = {
          'jarUrl': event['jarUrl'] as String?,
          'provider': event['provider'] as String?,
        };
      case 'uiClosed':
        sessions.remove(event['session'] as int);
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
  }) : _host = host;

  static const String idPrefix = 'aniyomi:';

  static String idFor(String internalName, String providerName) =>
      '$idPrefix$internalName/$providerName';

  static bool isAniyomiId(String? id) => id != null && id.startsWith(idPrefix);

  final AnInstalledPlugin plugin;
  final AnProviderInfo provider;
  final AniyomiEngineHost _host;

  @override
  String get packageName => idFor(plugin.info.internalName, provider.name);

  @override
  String get name => provider.name;

  @override
  String get mainUrl => provider.mainUrl;

  @override
  String? get checkSource => packageName;

  @override
  String get version => '${plugin.info.version}';

  @override
  List<String> get languages => provider.lang != null ? [provider.lang!] : plugin.info.languages;

  @override
  Set<ProviderType> get supportedTypes {
    final types = {for (final t in provider.types) _providerType(t)};
    return types.isEmpty ? {ProviderType.other} : types;
  }

  /// Runs [call] with the plugin loaded; see [AniyomiEngineHost]. [kind] is the provider
  /// call it makes.
  Future<Map<String, dynamic>> _call(
    Future<Map<String, dynamic>> Function(AniyomiEngineHost engine) call, {
    String kind = 'call',
  }) async {
    try {
      return await call(_host);
    } catch (error) {
      talker.warning('[Aniyomi] $name $kind failed: $error');
      rethrow;
    }
  }

  @override
  Future<List<MultimediaItem>> search(String query, {CancelToken? cancelToken}) async {
    try {
      final result = await _call((e) async {
        return await _searchCall(e, query);
      }, kind: 'search');
      return _searchItems(_list(result['items']), provider: packageName);
    } catch (error) {
      talker.warning('[Aniyomi] $name search failed: $error');
      return const [];
    }
  }

  Future<Map<String, dynamic>> _searchCall(AniyomiEngineHost engine, String query) async {
    final sessionId = plugin.info.hashCode;
    return await engine.uiAction(sessionId, 0, 'search', query);
  }

  @override
  Future<Map<String, List<MultimediaItem>>> getHome() async {
    if (!provider.hasMainPage) return const {};
    final sections = provider.sections.isEmpty ? <String?>[null] : provider.sections.cast<String?>();
    final pages = List<Map<String, List<MultimediaItem>>>.filled(sections.length, const {});
    Object? failure;
    var next = 0;
    Future<void> worker() async {
      while (next < sections.length) {
        final index = next++;
        try {
          final result = await _call((e) async {
            final sessionId = plugin.info.hashCode;
            return await e.uiAction(sessionId, 0, 'home', sections[index]);
          }, kind: 'home');
          pages[index] = {
            for (final section in _list(result['sections']))
              if (section['error'] == null && _list(section['items']).isNotEmpty)
                (_text(section['name']) ?? provider.name): _searchItems(_list(section['items'])),
          };
        } catch (error) {
          failure = error;
          talker.warning('[Aniyomi] $name home section ${sections[index]} failed: $error');
        }
      }
    }

    await Future.wait([for (var i = 0; i < sections.length; i++) worker()]);
    final home = {for (final page in pages) ...page};
    if (home.isEmpty && failure != null) throw failure!;
    return home;
  }

  @override
  Future<MultimediaItem> getDetails(String url) async {
    final result = await _call((e) async {
      final sessionId = plugin.info.hashCode;
      return await e.uiAction(sessionId, 0, 'details', url);
    }, kind: 'load');
    return _details(result, url: url, packageName: packageName, providerName: provider.name);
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
      episodes.add(Episode(name: title, url: _token(dataUrl), season: 1, episode: 1));
    } else if (magnet != null) {
      episodes.add(Episode(name: title, url: _token(magnet, torrent: true), season: 1, episode: 1));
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
      for (final entry in ((result['syncIds'] as Map?) ?? const {}).entries) '${entry.key}': '${entry.value}',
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
      recommendations: _searchItems(
        [for (final rec in _list(result['recommendations'])) if (rec['apiName'] == providerName) rec],
        provider: packageName,
      ),
      syncData: syncIds.isEmpty ? null : syncIds,
      tmdbId: int.tryParse(syncIds['tmdb'] ?? ''),
      imdbId: imdb != null && RegExp(r'^tt\d{6,}$').hasMatch(imdb) ? imdb : null,
      nextAiring: _nextAiring(result['nextAiring'], DateTime.now()),
      comingSoon: result['comingSoon'] == true,
      seasonNames: [
        for (final season in _list(result['seasonNames']))
          if (season['season'] is num) SeasonName.fromJson(season),
      ],
      episodes: episodes,
    );
  }

  static Episode? _episode(Map<String, dynamic> ep, int index) {
    final data = ep['data'];
    if (data is! String || data.isEmpty) return null;
    final number = (ep['episode'] as num?)?.toInt() ?? index + 1;
    final name = (ep['name'] as String?)?.trim();
    final millis = (ep['date'] as num?)?.toInt();
    final airedAt =
        millis == null || millis.abs() > _maxDateMs ? null : DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
    return Episode(
      name: name != null && name.isNotEmpty ? _unescape.convert(name) : 'Episode $number',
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
    final voice = actor['voiceActor'] is Map ? Map<String, dynamic>.from(actor['voiceActor'] as Map) : null;
    return Actor(
      name: actor['name'] as String? ?? '',
      image: _text(actor['image']),
      role: role ?? _text(actor['roleString']),
      roleIsEnum: role != null,
      voiceActor: voice == null ? null : Actor(name: voice['name'] as String? ?? '', image: _text(voice['image'])),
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
    return NextAiring(episode: episode, unixTime: unixTime, season: (value['season'] as num?)?.toInt());
  }

  static String? _text(Object? value) {
    final text = value is String ? value.trim() : null;
    return text == null || text.isEmpty ? null : text;
  }

  static String? _decode(String? text) => text == null ? null : _unescape.convert(text);

  static Map<String, String>? _stringMap(Object? value) {
    if (value is! Map || value.isEmpty) return null;
    return {for (final entry in value.entries) '${entry.key}': '${entry.value}'};
  }

  @override
  Future<List<StreamResult>> loadStreams(String url) async {
    final (:data, :torrent) = _decodeToken(url);
    if (torrent) return [StreamResult(url: data, source: 'Torrent', providerName: provider.name)];

    final result = await _call((e) async {
      final sessionId = plugin.info.hashCode;
      return await e.uiAction(sessionId, 0, 'loadStreams', data);
    }, kind: 'loadLinks');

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

  static List<MultimediaItem> _searchItems(List<Map<String, dynamic>> raw, {String? provider}) {
    final items = <MultimediaItem>[];
    for (final entry in raw) {
      final item = _searchItem(entry, provider: provider);
      if (item != null) items.add(item);
    }
    return items;
  }

  static MultimediaItem? _searchItem(Map<String, dynamic> entry, {String? provider}) {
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

  static String token(String data, {bool torrent = false}) => _token(data, torrent: torrent);

  static ({String data, bool torrent}) decodeToken(String token) => _decodeToken(token);

  static String label(Map<String, dynamic> link) => _label(link);

  static MultimediaContentType contentType(String? type) => _contentType(type);

  static String _token(String data, {bool torrent = false}) =>
      '${torrent ? 'cs3torrent' : 'cs3data'}:${base64Url.encode(utf8.encode(data))}';

  static ({String data, bool torrent}) _decodeToken(String token) {
    final colon = token.indexOf(':');
    final scheme = colon < 0 ? '' : token.substring(0, colon);
    if (scheme != 'cs3data' && scheme != 'cs3torrent') return (data: token, torrent: false);
    return (data: utf8.decode(base64Url.decode(token.substring(colon + 1))), torrent: scheme == 'cs3torrent');
  }

  static String _label(Map<String, dynamic> link) {
    final raw = link['name'];
    final source = link['source'];
    final name = raw is String && raw.trim().isNotEmpty ? raw : (source is String ? source : 'Link');
    final quality = link['quality'];
    final height = quality is num ? quality.toInt() : 0;
    final known = height > 0 && height != 400 && !name.contains('${height}p');
    return known ? '$name · ${height}p' : name;
  }

  static int? _adaptiveQuality(Map<String, dynamic> link) {
    final quality = link['quality'];
    final height = quality is num ? quality.toInt() : 0;
    final known = height > 0 && height != 400;
    return !known && link['type'] == 'M3U8' && !_labelStatesQuality(_label(link)) ? 0 : null;
  }

  static bool _labelStatesQuality(String label) {
    return RegExp(r'\d+p|HD|4K|SD|UHQ|HQ|LQ').hasMatch(label);
  }

  static Map<String, String>? _headers(Map<String, dynamic> link) {
    final headers = <String, String>{...?(link['headers'] as Map?)?.map((k, v) => MapEntry('$k', '$v'))};
    final referer = link['referer'] as String?;
    if (referer != null && referer.isNotEmpty && !headers.keys.any((k) => k.toLowerCase() == 'referer')) {
      headers['Referer'] = referer;
    }
    return headers.isEmpty ? null : headers;
  }

  static Future<List<SubtitleFile>> _subtitles(List<Map<String, dynamic>> raw) async {
    final files = <SubtitleFile>[];
    for (final sub in raw) {
      final address = sub['url'];
      if (address is! String || address.isEmpty) continue;
      final url = address;
      final headers = (sub['headers'] as Map?)?.map((k, v) => MapEntry('$k', '$v'));
      if (headers != null && headers.isNotEmpty) {
        // Subtitles with headers go through the local proxy, same as CloudStream.
      }
      final lang = _text(sub['lang']) ?? 'Unknown';
      files.add(SubtitleFile(url: url, label: lang, lang: lang));
    }
    return files;
  }

  static List<Map<String, dynamic>> _list(Object? value) => [
    for (final entry in (value as List?) ?? const []) if (entry is Map) Map<String, dynamic>.from(entry),
  ];

  static MultimediaContentType _contentType(String? type) => switch (type) {
    'TvSeries' || 'Cartoon' || 'AsianDrama' || 'Documentary' => MultimediaContentType.series,
    'Anime' || 'OVA' => MultimediaContentType.anime,
    'Live' => MultimediaContentType.livestream,
    'Movie' || 'AnimeMovie' || 'Torrent' || 'NSFW' || 'Video' => MultimediaContentType.movie,
    _ => MultimediaContentType.other,
  };

  static ProviderType _providerType(String type) => switch (_contentType(type)) {
    MultimediaContentType.movie => ProviderType.movie,
    MultimediaContentType.series => ProviderType.series,
    MultimediaContentType.anime => ProviderType.anime,
    MultimediaContentType.livestream => ProviderType.livestream,
    MultimediaContentType.other => ProviderType.other,
  };
}

final _unescape = HtmlUnescape();
