import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../domain/entity/multimedia_item.dart';
import '../extensions/base_provider.dart';
import '../logger/app_logger.dart';
import 'vega_runtime.dart';
import 'vega_settings.dart';
import 'vega_source.dart';

/// A provider installed on this device: its manifest entry, the source it
/// came from, and which of its modules were downloaded.
class VegaInstalled {
  const VegaInstalled({
    required this.source,
    required this.entry,
    required this.modules,
  });

  final VegaSource source;
  final VegaManifestEntry entry;

  /// The module files present: `catalog`, `posts`, `meta`, `stream`, and
  /// `episodes` / `settings` when the provider has them.
  final Set<String> modules;

  String get id => VegaProvider.idFor(source.key, entry.value);

  Map<String, dynamic> toJson() => {
    'source': source.toJson(),
    'entry': entry.toJson(),
    'modules': modules.toList()..sort(),
  };

  static VegaInstalled? fromJson(Object? json) {
    if (json is! Map) return null;
    final source = VegaSource.fromJson(json['source']);
    final entry = VegaManifestEntry.fromJson(json['entry']);
    if (source == null || entry == null) return null;
    return VegaInstalled(
      source: source,
      entry: entry,
      modules: {
        if (json['modules'] is List)
          for (final module in json['modules'] as List) module.toString(),
      },
    );
  }
}

/// What a [VegaProvider] needs from the app: the runtime, its module code,
/// the state it keeps between calls, and its source's site addresses.
abstract interface class VegaHost {
  VegaRuntime get runtime;

  /// [module]'s code for [installed], or null when it isn't on the device.
  Future<String?> code(VegaInstalled installed, String module);

  /// What [providerId] kept between calls.
  Future<VegaProviderState> stateOf(String providerId);

  void saveState(String providerId, VegaProviderState state);

  /// [source]'s `urls.json` (key → `{name, url}`), or empty.
  Future<Map<String, dynamic>> baseUrls(VegaSource source);
}

/// One row on the provider's Home: a catalog entry vega-app shows the same.
class VegaCatalog {
  const VegaCatalog(this.title, this.filter);
  final String title;
  final String filter;

  static List<VegaCatalog> listFrom(Object? raw) => [
    if (raw is List)
      for (final item in raw)
        if (item is Map && item['title'] != null)
          VegaCatalog(
            item['title'].toString(),
            item['filter']?.toString() ?? '',
          ),
  ];
}

/// A Vega provider as the app knows providers: Home rows from its catalog,
/// search, details with seasons and episodes, and streams.
class VegaProvider extends SkyStreamProvider {
  VegaProvider({required this.installed, required VegaHost host})
    : _host = host;

  static const String idPrefix = 'vega:';

  static String idFor(String sourceKey, String value) =>
      '$idPrefix$sourceKey/$value';

  static bool isVegaId(String? id) => id != null && id.startsWith(idPrefix);

  /// What an episode's or movie's url starts with: the links to resolve.
  static const String tokenPrefix = 'vega-links:';

  final VegaInstalled installed;
  final VegaHost _host;
  Future<List<VegaCatalog>>? _catalog;

  VegaManifestEntry get _entry => installed.entry;

  @override
  String get packageName => installed.id;

  @override
  String get name => _entry.displayName;

  @override
  String get mainUrl => installed.source.url;

  @override
  String get version => _entry.version;

  @override
  List<String> get languages => const [];

  @override
  Set<ProviderType> get supportedTypes => const {
    ProviderType.movie,
    ProviderType.series,
  };

  @override
  String? get checkSource => packageName;

  /// Runs one export of [module]. The provider's state is kept whether the
  /// call worked or not; its value comes back, or its error is thrown.
  Future<Object?> _call(
    String module, {
    String? exportName,
    List<String> resolve = const [],
    Map<String, dynamic> args = const {},
    bool personWaiting = false,
  }) async {
    final code = await _host.code(installed, module);
    if (code == null) {
      throw VegaRuntimeException('$name has no $module module');
    }
    final result = await _host.runtime.run(
      code: code,
      providerId: packageName,
      source: packageName,
      exportName: exportName,
      resolve: resolve,
      args: args,
      state: await _host.stateOf(packageName),
      baseUrls: await _host.baseUrls(installed.source),
      personWaiting: personWaiting,
    );
    _host.saveState(packageName, result.state);
    return result.valueOrThrow;
  }

  // --------------------------------------------------------------- settings

  /// Whether its `settings` module is installed. Whether it gets a gear is
  /// `VegaRepository.offersSettings`'s to say: the module must also declare
  /// fields.
  bool get hasSettings => installed.modules.contains('settings');

  /// The fields its settings module declares, each with the value the
  /// provider reads now (see [VegaSettingField.valueOf]). [personWaiting]
  /// is false for the background check of whether there are any, so a bot
  /// check met on the way is not put in front of anyone.
  Future<List<({VegaSettingField field, Object? value})>> settings({
    bool personWaiting = true,
  }) async {
    final value = await _call(
      'settings',
      exportName: 'getSettingsSchema',
      personWaiting: personWaiting,
    );
    final kv = (await _host.stateOf(packageName)).kv;
    return [
      for (final field in VegaSettingField.listFrom(value))
        (field: field, value: field.valueOf(kv[field.key])),
    ];
  }

  /// Stores [changes] (field key to value; null forgets the key) where the
  /// provider reads them, its kvStore. What it built from the old values -
  /// its Home rows - is read afresh.
  Future<void> saveSettings(Map<String, Object?> changes) async {
    if (changes.isEmpty) return;
    final state = await _host.stateOf(packageName);
    _host.saveState(
      packageName,
      VegaProviderState(
        state: state.state,
        kv: vegaKvWith(state.kv, changes),
        cookies: state.cookies,
      ),
    );
    _catalog = null;
  }

  /// Puts it back as installed, as vega-app's "Reset" does: every setting
  /// and everything it stored (its kvStore and state) is forgotten, so each
  /// field reads its default again. The sites' cookies stay - they are the
  /// browser's, not the provider's settings (a bot check passed stays so).
  Future<void> resetSettings() async {
    final state = await _host.stateOf(packageName);
    _host.saveState(packageName, VegaProviderState(cookies: state.cookies));
    _catalog = null;
  }

  /// Runs a button field's action (`onSettingsAction`).
  Future<void> settingsAction(String key) async {
    await _call(
      'settings',
      exportName: 'onSettingsAction',
      args: {'key': key},
      personWaiting: true,
    );
    _catalog = null;
  }

  Future<List<VegaCatalog>> catalog() => _catalog ??= () async {
    try {
      final value = await _call('catalog', resolve: const ['catalog']);
      return VegaCatalog.listFrom(value is Map ? value['catalog'] : null);
    } catch (_) {
      _catalog = null; // A failed read is asked again next time.
      rethrow;
    }
  }();

  Future<List<MultimediaItem>> _posts(
    String exportName,
    Map<String, dynamic> args,
  ) async {
    final value = await _call(
      'posts',
      exportName: exportName,
      args: {...args, 'providerValue': _entry.value},
    );
    return postsToItems(value, provider: packageName);
  }

  @override
  Future<List<MultimediaItem>> search(
    String query, {
    CancelToken? cancelToken,
  }) async {
    try {
      return await _posts('getSearchPosts', {'searchQuery': query, 'page': 1});
    } catch (error) {
      talker.warning('[Vega] $name search failed: $error');
      return const [];
    }
  }

  /// How many Home rows load at once.
  static const int _homeConcurrency = 4;

  @override
  Future<Map<String, List<MultimediaItem>>> getHome() async {
    final rows = await catalog();
    if (rows.isEmpty) throw Exception('$name has no Home rows');
    final pages = List<List<MultimediaItem>>.filled(rows.length, const []);
    Object? failure;
    var next = 0;
    Future<void> worker() async {
      while (next < rows.length) {
        final index = next++;
        try {
          pages[index] = await _posts('getPosts', {
            'filter': rows[index].filter,
            'page': 1,
          });
        } catch (error) {
          failure ??= error;
          talker.warning('[Vega] $name row ${rows[index].title}: $error');
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < _homeConcurrency && i < rows.length; i++) worker(),
    ]);
    final home = <String, List<MultimediaItem>>{};
    for (var i = 0; i < rows.length; i++) {
      if (pages[i].isEmpty) continue;
      var title = rows[i].title;
      for (var n = 2; home.containsKey(title); n++) {
        title = '${rows[i].title} ($n)';
      }
      home[title] = pages[i];
    }
    // An empty Home must show why, never a blank screen.
    if (home.isEmpty) throw failure ?? Exception('$name returned nothing');
    return home;
  }

  @override
  Future<HomeSectionPage?> getHomeSection(String section, int page) async {
    final rows = await catalog();
    final row = rows.where((r) => r.title == section).firstOrNull;
    if (row == null) return null;
    final items = await _posts('getPosts', {'filter': row.filter, 'page': page});
    return HomeSectionPage(items: items, hasNext: items.isNotEmpty);
  }

  @override
  Future<MultimediaItem> getDetails(String url) async {
    final value = await _call(
      'meta',
      exportName: 'getMeta',
      args: {'link': url, 'provider': _entry.value},
      personWaiting: true,
    );
    if (value is! Map) throw Exception('$name returned no details');
    final info = Map<String, dynamic>.from(value);
    final groups = await _linkGroups(info);
    return detailsToItem(
      info,
      groups,
      url: url,
      packageName: packageName,
    );
  }

  /// Each `linkList` entry with its links: its own `directLinks`, or the
  /// episodes its `episodesLink` lists, fetched a few at a time.
  Future<List<VegaLinkGroup>> _linkGroups(Map<String, dynamic> info) async {
    final raw = [
      for (final item in (info['linkList'] as List?) ?? const <Object?>[])
        if (item is Map) Map<String, dynamic>.from(item),
    ];
    // getStream is told the title's type, as vega-app's player tells it.
    final type = '${info['type'] ?? 'movie'}';
    final groups = List<VegaLinkGroup?>.filled(raw.length, null);
    final pending = <int>[];
    for (var i = 0; i < raw.length; i++) {
      final direct = raw[i]['directLinks'];
      if (direct is List && direct.isNotEmpty) {
        groups[i] = VegaLinkGroup.fromJson(raw[i], direct, type: type);
      } else if (raw[i]['episodesLink'] is String &&
          installed.modules.contains('episodes')) {
        pending.add(i);
      }
    }
    var next = 0;
    Future<void> worker() async {
      while (next < pending.length) {
        final index = pending[next++];
        try {
          final episodes = await _call(
            'episodes',
            exportName: 'getEpisodes',
            args: {'url': raw[index]['episodesLink']},
            personWaiting: true,
          );
          if (episodes is List) {
            groups[index] = VegaLinkGroup.fromJson(
              raw[index],
              episodes,
              type: type,
            );
          }
        } catch (error) {
          talker.warning(
            '[Vega] $name episodes of ${raw[index]['title']}: $error',
          );
        }
      }
    }

    await Future.wait([for (var i = 0; i < 3 && i < pending.length; i++) worker()]);
    return [for (final group in groups) ?group];
  }

  /// How many links resolve at once.
  static const int _streamConcurrency = 3;

  @override
  Future<List<StreamResult>> loadStreams(String url) async {
    final links = decodeToken(url);
    if (links.isEmpty) throw Exception('Nothing to play here');
    final found = List<List<StreamResult>>.filled(links.length, const []);
    Object? failure;
    var next = 0;
    Future<void> worker() async {
      while (next < links.length) {
        final index = next++;
        final link = links[index];
        try {
          final value = await _call(
            'stream',
            exportName: 'getStream',
            args: {'link': link.link, 'type': link.type, 'isDownload': false},
            personWaiting: true,
          );
          found[index] = streamsFrom(
            value,
            quality: link.quality,
            cookies: (await _host.stateOf(packageName)).cookies,
          );
        } catch (error) {
          failure ??= error;
          talker.warning('[Vega] $name stream ${link.label}: $error');
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < _streamConcurrency && i < links.length; i++) worker(),
    ]);
    final streams = [for (final list in found) ...list];
    if (streams.isEmpty && failure != null) throw failure!;
    return streams;
  }

  // ---------------------------------------------------------------- mapping

  /// A posts module's result as Home or search items.
  static List<MultimediaItem> postsToItems(
    Object? value, {
    required String provider,
  }) {
    if (value is! List) return const [];
    final items = <MultimediaItem>[];
    final seen = <String>{};
    for (final post in value) {
      if (post is! Map) continue;
      final link = post['link']?.toString() ?? '';
      final title = post['title']?.toString().trim() ?? '';
      if (link.isEmpty || title.isEmpty || !seen.add(link)) continue;
      items.add(
        MultimediaItem(
          title: title,
          url: link,
          posterUrl: post['image']?.toString() ?? '',
          provider: provider,
        ),
      );
    }
    return items;
  }

  /// A meta module's `Info` and its resolved link groups as the details the
  /// app shows. A movie is one entry carrying every quality's links; a
  /// series' groups are merged by season so each episode lists every
  /// quality's link, as one entry with all its sources.
  static MultimediaItem detailsToItem(
    Map<String, dynamic> info,
    List<VegaLinkGroup> groups, {
    required String url,
    required String packageName,
  }) {
    String? text(Object? raw) {
      final value = raw?.toString().trim();
      return value == null || value.isEmpty ? null : value;
    }

    final title = text(info['title']) ?? '';
    final isSeries = '${info['type']}'.toLowerCase() != 'movie';
    final episodes = <Episode>[];
    final seasonNames = <SeasonName>[];
    if (!isSeries) {
      final links = [
        for (final group in groups)
          for (final episode in group.episodes) ...episode.links,
      ];
      if (links.isNotEmpty) {
        episodes.add(
          Episode(
            name: title,
            url: encodeToken(links),
            season: 1,
            episode: 1,
          ),
        );
      }
    } else {
      final seasons = _seasonsOf(groups);
      for (final season in seasons) {
        if (season.name != null) {
          seasonNames.add(SeasonName(season: season.number, name: season.name));
        }
        for (final episode in season.episodes) {
          episodes.add(
            Episode(
              name: episode.name,
              url: encodeToken(episode.links),
              season: season.number,
              episode: episode.number,
              description: episode.description,
              posterUrl: episode.image,
            ),
          );
        }
      }
    }

    final imdb = text(info['imdbId']);
    final rating = double.tryParse(text(info['rating']) ?? '');
    final background = text(info['image']);
    return MultimediaItem(
      title: title,
      url: url,
      posterUrl: text(info['poster']) ?? background ?? '',
      bannerUrl: background,
      logoUrl: text(info['logo']),
      description: text(info['synopsis']),
      contentType: isSeries
          ? MultimediaContentType.series
          : MultimediaContentType.movie,
      provider: packageName,
      score: rating,
      tags: [
        for (final tag in (info['tags'] as List?) ?? const <Object?>[])
          ?text(tag),
      ],
      cast: [
        for (final actor in (info['cast'] as List?) ?? const <Object?>[])
          if (text(actor) case final name?) Actor(name: name),
      ],
      trailers: [
        if (text(info['trailerUrl']) case final trailer?) Trailer(url: trailer),
      ],
      imdbId: imdb != null && RegExp(r'^tt\d{6,}$').hasMatch(imdb) ? imdb : null,
      tmdbId: int.tryParse(text(info['tmdbId']) ?? ''),
      seasonNames: seasonNames.isEmpty ? null : seasonNames,
      episodes: episodes,
      episodesError: episodes.isEmpty ? 'This title has no links yet' : null,
    );
  }

  /// [groups] by season: a group's season from its title (`Season 2`,
  /// `S02`), else its own place among those without one. Groups of one
  /// season (its qualities) merge, episode by episode.
  static List<_Season> _seasonsOf(List<VegaLinkGroup> groups) {
    final seasons = <int, _Season>{};
    final unnamed = <String, int>{};
    var nextFree = 1;
    final numbered = {
      for (final group in groups) ?_seasonNumber(group.title),
    };
    int freeNumber() {
      while (numbered.contains(nextFree) || seasons.containsKey(nextFree)) {
        nextFree++;
      }
      return nextFree;
    }

    for (final group in groups) {
      final number =
          _seasonNumber(group.title) ??
          unnamed.putIfAbsent(_withoutQuality(group.title), freeNumber);
      final season = seasons.putIfAbsent(
        number,
        () => _Season(
          number,
          _seasonNumber(group.title) == null && groups.length > 1
              ? _withoutQuality(group.title)
              : null,
        ),
      );
      for (var i = 0; i < group.episodes.length; i++) {
        final episode = group.episodes[i];
        final at = _episodeNumber(episode.title) ?? i + 1;
        season.add(at, episode);
      }
    }
    return seasons.values.toList()..sort((a, b) => a.number.compareTo(b.number));
  }

  static int? _seasonNumber(String title) {
    final match = RegExp(
      r'\bseason\s*(\d{1,3})\b|\bS(\d{1,2})(?:\b|E\d)',
      caseSensitive: false,
    ).firstMatch(title);
    final value = match?.group(1) ?? match?.group(2);
    return value == null ? null : int.tryParse(value);
  }

  static int? _episodeNumber(String title) {
    final match = RegExp(
      r'\b(?:episode|ep)\.?\s*(\d{1,4})\b|\bE(\d{1,4})\b|^\s*(\d{1,4})\s*[.:)\-]',
      caseSensitive: false,
    ).firstMatch(title);
    final value = match?.group(1) ?? match?.group(2) ?? match?.group(3);
    return value == null ? null : int.tryParse(value);
  }

  static final _qualityPattern = RegExp(
    r'\b(?:\d{3,4}p|4k|uhd|hd|sd)\b',
    caseSensitive: false,
  );

  static String _withoutQuality(String title) => title
      .replaceAll(_qualityPattern, '')
      .replaceAll(RegExp(r'[\s•|·\-]+$|^[\s•|·\-]+'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();

  /// A get-stream result as the app's streams: the quality the link group
  /// named when the stream names none, and the provider's cookies for the
  /// stream's site when it sets no Cookie itself (vega-app's
  /// `withJarCookies`), since the player shares no cookie store with it.
  static List<StreamResult> streamsFrom(
    Object? value, {
    String? quality,
    Map<String, Map<String, String>> cookies = const {},
  }) {
    if (value is! List) return const [];
    final out = <StreamResult>[];
    for (final raw in value) {
      if (raw is! Map) continue;
      final link = raw['link']?.toString().trim() ?? '';
      if (link.isEmpty) continue;
      final headers = <String, String>{
        if (raw['headers'] is Map)
          for (final e in (raw['headers'] as Map).entries)
            if (e.value != null) e.key.toString(): e.value.toString(),
      };
      final uri = Uri.tryParse(link);
      final jar = uri == null ? null : cookies[uri.host];
      if (jar != null &&
          jar.isNotEmpty &&
          (uri!.scheme == 'http' || uri.scheme == 'https') &&
          !headers.keys.any((k) => k.toLowerCase() == 'cookie')) {
        headers['Cookie'] = jar.entries.map((e) => '${e.key}=${e.value}').join('; ');
      }
      final named = raw['quality']?.toString() ?? quality ?? '';
      final type = raw['type']?.toString().toLowerCase() ?? '';
      // An HLS link without a height is a master playlist: adaptive.
      final height = streamQualityIn(named) ??
          (type == 'm3u8' || type == 'hls' || (uri?.path.endsWith('.m3u8') ?? false)
              ? 0
              : null);
      final drm = raw['drm'];
      final clearKeys = drm is Map && drm['clearKeys'] is Map
          ? (drm['clearKeys'] as Map).entries.firstOrNull
          : null;
      out.add(
        StreamResult(
          url: link,
          source: raw['server']?.toString() ?? 'Vega',
          providerName: _streamLabel(_qualityLabel(named), raw),
          quality: height,
          headers: headers.isEmpty ? null : headers,
          subtitles: [
            for (final track in (raw['subtitles'] as List?) ?? const <Object?>[])
              if (track is Map && track['uri'] is String)
                SubtitleFile(
                  url: track['uri'] as String,
                  label: track['title']?.toString() ??
                      track['language']?.toString() ??
                      'Subtitle',
                  lang: track['language']?.toString(),
                ),
          ],
          drmKid: clearKeys?.key.toString(),
          drmKey: clearKeys?.value.toString(),
          licenseUrl: drm is Map ? drm['licenseServer']?.toString() : null,
          skips: StreamSkip.listFrom(raw['skip']),
        ),
      );
    }
    return out;
  }

  /// The row's label: its quality, then what the provider tagged it with
  /// (`tag`, or `tags` joined - seeders, codec, size, `LIVE`), without
  /// saying the quality twice.
  static String _streamLabel(String? quality, Map<Object?, Object?> raw) {
    final tags = raw['tags'];
    final parts = <String>[
      for (final part in tags is List
          ? tags.map((t) => '$t')
          : '${raw['tag'] ?? ''}'.split(RegExp(r'\s*[•|]\s*')))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    final seen = <String>{if (quality != null) quality.toLowerCase()};
    return [
      ?quality,
      for (final part in parts)
        if (seen.add(part.toLowerCase())) part,
    ].join(' • ');
  }

  static String? _qualityLabel(String quality) {
    final trimmed = quality.trim();
    if (trimmed.isEmpty) return null;
    return RegExp(r'^\d{3,4}$').hasMatch(trimmed) ? '${trimmed}p' : trimmed;
  }

  static String encodeToken(List<VegaLink> links) =>
      '$tokenPrefix${jsonEncode([for (final link in links) link.toJson()])}';

  static List<VegaLink> decodeToken(String url) {
    if (!url.startsWith(tokenPrefix)) return const [];
    try {
      final decoded = jsonDecode(url.substring(tokenPrefix.length));
      return [
        if (decoded is List)
          for (final item in decoded) ?VegaLink.fromJson(item),
      ];
    } catch (_) {
      return const [];
    }
  }
}

/// One link a get-stream call resolves, with what the details named it.
class VegaLink {
  const VegaLink({
    required this.link,
    required this.type,
    this.quality,
    this.label = '',
  });

  final String link;

  /// `movie` or `series`, as getStream wants it.
  final String type;
  final String? quality;
  final String label;

  Map<String, dynamic> toJson() => {
    'l': link,
    't': type,
    if (quality != null) 'q': quality,
    if (label.isNotEmpty) 'n': label,
  };

  static VegaLink? fromJson(Object? json) {
    if (json is! Map || json['l'] is! String) return null;
    return VegaLink(
      link: json['l'] as String,
      type: json['t']?.toString() ?? 'movie',
      quality: json['q']?.toString(),
      label: json['n']?.toString() ?? '',
    );
  }
}

/// A `linkList` entry with its episodes (a movie's are its files).
class VegaLinkGroup {
  const VegaLinkGroup({
    required this.title,
    required this.episodes,
    this.quality,
  });

  final String title;
  final String? quality;
  final List<VegaEpisode> episodes;

  /// [group]'s [items] (its direct links or fetched episodes), each to be
  /// resolved as a title of [type].
  static VegaLinkGroup fromJson(
    Map<String, dynamic> group,
    List<Object?> items, {
    required String type,
  }) {
    final title = group['title']?.toString() ?? '';
    final quality = group['quality']?.toString() ??
        VegaProvider._qualityPattern.firstMatch(title)?.group(0);
    return VegaLinkGroup(
      title: title,
      quality: quality,
      episodes: [
        for (final item in items)
          if (item is Map && item['link'] is String)
            VegaEpisode(
              title: item['title']?.toString() ?? '',
              description: item['description']?.toString(),
              image: item['image']?.toString(),
              links: [
                VegaLink(
                  link: item['link'] as String,
                  type: type,
                  quality: quality,
                  label: title,
                ),
              ],
            ),
      ],
    );
  }
}

class VegaEpisode {
  const VegaEpisode({
    required this.title,
    required this.links,
    this.description,
    this.image,
  });

  final String title;
  final String? description;
  final String? image;
  final List<VegaLink> links;
}

class _Season {
  _Season(this.number, this.name);
  final int number;
  final String? name;
  final Map<int, _MergedEpisode> _episodes = {};

  void add(int number, VegaEpisode episode) {
    final merged = _episodes[number];
    if (merged == null) {
      _episodes[number] = _MergedEpisode(number, episode);
    } else {
      merged.links.addAll(episode.links);
    }
  }

  List<_MergedEpisode> get episodes =>
      _episodes.values.toList()..sort((a, b) => a.number.compareTo(b.number));
}

class _MergedEpisode {
  _MergedEpisode(this.number, VegaEpisode first)
    : name = first.title.trim().isEmpty ? 'Episode $number' : first.title.trim(),
      description = first.description,
      image = first.image,
      links = [...first.links];

  final int number;
  final String name;
  final String? description;
  final String? image;
  final List<VegaLink> links;
}
