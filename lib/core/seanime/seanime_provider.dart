import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../domain/entity/multimedia_item.dart';
import '../extensions/base_provider.dart';
import '../logger/app_logger.dart';
import 'seanime_anilist.dart';
import 'seanime_extension.dart';
import 'seanime_runtime.dart';

/// An extension installed on this device: its manifest, the source it came
/// from, and the person's values for its settings.
class SeanimeInstalled {
  const SeanimeInstalled({
    required this.source,
    required this.manifest,
    this.prefs = const {},
    this.prefsVersion,
  });

  final SeanimeSource source;
  final SeanimeManifest manifest;

  /// What the person set; [effectivePrefs] fills in the defaults.
  final Map<String, String> prefs;

  /// The `userConfig.version` [prefs] were saved for. Null for what an
  /// older build saved, which is taken as the current form.
  final int? prefsVersion;

  /// An update changed its settings form since they were saved. Seanime
  /// keeps the values but runs it only once they are saved again
  /// ("user config is incompatible").
  bool get configOutdated =>
      prefs.isNotEmpty &&
      prefsVersion != null &&
      prefsVersion != manifest.configVersion;

  String get id => SeanimeProvider.idFor(manifest.id);

  /// Every setting's value: the person's, or the manifest's default.
  /// A saved value a field can no longer hold (an option an update dropped)
  /// falls back as the field's own would.
  Map<String, String> get effectivePrefs => {
    ...manifest.defaults,
    ...prefs,
    for (final field in manifest.configFields)
      if (prefs.containsKey(field.name))
        field.name: field.normalize(prefs[field.name]),
  };

  /// It will not run before its settings are saved, as in Seanime: they
  /// are required and none are saved, or an update changed their form
  /// ([configOutdated]).
  bool get needsSetup =>
      manifest.hasSettings &&
      ((manifest.requiresConfig && prefs.isEmpty) || configOutdated);

  SeanimeInstalled copyWith({
    SeanimeSource? source,
    SeanimeManifest? manifest,
    Map<String, String>? prefs,
    int? prefsVersion,
  }) => SeanimeInstalled(
    source: source ?? this.source,
    manifest: manifest ?? this.manifest,
    prefs: prefs ?? this.prefs,
    prefsVersion: prefsVersion ?? this.prefsVersion,
  );

  Map<String, dynamic> toJson() => {
    'source': source.toJson(),
    'manifest': manifest.toJson(),
    if (prefs.isNotEmpty) 'prefs': prefs,
    if (prefs.isNotEmpty && prefsVersion != null) 'prefsVersion': prefsVersion,
  };

  static SeanimeInstalled? fromJson(Object? json) {
    if (json is! Map) return null;
    final source = SeanimeSource.fromJson(json['source']);
    final manifest = SeanimeManifest.fromJson(json['manifest']);
    if (source == null || manifest == null) return null;
    return SeanimeInstalled(
      source: source,
      manifest: manifest,
      prefs: {
        if (json['prefs'] is Map)
          for (final e in (json['prefs'] as Map).entries)
            e.key.toString(): e.value.toString(),
      },
      prefsVersion: switch (json['prefsVersion']) {
        final num version => version.toInt(),
        _ => null,
      },
    );
  }
}

/// AniList login is what Seanime extensions work from.
class SeanimeLoginRequired implements Exception {
  const SeanimeLoginRequired();
  @override
  String toString() =>
      'Seanime extensions work from your AniList account: log in to AniList '
      'in Settings → Accounts.';
}

/// What a [SeanimeProvider] needs from the app.
abstract interface class SeanimeHost {
  SeanimeRuntime get runtime;
  SeanimeAniList get aniList;

  /// Whether the person is logged in to AniList.
  Future<bool> loggedIn();

  /// Whether dubbed sources are looked for as well as subbed ones.
  bool get includeDub;

  /// [installed]'s code, in JavaScript; null when it isn't on the device.
  Future<String?> code(SeanimeInstalled installed);

  Future<SeanimeExtensionState> stateOf(String extensionId);

  void saveState(String extensionId, SeanimeExtensionState state);
}

/// A Seanime extension as the app knows providers. Home, search and details
/// are AniList's — as in Seanime, which looks every title up there — and the
/// extension finds an episode's streams: from its site for an
/// online-streaming extension, as torrents for a torrent one.
class SeanimeProvider extends SkyStreamProvider {
  SeanimeProvider({required this.installed, required SeanimeHost host})
    : _host = host;

  static const String idPrefix = 'seanime:';

  static String idFor(String extensionId) => '$idPrefix$extensionId';

  static bool isSeanimeId(String? id) => id != null && id.startsWith(idPrefix);

  /// A title's url: `seanime://anilist/<id>`.
  static String mediaUrl(int id) => 'seanime://anilist/$id';

  /// What an episode's url starts with.
  static const String episodePrefix = 'seanime-episode:';

  final SeanimeInstalled installed;
  final SeanimeHost _host;

  SeanimeManifest get _manifest => installed.manifest;

  bool get isTorrent => _manifest.type == SeanimeExtensionType.animeTorrent;

  @override
  String get packageName => installed.id;

  @override
  String get name => _manifest.name;

  @override
  String get mainUrl =>
      _manifest.website.isNotEmpty ? _manifest.website : installed.source.url;

  @override
  String get version => _manifest.version;

  @override
  List<String> get languages {
    final lang = _manifest.lang.toLowerCase();
    return lang.isEmpty || lang == 'multi' ? const [] : [lang];
  }

  @override
  Set<ProviderType> get supportedTypes => const {
    ProviderType.anime,
    ProviderType.movie,
  };

  @override
  String? get checkSource => 'seanime:${_manifest.id}';

  Future<void> _requireLogin() async {
    if (!await _host.loggedIn()) throw const SeanimeLoginRequired();
  }

  List<MultimediaItem> _items(Iterable<SeanimeMedia> media) => [
    for (final m in media) m.toItem(provider: packageName, url: mediaUrl(m.id)),
  ];

  @override
  Future<Map<String, List<MultimediaItem>>> getHome() async {
    await _requireLogin();
    final pages = await Future.wait([
      for (final section in SeanimeSection.values)
        _host.aniList
            .section(section)
            .then<SeanimeMediaPage?>((page) => page)
            .catchError((Object error) {
              talker.warning('[Seanime] ${section.title}: $error');
              return null;
            }),
    ]);
    final home = <String, List<MultimediaItem>>{
      for (var i = 0; i < pages.length; i++)
        if (pages[i] case final page? when page.items.isNotEmpty)
          SeanimeSection.values[i].title: _items(page.items),
    };
    if (home.isEmpty) {
      // An empty Home must show why: AniList's own answer.
      await _host.aniList.section(SeanimeSection.trending);
      throw Exception('AniList returned nothing');
    }
    return home;
  }

  @override
  Future<HomeSectionPage?> getHomeSection(String section, int page) async {
    final row = SeanimeSection.byTitle(section);
    if (row == null) return null;
    await _requireLogin();
    final result = await _host.aniList.section(row, page: page);
    return HomeSectionPage(items: _items(result.items), hasNext: result.hasNext);
  }

  @override
  Future<List<MultimediaItem>> search(
    String query, {
    CancelToken? cancelToken,
  }) async {
    final text = query.trim();
    if (text.isEmpty) return const [];
    await _requireLogin();
    return _items(await _host.aniList.search(text));
  }

  /// The AniList id [url] names: this provider's own url, an AniList page,
  /// or an episode's url.
  static int? mediaIdOf(String url) {
    final episode = _EpisodeToken.parse(url);
    if (episode != null) return episode.media;
    final match = RegExp(
      r'^(?:seanime://anilist/|https?://(?:www\.)?anilist\.co/anime/)(\d+)',
    ).firstMatch(url.trim());
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  @override
  Future<MultimediaItem> getDetails(String url) async {
    final id = mediaIdOf(url);
    if (id == null) throw Exception('$name cannot open $url');
    await _requireLogin();
    final media = await _host.aniList.media(id);

    var count = media.isMovie ? 1 : media.availableEpisodes;
    String? error;
    if (media.status == 'NOT_YET_RELEASED') {
      count = 0;
      error = 'This title has not aired yet';
    } else if (count == 0 && !isTorrent) {
      // AniList doesn't know how many: the extension's own list says.
      try {
        count = await _listedEpisodes(media);
      } catch (e) {
        error = '$e';
      }
    }
    if (count == 0) count = media.episodes ?? 1;

    final episodes = [
      for (var n = 1; n <= count && error == null; n++)
        Episode(
          name: media.isMovie ? media.title : 'Episode $n',
          url: _EpisodeToken(media: id, number: n).encode(),
          season: 1,
          episode: n,
        ),
    ];
    return media.toItem(
      provider: packageName,
      url: mediaUrl(id),
      episodes: episodes,
      episodesError: episodes.isEmpty ? (error ?? 'No episodes') : null,
    );
  }

  Future<int> _listedEpisodes(SeanimeMedia media) async {
    final value = await _run(
      'episodes',
      {'media': media.toSeanime(), 'dub': false},
      personWaiting: true,
    );
    final list = value is Map ? value['episodes'] : null;
    var highest = 0;
    if (list is List) {
      for (final e in list) {
        final n = e is Map ? (e['number'] as num?)?.toInt() ?? 0 : 0;
        if (n > highest) highest = n;
      }
    }
    return highest;
  }

  @override
  Future<List<StreamResult>> loadStreams(String url) async {
    final token = _EpisodeToken.parse(url) ??
        switch (mediaIdOf(url)) {
          final id? => _EpisodeToken(media: id, number: 1),
          null => null,
        };
    if (token == null) throw Exception('$name cannot play $url');
    await _requireLogin();
    final media = await _host.aniList.media(token.media);

    if (isTorrent) {
      final value = await _run('torrents', {
        'media': media.toSeanime(),
        'episode': token.number,
        'limit': 12,
      }, personWaiting: true);
      final streams = torrentStreams(value, providerName: name);
      if (streams.isEmpty) {
        throw Exception('$name found no torrents for episode ${token.number}');
      }
      return streams;
    }

    final value = await _run('streams', {
      'media': media.toSeanime(),
      'episode': token.number,
      'dub': _host.includeDub,
    }, personWaiting: true);
    final streams = onlineStreams(value, providerName: name);
    if (streams.isEmpty) {
      final errors = value is Map && value['errors'] is List
          ? (value['errors'] as List).map((e) => '$e').take(3).join('; ')
          : '';
      throw Exception(
        errors.isEmpty ? '$name found no streams' : '$name: $errors',
      );
    }
    return streams;
  }

  /// Runs [op]; the state is kept whether it worked or not, and the
  /// matches it made are remembered.
  Future<Object?> _run(
    String op,
    Map<String, dynamic> args, {
    bool personWaiting = false,
  }) async {
    if (installed.needsSetup) {
      throw SeanimeSourceException(
        '$name needs its settings first: open Seanime extensions and tap its gear',
      );
    }
    final code = await _host.code(installed);
    if (code == null) throw Exception('$name is not installed');
    final state = await _host.stateOf(installed.id);
    final result = await _host.runtime.run(
      code: code,
      extensionId: _manifest.id,
      op: op,
      args: args,
      prefs: installed.effectivePrefs,
      state: state,
      personWaiting: personWaiting,
    );
    final value = result.value;
    var next = result.state;
    if (value is Map && value['matches'] is Map) {
      next = next.withMatches({
        for (final e in (value['matches'] as Map).entries)
          e.key.toString(): e.value.toString(),
      });
    }
    _host.saveState(installed.id, next);
    return result.valueOrThrow;
  }

  /// An online-streaming result's video sources as the app's streams: each
  /// server's headers go with its sources, an HLS source without a height
  /// is adaptive.
  static List<StreamResult> onlineStreams(
    Object? value, {
    required String providerName,
  }) {
    final sources = value is Map ? value['sources'] : null;
    if (sources is! List) return const [];
    final out = <StreamResult>[];
    final seen = <String>{};
    Map<String, String> strings(Object? raw) => {
      if (raw is Map)
        for (final e in raw.entries)
          if (e.value != null && '${e.value}'.isNotEmpty)
            e.key.toString(): e.value.toString(),
    };
    for (final server in sources) {
      if (server is! Map || server['videoSources'] is! List) continue;
      final serverHeaders = strings(server['headers']);
      final dub = server['dub'] == true;
      final serverName = server['server']?.toString().trim() ?? '';
      for (final video in server['videoSources'] as List) {
        if (video is! Map) continue;
        final url = video['url']?.toString().trim() ?? '';
        if (url.isEmpty || !seen.add('$url|$dub')) continue;
        final type = video['type']?.toString().toLowerCase() ?? '';
        final named = video['quality']?.toString() ?? '';
        var quality = streamQualityIn(named);
        if (quality == null && (type == 'm3u8' || url.contains('.m3u8'))) {
          quality = 0;
        }
        final headers = {...serverHeaders, ...strings(video['headers'])};
        final label = [
          if (serverName.isNotEmpty) serverName,
          if (video['label'] case final String l when l.trim().isNotEmpty) l.trim(),
          if (named.isNotEmpty && quality == null) named,
          if (dub) 'Dub',
        ].join(' · ');
        out.add(
          StreamResult(
            url: url,
            source: label.isEmpty ? 'Seanime' : label,
            providerName: providerName,
            quality: quality,
            headers: headers.isEmpty ? null : headers,
            subtitles: [
              for (final track in (video['subtitles'] as List?) ?? const [])
                if (track is Map &&
                    (track['url']?.toString() ?? '').isNotEmpty)
                  SubtitleFile(
                    url: track['url'].toString(),
                    label: track['language']?.toString() ??
                        track['id']?.toString() ??
                        'Subtitle',
                    lang: track['language']?.toString(),
                  ),
            ],
          ),
        );
      }
    }
    return out;
  }

  /// A torrent result as the app's streams: magnets the app's torrent
  /// streaming plays, best seeded first.
  static List<StreamResult> torrentStreams(
    Object? value, {
    required String providerName,
  }) {
    if (value is! List) return const [];
    return [
      for (final t in value)
        if (t is Map && (t['magnet']?.toString() ?? '').isNotEmpty)
          StreamResult(
            url: t['magnet'].toString(),
            source: [
              'Torrent',
              if (t['isBatch'] == true) 'Batch',
              '${t['seeders'] ?? 0} seeders',
              if ((t['size']?.toString() ?? '').isNotEmpty) t['size'].toString(),
              t['name']?.toString() ?? '',
            ].join(' · '),
            providerName: providerName,
            quality: streamQualityIn(t['resolution']),
          ),
    ];
  }
}

/// An episode: the AniList entry and the episode's number in it.
class _EpisodeToken {
  const _EpisodeToken({required this.media, required this.number});
  final int media;
  final int number;

  String encode() =>
      '${SeanimeProvider.episodePrefix}${jsonEncode({'m': media, 'e': number})}';

  static _EpisodeToken? parse(String url) {
    if (!url.startsWith(SeanimeProvider.episodePrefix)) return null;
    try {
      final json = jsonDecode(url.substring(SeanimeProvider.episodePrefix.length));
      if (json is! Map || json['m'] is! num || json['e'] is! num) return null;
      return _EpisodeToken(
        media: (json['m'] as num).toInt(),
        number: (json['e'] as num).toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}
