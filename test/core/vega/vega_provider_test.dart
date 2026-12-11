/// A Vega provider as the app shows it: Home rows from its catalog, search,
/// details whose seasons merge every quality's links, and streams carrying
/// what the player needs. The shapes are the published providers' own
/// (vega's and autoEmbed's), as they answered live.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/domain/entity/multimedia_item.dart';
import 'package:skystream/core/vega/vega_provider.dart';
import 'package:skystream/core/vega/vega_runtime.dart';
import 'package:skystream/core/vega/vega_source.dart';

void main() {
  const source = VegaSource(key: 'Zenda-Cross', url: 'https://example/repo');
  const entry = VegaManifestEntry(
    value: 'vega',
    displayName: 'VMovies',
    version: '2.52',
  );
  const installed = VegaInstalled(
    source: source,
    entry: entry,
    modules: {'catalog', 'posts', 'meta', 'stream', 'episodes'},
  );

  group('details', () {
    test('a movie is one entry with every quality\'s link', () {
      final info = {
        'title': 'Fall 2: Deadpoint',
        'synopsis': 'A climb.',
        'image': 'https://img/background',
        'poster': 'https://img/poster',
        'imdbId': 'tt31192372',
        'type': 'movie',
        'rating': '6.1',
        'tags': ['Thriller', ''],
        'cast': ['A', 'B'],
        'linkList': [
          {
            'title': 'Fall 2 720p',
            'quality': '720p',
            'directLinks': [
              {'title': 'Movie', 'link': 'https://drive/720', 'type': 'movie'},
            ],
          },
          {
            'title': 'Fall 2 1080p',
            'quality': '1080p',
            'directLinks': [
              {'title': 'Movie', 'link': 'https://drive/1080', 'type': 'movie'},
            ],
          },
        ],
      };
      final groups = [
        for (final group in info['linkList']! as List)
          VegaLinkGroup.fromJson(
            Map<String, dynamic>.from(group as Map),
            group['directLinks'] as List,
            type: 'movie',
          ),
      ];
      final item = VegaProvider.detailsToItem(
        info,
        groups,
        url: '/download-fall-2/',
        packageName: installed.id,
      );
      expect(item.title, 'Fall 2: Deadpoint');
      expect(item.contentType, MultimediaContentType.movie);
      expect(item.posterUrl, 'https://img/poster');
      expect(item.bannerUrl, 'https://img/background');
      expect(item.imdbId, 'tt31192372');
      expect(item.score, 6.1);
      expect(item.tags, ['Thriller']);
      expect(item.cast!.map((a) => a.name), ['A', 'B']);
      expect(item.provider, 'vega:Zenda-Cross/vega');
      expect(item.episodes, hasLength(1));
      final links = VegaProvider.decodeToken(item.episodes!.single.url);
      expect(links.map((l) => l.link), ['https://drive/720', 'https://drive/1080']);
      expect(links.map((l) => l.quality), ['720p', '1080p']);
      expect(links.every((l) => l.type == 'movie'), isTrue);
    });

    test('a series merges the qualities of a season episode by episode', () {
      // vega: one linkList entry per season and quality, episodes fetched.
      List<Map<String, dynamic>> episodes(String quality) => [
        for (var n = 1; n <= 3; n++)
          {
            'title': 'Episode $n',
            'link': 'https://drive/$quality/s1e$n',
            'description': 'Story $n',
            'image': 'https://img/e$n.jpg',
          },
      ];
      final groups = [
        VegaLinkGroup.fromJson(
          {'title': 'Season 1 • Hindi-Korean • 720p', 'quality': '720p', 'episodesLink': 'x'},
          episodes('720'),
          type: 'series',
        ),
        VegaLinkGroup.fromJson(
          {'title': 'Season 1 • Hindi-Korean • 1080p', 'quality': '1080p', 'episodesLink': 'y'},
          episodes('1080'),
          type: 'series',
        ),
        VegaLinkGroup.fromJson(
          {'title': 'Season 2 1080p', 'episodesLink': 'z'},
          [
            {'title': 'Episode 1', 'link': 'https://drive/s2e1'},
          ],
          type: 'series',
        ),
      ];
      final item = VegaProvider.detailsToItem(
        {'title': 'Nine to Six', 'type': 'series', 'image': 'https://img/b'},
        groups,
        url: '/nine-to-six/',
        packageName: installed.id,
      );
      expect(item.contentType, MultimediaContentType.series);
      expect(item.posterUrl, 'https://img/b', reason: 'no poster: the image');
      expect(
        item.episodes!.map((e) => 'S${e.season}E${e.episode}'),
        ['S1E1', 'S1E2', 'S1E3', 'S2E1'],
      );
      final first = item.episodes!.first;
      expect(first.name, 'Episode 1');
      expect(first.description, 'Story 1');
      expect(first.posterUrl, 'https://img/e1.jpg');
      final links = VegaProvider.decodeToken(first.url);
      expect(links.map((l) => l.link), [
        'https://drive/720/s1e1',
        'https://drive/1080/s1e1',
      ]);
      expect(links.map((l) => l.quality), ['720p', '1080p']);
      expect(links.every((l) => l.type == 'series'), isTrue);
      expect(item.seasonNames, isNull, reason: 'seasons named by number');
    });

    test('numbered episode titles keep their number; others their place', () {
      // autoEmbed: one entry per season with the episodes inline.
      final groups = [
        VegaLinkGroup.fromJson(
          {'title': 'Season 1'},
          [
            {'title': '1. Winter Is Coming', 'link': 'a'},
            {'title': '2. The Kingsroad', 'link': 'b'},
            {'title': 'Bonus', 'link': 'c'},
          ],
          type: 'series',
        ),
      ];
      final item = VegaProvider.detailsToItem(
        {'title': 'GoT', 'type': 'series'},
        groups,
        url: 'u',
        packageName: installed.id,
      );
      expect(item.episodes!.map((e) => e.episode), [1, 2, 3]);
      expect(item.episodes!.map((e) => e.name), [
        '1. Winter Is Coming',
        '2. The Kingsroad',
        'Bonus',
      ]);
    });

    test('groups without a season number become seasons named by title', () {
      final groups = [
        VegaLinkGroup.fromJson(
          {'title': 'Batch 480p'},
          [
            {'title': 'Episode 1', 'link': 'a'},
          ],
          type: 'series',
        ),
        VegaLinkGroup.fromJson(
          {'title': 'Batch 720p'},
          [
            {'title': 'Episode 1', 'link': 'b'},
          ],
          type: 'series',
        ),
        VegaLinkGroup.fromJson(
          {'title': 'Specials'},
          [
            {'title': 'Episode 1', 'link': 'c'},
          ],
          type: 'series',
        ),
      ];
      final item = VegaProvider.detailsToItem(
        {'title': 'X', 'type': 'series'},
        groups,
        url: 'u',
        packageName: installed.id,
      );
      expect(item.episodes!.map((e) => e.season), [1, 2]);
      expect(VegaProvider.decodeToken(item.episodes!.first.url), hasLength(2));
      expect(item.seasonNames!.map((s) => s.name), ['Batch', 'Specials']);
    });

    test('a title with no links says so instead of showing nothing', () {
      final item = VegaProvider.detailsToItem(
        {'title': 'Soon', 'type': 'movie'},
        const [],
        url: 'u',
        packageName: installed.id,
      );
      expect(item.episodes, isEmpty);
      expect(item.episodesError, isNotNull);
    });
  });

  group('streams', () {
    test('carry the skip timings and tags a provider sends (torrentio)', () {
      final [stream, plain] = VegaProvider.streamsFrom([
        {
          'server': 'YTS',
          'link': 'magnet:?xt=urn:btih:abc',
          'type': 'torrent',
          'quality': '1080',
          'tags': ['1080p', '👤 42', 'HEVC', '2.1 GB'],
          'skip': [
            {'title': 'Intro', 'from': 61.5, 'to': 151},
            {'title': 'Credits', 'from': '1300', 'to': '1390'},
            {'title': 'Broken', 'from': 10},
          ],
        },
        {
          'server': 'b',
          'link': 'https://x/v.mp4',
          'type': 'mp4',
          'quality': '720',
          'tag': '720p • LIVE',
        },
      ]);
      expect(stream.providerName, '1080p • 👤 42 • HEVC • 2.1 GB',
          reason: 'the quality is said once');
      expect(stream.skips!.map((s) => (s.title, s.start, s.end)), [
        ('Intro', 61.5, 151.0),
        ('Credits', 1300.0, 1390.0),
      ]);
      expect(plain.providerName, '720p • LIVE');
      expect(plain.skips, isNull);
      // Saved and read back with the stream.
      expect(StreamResult.fromJson(stream.toJson()).skips, hasLength(2));
    });

    test('an HLS master without a height is adaptive; a year is no height', () {
      final streams = VegaProvider.streamsFrom([
        {'server': 'a', 'link': 'https://x/master.m3u8', 'type': 'm3u8'},
        {'server': 'b', 'link': 'https://x/play.m3u8?t=1', 'type': ''},
        {'server': 'c', 'link': 'https://x/v.mp4', 'type': 'mp4', 'quality': 'Server 2024'},
        {'server': 'd', 'link': 'https://x/v2.mp4', 'type': 'mp4', 'quality': '480p HEVC'},
      ]);
      expect(streams.map((s) => s.quality), [0, 0, null, 480]);
    });

    test('carry server, quality, headers, subtitles and clear keys', () {
      final streams = VegaProvider.streamsFrom(
        [
          {
            'server': 'filepress',
            'link': 'https://cdn.site/v.mkv',
            'type': 'mkv',
            'headers': {'Referer': 'https://site/'},
            'subtitles': [
              {'title': 'English', 'language': 'en', 'type': 'text/vtt', 'uri': 'https://s/en.vtt'},
            ],
          },
          {
            'server': 'hls',
            'link': 'https://other/master.m3u8',
            'type': 'm3u8',
            'quality': '1080',
            'headers': {'cookie': 'own=1'},
            'drm': {
              'type': 'clearkey',
              'licenseServer': 'https://lic',
              'clearKeys': {'kid1': 'key1'},
            },
          },
          {'server': 'empty', 'link': ''},
          'junk',
        ],
        quality: '720p',
        cookies: {
          'cdn.site': {'cf_clearance': 'abc'},
          'other': {'jar': 'x'},
        },
      );
      expect(streams, hasLength(2));
      final first = streams.first;
      expect(first.source, 'filepress');
      expect(first.providerName, '720p');
      expect(first.quality, 720);
      expect(first.headers, {
        'Referer': 'https://site/',
        'Cookie': 'cf_clearance=abc',
      });
      expect(first.subtitles!.single.label, 'English');
      expect(first.subtitles!.single.lang, 'en');
      final second = streams.last;
      expect(second.providerName, '1080p');
      expect(second.quality, 1080);
      expect(
        second.headers,
        {'cookie': 'own=1'},
        reason: "the stream's own Cookie wins over the jar",
      );
      expect(second.drmKid, 'kid1');
      expect(second.drmKey, 'key1');
      expect(second.licenseUrl, 'https://lic');
    });

    test('a token that is not ours resolves nothing', () {
      expect(VegaProvider.decodeToken('https://plain'), isEmpty);
      expect(VegaProvider.decodeToken('${VegaProvider.tokenPrefix}{bad'), isEmpty);
      final token = VegaProvider.encodeToken(const [
        VegaLink(link: 'l', type: 'series', quality: '720p', label: 'S1'),
      ]);
      final back = VegaProvider.decodeToken(token).single;
      expect([back.link, back.type, back.quality, back.label], ['l', 'series', '720p', 'S1']);
    });
  });

  group('against a provider', () {
    late _FakeRuntime runtime;
    late _FakeHost host;
    late VegaProvider provider;

    setUp(() {
      runtime = _FakeRuntime();
      host = _FakeHost(runtime);
      provider = VegaProvider(installed: installed, host: host);
    });

    test('is listed as a Vega provider of its source', () {
      expect(provider.packageName, 'vega:Zenda-Cross/vega');
      expect(VegaProvider.isVegaId(provider.packageName), isTrue);
      expect(provider.name, 'VMovies');
      expect(provider.checkSource, provider.packageName);
      expect(provider.languages, isEmpty);
    });

    test('Home has a row per catalog entry, in the catalog\'s order', () async {
      runtime.answers = (call) => switch (call.exportName) {
        null => {
          'catalog': [
            {'title': 'New', 'filter': ''},
            {'title': 'Netflix', 'filter': 'netflix'},
            {'title': 'Broken', 'filter': 'broken'},
          ],
        },
        'getPosts' when call.args['filter'] == 'broken' => throw 'site down',
        'getPosts' => [
          {'title': 'A ${call.args['filter']}', 'link': '/a-${call.args['filter']}', 'image': 'i'},
          {'title': 'dup', 'link': '/a-${call.args['filter']}', 'image': 'i'},
          {'title': '', 'link': '/no-title'},
        ],
        _ => null,
      };
      final home = await provider.getHome();
      expect(home.keys, ['New', 'Netflix']);
      expect(home['Netflix']!.single.url, '/a-netflix');
      expect(home['Netflix']!.single.provider, provider.packageName);
      final posts = runtime.calls.where((c) => c.exportName == 'getPosts');
      expect(posts.first.args['providerValue'], 'vega');
      expect(posts.first.args['page'], 1);

      final next = await provider.getHomeSection('Netflix', 2);
      expect(next!.items.single.title, 'A netflix');
      expect(runtime.calls.last.args['page'], 2);
      expect(
        runtime.calls.where((c) => c.exportName == null),
        hasLength(1),
        reason: 'the catalog is read once',
      );
    });

    test('a Home with nothing in it is an error, not a blank screen', () async {
      runtime.answers = (call) => call.exportName == null
          ? {'catalog': [{'title': 'New', 'filter': ''}]}
          : throw 'blocked';
      await expectLater(provider.getHome(), throwsA(isA<VegaRuntimeException>()));
    });

    test('search asks the provider and survives its failure', () async {
      runtime.answers = (call) => [
        {'title': 'Found ${call.args['searchQuery']}', 'link': '/f', 'image': ''},
      ];
      final found = await provider.search('dark');
      expect(found.single.title, 'Found dark');
      expect(runtime.calls.single.exportName, 'getSearchPosts');
      runtime.answers = (_) => throw 'down';
      expect(await provider.search('dark'), isEmpty);
    });

    test('details fetch each season\'s episodes and streams every link', () async {
      runtime.answers = (call) => switch (call.exportName) {
        'getMeta' => {
          'title': 'Show',
          'type': 'series',
          'linkList': [
            {'title': 'Season 1 720p', 'quality': '720p', 'episodesLink': 'ep-720'},
            {'title': 'Season 1 1080p', 'quality': '1080p', 'episodesLink': 'ep-1080'},
          ],
        },
        'getEpisodes' => [
          {'title': 'Episode 1', 'link': '${call.args['url']}/1'},
        ],
        'getStream' when (call.args['link'] as String).startsWith('ep-720') =>
          throw 'dead link',
        'getStream' => [
          {'server': 'drive', 'link': 'https://cdn/${call.args['link']}.mkv'},
        ],
        _ => null,
      };
      final item = await provider.getDetails('/show/');
      expect(runtime.calls.first.args, {'link': '/show/', 'provider': 'vega'});
      final episode = item.episodes!.single;
      final streams = await provider.loadStreams(episode.url);
      expect(streams.single.url, 'https://cdn/ep-1080/1.mkv');
      expect(streams.single.providerName, '1080p');
      final streamCalls = runtime.calls.where((c) => c.exportName == 'getStream');
      expect(streamCalls.map((c) => c.args['type']).toSet(), {'series'});
      expect(streamCalls.every((c) => c.personWaiting), isTrue);
    });

    test('state a call reports is kept, even when the call failed', () async {
      runtime.answers = (_) => throw 'needs a retry';
      runtime.nextState = const VegaProviderState(
        cookies: {
          'site': {'session': '1'},
        },
      );
      await provider.search('x');
      expect(host.saved[provider.packageName]!.cookies['site'], {'session': '1'});
    });

    test('a missing module is reported by name', () async {
      final bare = VegaProvider(
        installed: const VegaInstalled(
          source: source,
          entry: entry,
          modules: {'catalog', 'posts', 'meta', 'stream'},
        ),
        host: host,
      );
      host.missing.add('stream');
      await expectLater(
        bare.loadStreams(VegaProvider.encodeToken(const [VegaLink(link: 'l', type: 'movie')])),
        throwsA(predicate((e) => '$e'.contains('stream'))),
      );
    });
  });
}

class _Call {
  _Call(this.exportName, this.args, this.personWaiting);
  final String? exportName;
  final Map<String, dynamic> args;
  final bool personWaiting;
}

class _FakeRuntime extends VegaRuntime {
  final List<_Call> calls = [];
  Object? Function(_Call call) answers = (_) => null;
  VegaProviderState? nextState;

  @override
  Future<VegaRunResult> run({
    required String code,
    required String providerId,
    required String source,
    String? exportName,
    List<String> resolve = const [],
    Map<String, dynamic> args = const {},
    VegaProviderState state = const VegaProviderState(),
    Map<String, dynamic> baseUrls = const {},
    Duration timeout = VegaRuntime.defaultTimeout,
    bool personWaiting = false,
  }) async {
    final call = _Call(exportName, args, personWaiting);
    calls.add(call);
    final after = nextState ?? state;
    try {
      return VegaRunResult(value: answers(call), state: after);
    } catch (error) {
      return VegaRunResult(state: after, error: '$error');
    }
  }
}

class _FakeHost implements VegaHost {
  _FakeHost(this.runtime);

  @override
  final VegaRuntime runtime;
  final Map<String, VegaProviderState> saved = {};
  final Set<String> missing = {};

  @override
  Future<String?> code(VegaInstalled installed, String module) async =>
      missing.contains(module) || !installed.modules.contains(module)
      ? null
      : '/* $module */';

  @override
  Future<VegaProviderState> stateOf(String providerId) async =>
      saved[providerId] ?? const VegaProviderState();

  @override
  void saveState(String providerId, VegaProviderState state) =>
      saved[providerId] = state;

  @override
  Future<Map<String, dynamic>> baseUrls(VegaSource source) async => const {};
}
