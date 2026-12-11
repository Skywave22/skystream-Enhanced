/// AniList, as Seanime extensions see it: Seanime looks every title up on
/// AniList and hands extensions the AniList entry (`Media`), so Home, search
/// and details for Seanime extensions come from AniList too, through the
/// person's AniList account.
library;

import 'package:dio/dio.dart';

import '../domain/entity/multimedia_item.dart';

/// An AniList anime entry: what Seanime's `Media` carries, and what the app
/// shows.
class SeanimeMedia {
  const SeanimeMedia({
    required this.id,
    this.idMal,
    this.status,
    this.format,
    this.romajiTitle,
    this.englishTitle,
    this.userPreferredTitle,
    this.episodes,
    this.nextAiringEpisode,
    this.synonyms = const [],
    this.isAdult = false,
    this.startYear,
    this.startMonth,
    this.startDay,
    this.cover,
    this.banner,
    this.description,
    this.averageScore,
    this.genres = const [],
    this.duration,
  });

  final int id;
  final int? idMal;

  /// `FINISHED`, `RELEASING`, `NOT_YET_RELEASED`, `CANCELLED`, `HIATUS`.
  final String? status;

  /// `TV`, `TV_SHORT`, `MOVIE`, `SPECIAL`, `OVA`, `ONA`, `MUSIC`.
  final String? format;
  final String? romajiTitle;
  final String? englishTitle;
  final String? userPreferredTitle;
  final int? episodes;

  /// The next episode to air, for a show still airing.
  final int? nextAiringEpisode;
  final List<String> synonyms;
  final bool isAdult;
  final int? startYear;
  final int? startMonth;
  final int? startDay;
  final String? cover;
  final String? banner;
  final String? description;
  final int? averageScore;
  final List<String> genres;
  final int? duration;

  String get title =>
      userPreferredTitle ?? englishTitle ?? romajiTitle ?? 'AniList $id';

  bool get isMovie => format == 'MOVIE';

  /// Episodes out so far: all of them, or those aired for a show airing.
  int get availableEpisodes {
    final next = nextAiringEpisode;
    if (next != null && next > 1) return next - 1;
    return episodes ?? 0;
  }

  /// Seanime's `Media`, as extensions receive it.
  Map<String, dynamic> toSeanime() => {
    'id': id,
    'idMal': ?idMal,
    'status': ?status,
    'format': ?format,
    'englishTitle': ?englishTitle,
    'romajiTitle': ?romajiTitle,
    'episodeCount': episodes ?? (availableEpisodes > 0 ? availableEpisodes : -1),
    'absoluteSeasonOffset': 0,
    'synonyms': synonyms,
    'isAdult': isAdult,
    if (startYear != null)
      'startDate': {'year': startYear, 'month': ?startMonth, 'day': ?startDay},
  };

  static SeanimeMedia? fromJson(Object? json) {
    if (json is! Map || json['id'] is! num) return null;
    final title = _map(json['title']);
    final cover = _map(json['coverImage']);
    final start = _map(json['startDate']);
    final next = _map(json['nextAiringEpisode']);
    String? text(Object? value) {
      final s = value?.toString().trim();
      return s == null || s.isEmpty ? null : s;
    }

    return SeanimeMedia(
      id: (json['id'] as num).toInt(),
      idMal: (json['idMal'] as num?)?.toInt(),
      status: text(json['status']),
      format: text(json['format']),
      romajiTitle: text(title['romaji']),
      englishTitle: text(title['english']),
      userPreferredTitle: text(title['userPreferred']),
      episodes: (json['episodes'] as num?)?.toInt(),
      nextAiringEpisode: (next['episode'] as num?)?.toInt(),
      synonyms: [
        if (json['synonyms'] is List)
          for (final s in json['synonyms'] as List) ?text(s),
      ],
      isAdult: json['isAdult'] == true,
      startYear: (start['year'] as num?)?.toInt(),
      startMonth: (start['month'] as num?)?.toInt(),
      startDay: (start['day'] as num?)?.toInt(),
      cover: text(cover['extraLarge']) ?? text(cover['large']),
      banner: text(json['bannerImage']),
      description: text(json['description']),
      averageScore: (json['averageScore'] as num?)?.toInt(),
      genres: [
        if (json['genres'] is List)
          for (final g in json['genres'] as List) ?text(g),
      ],
      duration: (json['duration'] as num?)?.toInt(),
    );
  }

  /// The app's item for this entry, from [provider], at [url].
  MultimediaItem toItem({
    required String provider,
    required String url,
    List<Episode>? episodes,
    String? episodesError,
  }) => MultimediaItem(
    title: title,
    url: url,
    posterUrl: cover ?? '',
    bannerUrl: banner,
    description: _plain(description),
    contentType: isMovie
        ? MultimediaContentType.movie
        : MultimediaContentType.anime,
    provider: provider,
    year: startYear,
    score: averageScore == null ? null : averageScore! / 10,
    duration: duration,
    status: switch (status) {
      'FINISHED' => ShowStatus.completed,
      'RELEASING' || 'HIATUS' => ShowStatus.ongoing,
      'NOT_YET_RELEASED' => ShowStatus.upcoming,
      _ => ShowStatus.unknown,
    },
    tags: genres.isEmpty ? null : genres,
    isAdult: isAdult,
    syncData: {
      'anilist': '$id',
      if (idMal != null) 'mal': '$idMal',
    },
    episodes: episodes,
    episodesError: episodesError,
  );

  static String? _plain(String? html) {
    if (html == null) return null;
    final text = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return text.isEmpty ? null : text;
  }
}

/// [value] when it is a map, else an empty one.
Map<Object?, Object?> _map(Object? value) =>
    value is Map ? value : const <Object?, Object?>{};

class SeanimeAniListException implements Exception {
  const SeanimeAniListException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A page of entries and whether another follows.
typedef SeanimeMediaPage = ({List<SeanimeMedia> items, bool hasNext});

/// The rows Home shows for Seanime extensions.
enum SeanimeSection {
  trending('Trending now'),
  season('Popular this season'),
  upcoming('Upcoming'),
  popular('All-time popular'),
  top('Top rated');

  const SeanimeSection(this.title);
  final String title;

  static SeanimeSection? byTitle(String title) =>
      values.where((s) => s.title == title).firstOrNull;
}

/// AniList's GraphQL API, with the person's token when they are logged in.
class SeanimeAniList {
  SeanimeAniList({required Dio dio, required Future<String?> Function() token})
    : _dio = dio,
      _token = token;

  final Dio _dio;
  final Future<String?> Function() _token;

  /// Every Seanime extension shows the same AniList rows and entries: they
  /// are asked for once in a while, not once per extension.
  static const Duration _rowsAge = Duration(minutes: 15);
  static const Duration _mediaAge = Duration(minutes: 30);
  static const int _maxCached = 200;
  final Map<String, ({Future<SeanimeMediaPage> value, DateTime at})> _rows =
      {};
  final Map<int, ({Future<SeanimeMedia> value, DateTime at})> _media = {};

  /// A search runs once for every Seanime extension installed: the same
  /// question, asked of AniList once.
  static const Duration _searchAge = Duration(minutes: 10);
  final Map<String, ({Future<List<SeanimeMedia>> value, DateTime at})>
  _searches = {};

  /// [load]'s answer kept in [cache] under [key] for [age]; a failed one is
  /// forgotten, to be asked again.
  static Future<T> _cached<K, T>(
    Map<K, ({Future<T> value, DateTime at})> cache,
    K key,
    Duration age,
    Future<T> Function() load,
  ) {
    final hit = cache[key];
    if (hit != null && DateTime.now().difference(hit.at) < age) return hit.value;
    final value = load();
    cache[key] = (value: value, at: DateTime.now());
    while (cache.length > _maxCached) {
      cache.remove(cache.keys.first);
    }
    value.then<void>(
      (_) {},
      onError: (Object _) {
        if (identical(cache[key]?.value, value)) cache.remove(key);
      },
    );
    return value;
  }

  static const String endpoint = 'https://graphql.anilist.co';

  static const String _fields = '''
    id idMal status format episodes duration isAdult synonyms genres
    averageScore bannerImage
    title { romaji english userPreferred }
    coverImage { extraLarge large }
    startDate { year month day }
    nextAiringEpisode { episode }
  ''';

  /// AniList's season [now] falls in, and its year: December is already the
  /// next year's winter.
  static ({String season, int year}) seasonOf(DateTime now) => switch (now
      .month) {
    12 => (season: 'WINTER', year: now.year + 1),
    1 || 2 => (season: 'WINTER', year: now.year),
    3 || 4 || 5 => (season: 'SPRING', year: now.year),
    6 || 7 || 8 => (season: 'SUMMER', year: now.year),
    _ => (season: 'FALL', year: now.year),
  };

  Future<Map<String, dynamic>> _query(
    String query,
    Map<String, dynamic> variables,
  ) async {
    final token = await _token();
    Future<Response<dynamic>> post(String? bearer) => _dio.post<dynamic>(
      endpoint,
      data: {'query': query, 'variables': variables},
      options: Options(
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (bearer != null && bearer.isNotEmpty) 'Authorization': 'Bearer $bearer',
        },
        receiveTimeout: const Duration(seconds: 20),
        validateStatus: (_) => true,
      ),
    );
    var response = await post(token);
    // A token AniList no longer takes: the public API answers the same.
    if ((response.statusCode == 400 || response.statusCode == 401) &&
        token != null) {
      response = await post(null);
    }
    final body = response.data;
    if (response.statusCode == 429) {
      throw const SeanimeAniListException(
        'AniList is limiting requests; try again in a minute',
      );
    }
    if (body is! Map || body['data'] is! Map) {
      final errors = body is Map ? body['errors'] : null;
      final message = errors is List && errors.isNotEmpty && errors.first is Map
          ? (errors.first as Map)['message']?.toString()
          : null;
      throw SeanimeAniListException(
        'AniList: ${message ?? 'HTTP ${response.statusCode}'}',
      );
    }
    return Map<String, dynamic>.from(body['data'] as Map);
  }

  SeanimeMediaPage _page(Map<String, dynamic> data) {
    final page = _map(data['Page']);
    final info = _map(page['pageInfo']);
    return (
      items: [
        if (page['media'] is List)
          for (final m in page['media'] as List) ?SeanimeMedia.fromJson(m),
      ],
      hasNext: info['hasNextPage'] == true,
    );
  }

  /// One page of [section], adult entries left out.
  Future<SeanimeMediaPage> section(
    SeanimeSection section, {
    int page = 1,
    int perPage = 24,
    DateTime? now,
  }) => _cached(
    _rows,
    '${section.name}|$page|$perPage',
    _rowsAge,
    () => _section(section, page: page, perPage: perPage, now: now),
  );

  Future<SeanimeMediaPage> _section(
    SeanimeSection section, {
    required int page,
    required int perPage,
    DateTime? now,
  }) async {
    final current = seasonOf(now ?? DateTime.now());
    final (filter, variables) = switch (section) {
      SeanimeSection.trending => ('sort: TRENDING_DESC', <String, dynamic>{}),
      SeanimeSection.season => (
        r'sort: POPULARITY_DESC, season: $season, seasonYear: $year',
        <String, dynamic>{'season': current.season, 'year': current.year},
      ),
      SeanimeSection.upcoming => (
        'sort: POPULARITY_DESC, status: NOT_YET_RELEASED',
        <String, dynamic>{},
      ),
      SeanimeSection.popular => ('sort: POPULARITY_DESC', <String, dynamic>{}),
      SeanimeSection.top => ('sort: SCORE_DESC', <String, dynamic>{}),
    };
    final declared = section == SeanimeSection.season
        ? r', $season: MediaSeason, $year: Int'
        : '';
    return _page(
      await _query(
        'query (\$page: Int, \$perPage: Int$declared) {'
        ' Page(page: \$page, perPage: \$perPage) {'
        ' pageInfo { hasNextPage }'
        ' media(type: ANIME, isAdult: false, $filter) { $_fields } } }',
        {'page': page, 'perPage': perPage, ...variables},
      ),
    );
  }

  /// AniList's matches for [query], best first.
  Future<List<SeanimeMedia>> search(String query, {int perPage = 30}) =>
      _cached(
        _searches,
        '${query.trim().toLowerCase()}|$perPage',
        _searchAge,
        () => _search(query.trim(), perPage),
      );

  Future<List<SeanimeMedia>> _search(String query, int perPage) async {
    final page = _page(
      await _query(
        r'query ($search: String, $perPage: Int) {'
        r' Page(page: 1, perPage: $perPage) { pageInfo { hasNextPage }'
        r' media(type: ANIME, search: $search, sort: SEARCH_MATCH) {'
        ' $_fields } } }',
        {'search': query, 'perPage': perPage},
      ),
    );
    return page.items;
  }

  /// The entry [id], with its description.
  Future<SeanimeMedia> media(int id) =>
      _cached(_media, id, _mediaAge, () => _mediaById(id));

  Future<SeanimeMedia> _mediaById(int id) async {
    final data = await _query(
      r'query ($id: Int) { Media(id: $id, type: ANIME) {'
      ' $_fields description(asHtml: false) } }',
      {'id': id},
    );
    final media = SeanimeMedia.fromJson(data['Media']);
    if (media == null) {
      throw SeanimeAniListException('AniList has no anime $id');
    }
    return media;
  }
}
