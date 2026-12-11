/// Aniyomi extension repositories and plugins, in Aniyomi's own JSON formats.
///
/// Aniyomi (https://github.com/aniyomiorg/aniyomi) extensions are Kotlin
/// Multiplatform libraries implementing the `eu.kanade.tachiyomi.source.Source`
/// API.  They are distributed as `.jar`/`.aar` files and loaded by the same
/// cross-platform JVM engine that runs CloudStream extensions.
///
/// A repository manifest names plugin lists; a plugin list is an array of
/// plugins, each a `.jar` file that the JVM engine loads.
library;

/// The text [value] holds, or null when it holds none.
String? _anText(Object? value) => value is String && value.isNotEmpty ? value : null;

/// The whole number [value] holds.
int? _anNumber(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

/// The name of the file [url] points at, without its extension.
String _anFileName(String url) {
  final path = Uri.tryParse(url)?.path ?? '';
  final last = path.split('/').where((part) => part.isNotEmpty).toList();
  if (last.isEmpty) return '';
  final name = last.last;
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

/// A repository the user added.
class AnRepository {
  const AnRepository({
    required this.url,
    required this.name,
    this.description,
    this.iconUrl,
    this.plugins = const [],
    this.error,
    this.website,
  });

  /// Where it was added from; also the repository's identity.
  final String url;
  final String name;
  final String? description;
  final String? iconUrl;

  /// The site the repository's own `meta` names, when it names one.
  final String? website;

  /// The plugins its lists offered when last fetched.
  final List<AnPluginInfo> plugins;

  /// Why the last check failed, if it did; [plugins] are then from the one before.
  final String? error;

  AnRepository withError(String error) => AnRepository(
    url: url,
    name: name,
    description: description,
    iconUrl: iconUrl,
    plugins: plugins,
    error: error,
    website: website,
  );

  Map<String, dynamic> toJson() => {
    'url': url,
    'name': name,
    'description': description,
    'iconUrl': iconUrl,
    if (website != null) 'website': website,
    'plugins': [for (final p in plugins) p.toJson()],
  };

  factory AnRepository.fromJson(Map<String, dynamic> json) {
    final url = json['url'];
    if (url is! String || url.isEmpty) throw const FormatException('A repository needs its address');
    final host = Uri.tryParse(url)?.host ?? '';
    return AnRepository(
      url: url,
      name: _anText(json['name']) ?? (host.isEmpty ? url : host),
      description: _anText(json['description']),
      iconUrl: _anText(json['iconUrl']),
      plugins: _plugins(json['plugins'], url),
      website: _anText(json['website']),
    );
  }

  /// The plugins [raw] holds: one that does not read is left out, not the repository with it.
  static List<AnPluginInfo> _plugins(Object? raw, String repositoryUrl) {
    final out = <AnPluginInfo>[];
    if (raw is! List) return out;
    for (final entry in raw) {
      if (entry is! Map) continue;
      try {
        out.add(AnPluginInfo.fromJson(Map<String, dynamic>.from(entry), repositoryUrl));
      } on FormatException {
        // A plugin entry that does not read is left out, not the repository with it.
      }
    }
    return out;
  }
}

/// One entry of a plugin list.
class AnPluginInfo {
  const AnPluginInfo({
    required this.internalName,
    required this.name,
    required this.url,
    required this.repositoryUrl,
    this.version = 0,
    this.status = 1,
    this.authors = const [],
    this.description,
    this.languages = const [],
    this.iconUrl,
    this.fileSize,
    this.versionName,
    this.nsfw = false,
    this.torrent = false,
    this.sources = const [],
  });

  /// Unique within a repository; names the file and the providers' ids.
  final String internalName;
  final String name;

  /// The `.jar` download.
  final String url;

  /// The [AnRepository.url] that lists it.
  final String repositoryUrl;
  final int version;

  /// Aniyomi's status: 0 down, 1 ok, 2 slow, 3 beta.
  final int status;
  final List<String> authors;
  final String? description;
  final List<String> languages;
  final String? iconUrl;

  /// The download's size in bytes, when the list gives it.
  final int? fileSize;

  /// The version as its author writes it (`16.12`); [version] is the code
  /// updates compare.
  final String? versionName;

  /// The index marks it adult (`nsfw: 1`, or a content rating above safe).
  final bool nsfw;

  /// It finds torrents, which play through the torrent engine.
  final bool torrent;

  /// The sources the index says it registers - one per language or server.
  final List<AnSourceInfo> sources;

  bool get isDown => status == 0;

  /// What the version chip says: the author's version when the index gives
  /// it, else the code.
  String get versionLabel =>
      versionName?.isNotEmpty == true ? versionName! : '$version';

  Map<String, dynamic> toJson() => {
    'internalName': internalName,
    'name': name,
    'url': url,
    'version': version,
    'status': status,
    'authors': authors,
    'description': description,
    'languages': languages,
    'iconUrl': iconUrl,
    'fileSize': fileSize,
    if (versionName != null) 'versionName': versionName,
    if (nsfw) 'nsfw': true,
    if (torrent) 'torrent': true,
    if (sources.isNotEmpty) 'sources': [for (final s in sources) s.toJson()],
  };

  factory AnPluginInfo.fromJson(Map<String, dynamic> json, String repositoryUrl) {
    final url = json['url'];
    if (url is! String || url.isEmpty) throw const FormatException('A plugin needs its address');
    final name = _anText(json['name']);
    final internalName = _anText(json['internalName']) ?? name ?? _anFileName(url);
    // Neither a name nor a file to take one from: the entry does not read,
    // and is left out of its repository rather than listed as an empty plugin.
    if (internalName.isEmpty) throw const FormatException('A plugin needs a name or a file');
    return AnPluginInfo(
      internalName: internalName,
      name: name ?? internalName,
      url: url,
      repositoryUrl: repositoryUrl,
      version: _anNumber(json['version']) ?? 0,
      status: _anNumber(json['status']) ?? 1,
      authors: [...?(json['authors'] as List?)?.whereType<String>()],
      description: _anText(json['description']),
      languages: [...?(json['languages'] as List?)?.whereType<String>()],
      iconUrl: _anText(json['iconUrl'])?.replaceAll('%size%', '128'),
      fileSize: _anNumber(json['fileSize']),
      versionName: _anText(json['versionName']),
      nsfw: _anFlag(json['nsfw']),
      torrent: _anFlag(json['torrent']),
      sources: AnSourceInfo.listFrom(json['sources']),
    );
  }
}

/// Aniyomi's `0`/`1` flags, and the true/false this app saves them as.
bool _anFlag(Object? raw) => raw == true || raw == 1 || raw == '1' || raw == 'true';

/// One source an index entry lists: what the extension registers once loaded.
class AnSourceInfo {
  const AnSourceInfo({
    required this.name,
    this.lang = '',
    this.baseUrl = '',
    this.id = '',
  });

  final String name;
  final String lang;

  /// The site it reads from.
  final String baseUrl;

  /// Aniyomi's source id - kept as text: it is a 64-bit number.
  final String id;

  Map<String, dynamic> toJson() => {
    'name': name,
    if (lang.isNotEmpty) 'lang': lang,
    if (baseUrl.isNotEmpty) 'baseUrl': baseUrl,
    if (id.isNotEmpty) 'id': id,
  };

  /// The sources [raw] lists; one without a name is left out.
  static List<AnSourceInfo> listFrom(Object? raw) => [
    if (raw is List)
      for (final entry in raw)
        if (entry is Map)
          if (_anText(entry['name']) case final name?)
            AnSourceInfo(
              name: name,
              lang: _anText(entry['lang']) ?? '',
              baseUrl: _anText(entry['baseUrl']) ?? '',
              id: entry['id'] == null ? '' : '${entry['id']}',
            ),
  ];
}

/// A source (Aniyomi's `Source`) that a plugin registers when loaded.
class AnProviderInfo {
  const AnProviderInfo({
    required this.name,
    this.mainUrl = '',
    this.lang,
    this.types = const [],
    this.hasMainPage = false,
    this.sections = const [],
    this.hasSettings = false,
  });

  final String name;
  final String mainUrl;
  final String? lang;

  /// Aniyomi source types, e.g. `ANIME`, `MANGA`, `LIVE`.
  final List<String> types;
  final bool hasMainPage;

  /// Home page section names, in the source's order.
  final List<String> sections;

  /// The source implements `ConfigurableAnimeSource`: it declares its own
  /// settings screen (a Google Drive path and the like).
  final bool hasSettings;

  Map<String, dynamic> toJson() => {
    'name': name,
    'mainUrl': mainUrl,
    'lang': lang,
    'types': types,
    'hasMainPage': hasMainPage,
    'sections': sections,
    'hasSettings': hasSettings,
  };

  factory AnProviderInfo.fromJson(Map<String, dynamic> json) => AnProviderInfo(
    name: _anText(json['name']) ?? 'Aniyomi',
    mainUrl: _anText(json['mainUrl']) ?? '',
    lang: _anText(json['lang']),
    types: [...?(json['types'] as List?)?.whereType<String>()],
    hasMainPage: json['hasMainPage'] == true,
    sections: [...?(json['sections'] as List?)?.whereType<String>()],
    hasSettings: json['hasSettings'] == true,
  );
}

/// An extension installed on this device, with what it registered when last loaded.
class AnInstalledPlugin {
  const AnInstalledPlugin({
    required this.info,
    required this.filePath,
    this.providers = const [],
    this.loadError,
    this.loadErrorVersion,
    this.hasSettings,
  });

  final AnPluginInfo info;
  final String filePath;
  final List<AnProviderInfo> providers;

  /// Why the engine could not load it at install time, if it could not.
  final String? loadError;

  /// The app version whose engine could not load it.
  final String? loadErrorVersion;

  /// Whether it has its own settings screen; null until a load says.
  final bool? hasSettings;

  AnInstalledPlugin withSettings(bool? value) => AnInstalledPlugin(
    info: info,
    filePath: filePath,
    providers: providers,
    loadError: loadError,
    loadErrorVersion: loadErrorVersion,
    hasSettings: value,
  );

  /// What the engine said it registers, when a load has listed them.
  AnInstalledPlugin withProviders(List<AnProviderInfo> value) => AnInstalledPlugin(
    info: info,
    filePath: filePath,
    providers: value,
    loadError: loadError,
    loadErrorVersion: loadErrorVersion,
    // Recomputed: the engine's answer (or a placeholder) may change it.
    hasSettings: value.any((p) => p.hasSettings),
  );

  /// Its file, relative to [root] (Aniyomi's folder).
  Map<String, dynamic> toJson(String root) => {
    'info': info.toJson(),
    'repositoryUrl': info.repositoryUrl,
    'file': _relative(filePath, root),
    'providers': [for (final p in providers) p.toJson()],
    'loadError': loadError,
    'loadErrorVersion': loadErrorVersion,
    'hasSettings': hasSettings,
  };

  factory AnInstalledPlugin.fromJson(Map<String, dynamic> json, String root) => AnInstalledPlugin(
    info: AnPluginInfo.fromJson(
      Map<String, dynamic>.from(json['info'] as Map),
      _anText(json['repositoryUrl']) ?? '',
    ),
    filePath: _resolve(json, root),
    providers: [
      for (final p in (json['providers'] as List?) ?? const [])
        if (p is Map) AnProviderInfo.fromJson(Map<String, dynamic>.from(p)),
    ],
    loadError: _anText(json['loadError']),
    loadErrorVersion: _anText(json['loadErrorVersion']),
    hasSettings: json['hasSettings'] as bool?,
  );

  static String _relative(String path, String root) {
    final normalized = path.replaceAll('\\', '/');
    final base = '${root.replaceAll('\\', '/')}/';
    return normalized.startsWith(base) ? normalized.substring(base.length) : normalized;
  }

  static String _resolve(Map<String, dynamic> json, String root) {
    final file = _anText(json['file']);
    if (file != null) return file.startsWith('/') || file.contains(':') ? file : '$root/$file';
    final legacy = (_anText(json['filePath']) ?? '').replaceAll('\\', '/');
    const marker = '/extensions/aniyomi/';
    final at = legacy.indexOf(marker);
    return at < 0 ? legacy : '$root/${legacy.substring(at + marker.length)}';
  }
}
