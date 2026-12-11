/// Seanime payloads run as they do in Seanime: a top-level `class Provider`,
/// TypeScript turned into JavaScript once, and the globals extensions use —
/// `fetch` with synchronous `text()`, `LoadDoc`, `$getUserPreference`,
/// `$store` — on the app's engine.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/nuvio/data/nuvio_isolate_pool.dart';
import 'package:skystream/core/seanime/seanime_runtime.dart';

void main() {
  group('a result', () {
    const before = SeanimeExtensionState(
      store: {'base': 'old'},
      matches: {'1|sub': 'a'},
      cookies: {
        'site': {'a': '1'},
      },
    );

    test('carries its value and the store and cookies it reports', () {
      final result = SeanimeRuntime.parseResult(
        jsonEncode({
          'result': [1],
          'store': {'base': 'new'},
          'cookies': {
            'site': {'cf': 'x'},
          },
        }),
        previous: before,
      );
      expect(result.value, [1]);
      expect(result.state.store, {'base': 'new'});
      expect(result.state.cookies, {
        'site': {'cf': 'x'},
      });
      expect(result.state.matches, before.matches);
    });

    test('that failed still keeps what it reports', () {
      final result = SeanimeRuntime.parseResult(
        jsonEncode({
          'error': 'No match',
          'store': {'base': 'kept'},
        }),
        previous: before,
      );
      expect(() => result.valueOrThrow, throwsA(isA<SeanimeRuntimeException>()));
      expect(result.state.store, {'base': 'kept'});
    });

    test('that cannot be read keeps the state as it was', () {
      final result = SeanimeRuntime.parseResult('nope', previous: before);
      expect(result.error, isNotNull);
      expect(result.state, same(before));
    });

    test('matches are bounded, the newest kept', () {
      var state = const SeanimeExtensionState();
      for (var i = 0; i < SeanimeExtensionState.maxMatches + 5; i++) {
        state = state.withMatches({'$i|sub': '$i'});
      }
      expect(state.matches.length, SeanimeExtensionState.maxMatches);
      expect(state.matches.containsKey('0|sub'), isFalse);
      expect(state.matches['${SeanimeExtensionState.maxMatches + 4}|sub'], isNotNull);
      final back = SeanimeExtensionState.fromJson(
        jsonDecode(jsonEncode(state.toJson())),
      );
      expect(back.matches, state.matches);
    });

    test('placeholders take the settings, as Seanime fills them', () {
      expect(
        SeanimeRuntime.withPreferences('const u = "{{base}}/x";', {
          'base': 'https://a.example',
        }),
        'const u = "https://a.example/x";',
      );
    });
  });

  final engine = Platform.environment['LIBQUICKJSC_TEST_PATH'];
  group(
    'a payload',
    () {
      late SeanimeRuntime runtime;
      late HttpServer server;
      late String site;

      setUpAll(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        site = 'http://127.0.0.1:${server.port}';
        server.listen((request) async {
          final response = request.response;
          switch (request.uri.path) {
            case '/search':
              response.headers.contentType = ContentType.json;
              response.headers.add('set-cookie', 'session=abc; Path=/');
              response.headers.add('set-cookie', 'theme=dark; Path=/');
              response.write(jsonEncode([
                {'id': 'wrong', 'title': 'Something Else Entirely'},
                {'id': 'frieren', 'title': 'Sousou no Frieren'},
              ]));
            case '/page':
              response.headers.contentType = ContentType.html;
              response.write(
                '<ul><li class="ep" data-num="1"><a href="/e/1">One</a></li>'
                '<li class="ep" data-num="2"><a href="/e/2">Two</a></li></ul>',
              );
            case '/echo':
              response.headers.contentType = ContentType.json;
              response.write(jsonEncode({
                'type': request.headers.contentType?.mimeType,
                'body': await utf8.decoder.bind(request).join(),
              }));
            case '/headers':
              response.headers.contentType = ContentType.json;
              response.write(jsonEncode({'x': request.headers.value('x-test')}));
            case '/moved':
              response.statusCode = HttpStatus.found;
              response.headers.set('location', '/search');
            case '/blocked':
              response.statusCode = HttpStatus.forbidden;
              response.headers.contentType = ContentType.html;
              response.write('<title>Just a moment...</title>');
            case '/htmlpage':
              response.headers.contentType = ContentType.html;
              response.write('<html><body>Redirecting</body></html>');
            case '/slow':
              await Future<void>.delayed(const Duration(seconds: 4));
              response.write('late');
            default:
              response.statusCode = 404;
          }
          await response.close();
        });
        runtime = SeanimeRuntime(
          stripper: () => File('assets/seanime/typescript.js').readAsString(),
        );
      });

      tearDownAll(() async {
        runtime.dispose();
        await server.close(force: true);
      });

      Future<SeanimeRunResult> call(
        String code,
        String method, [
        List<Object?> args = const [],
        SeanimeExtensionState state = const SeanimeExtensionState(),
        Map<String, String> prefs = const {},
      ]) => runtime.run(
        code: code,
        extensionId: 'test',
        op: 'call',
        args: {'method': method, 'args': args},
        prefs: prefs,
        state: state,
        timeout: const Duration(seconds: 20),
      );

      test('in TypeScript runs once its types are taken out', () async {
        final js = await runtime.stripTypes('''
interface Item { id: string }
type Pair = [string, number]
class Provider {
  base: string = "$site"
  private seen = new Map<string, Item>()
  getSettings(): Settings { return { episodeServers: ["A"], supportsDub: false } }
  async hello(name: string): Promise<string> {
    const p = <Pair>["x", 1]
    return `hi \${name as string} \${p[1]} \${this.base.length > 0}`
  }
}
''');
        expect(js, isNot(contains('interface')));
        final result = await call(js, 'hello', ['you']);
        expect(result.error, isNull);
        expect(result.value, 'hi you 1 true');
      });

      test('fetch answers as Seanime: text() and json() at once', () async {
        final result = await call('''
class Provider {
  async run() {
    const res = await fetch("$site/search");
    const list = res.json();
    const sent = (await fetch("$site/echo", { method: "POST", body: { a: 1 } })).json();
    return {
      status: res.status, ok: res.ok, count: list.length,
      textIsString: typeof res.text() === "string",
      type: res.headers["Content-Type"], viaGet: res.headers.get("content-type"),
      cookie: res.cookies.session, theme: res.cookies.theme,
      allCookies: res.headers.get("set-cookie"), sent: sent
    };
  }
}''', 'run');
        expect(result.error, isNull);
        final value = result.value! as Map;
        expect(value['status'], 200);
        expect(value['ok'], isTrue);
        expect(value['count'], 2);
        expect(value['textIsString'], isTrue);
        expect('${value['type']}', contains('application/json'));
        expect('${value['viaGet']}', contains('application/json'));
        expect(value['cookie'], 'abc');
        expect(value['theme'], 'dark');
        expect('${value['allCookies']}', allOf(contains('session=abc'), contains('theme=dark')));
        expect(value['sent'], {'type': 'application/json', 'body': '{"a":1}'});
      });

      test('a request that gets no answer rejects', () async {
        final result = await call('''
class Provider {
  async run() {
    try { await fetch("http://127.0.0.1:1/x"); return "answered"; }
    catch (e) { return "rejected"; }
  }
}''', 'run');
        expect(result.value, 'rejected');
      });

      test('an extension tripping over a refusal is told by the refusal', () async {
        final code = '''
class Provider {
  async run(path) { return (await fetch("$site" + path)).json().data.map(function (x) { return x; }); }
}''';
        final blocked = await call(code, 'run', ['/blocked']);
        expect(blocked.error, startsWith('The site answered HTTP 403 with a bot check ('));
        final page = await call(code, 'run', ['/htmlpage']);
        expect(page.error, startsWith('The site answered a web page where data was expected ('));
        // An extension's own error is its own.
        final own = await call('''
class Provider { async run() { await fetch("$site/blocked"); throw new Error("Nothing here"); } }''', 'run');
        expect(own.error, 'Nothing here');
      });

      test("ChromeDP drives the app's hidden pages, step by step", () async {
        final steps = <Map<dynamic, dynamic>>[];
        final driven = SeanimeRuntime(
          pool: NuvioIsolatePool(
            size: 1,
            broker: (call) async {
              if (call['op'] != 'browser') return const {};
              final step = call['step'] as Map;
              steps.add(step);
              return switch (step['action']) {
                'open' => {'value': 'b0'},
                'evaluate' => {'value': {'status': 'ok', 'url': 'https://cdn.example/a.m3u8'}},
                'waitFor' => {'value': true},
                _ => {'value': null},
              };
            },
          ),
        );
        addTearDown(driven.dispose);
        final result = await driven.run(
          code: """
class Provider {
  async run() {
    if (typeof ChromeDP === 'undefined') return 'none';
    const browser = await ChromeDP.newBrowser({ headless: true, timeout: 55 });
    try {
      await browser.navigate('https://anime.example/watch/1');
      await browser.waitVisible('#player');
      const state = await browser.evaluate('window.__state');
      return state.status + ' ' + state.url;
    } finally {
      await browser.close();
    }
  }
}""",
          extensionId: 'test',
          op: 'call',
          args: {'method': 'run'},
          timeout: const Duration(seconds: 20),
        );
        expect(result.error, isNull);
        expect(result.value, 'ok https://cdn.example/a.m3u8');
        expect(steps.map((s) => s['action']), ['open', 'navigate', 'waitFor', 'evaluate', 'close']);
        expect(steps.first['timeoutMs'], 55000);
        expect(steps[1], containsPair('url', 'https://anime.example/watch/1'));
        expect(steps[1], containsPair('browser', 'b0'));
        expect(steps[3]['script'], '(function () { return (window.__state); })()');
      });

      test("the Seanime server's proxy is skipped, its headers kept", () async {
        final result = await call('''
class Provider {
  async run() {
    const target = encodeURIComponent("$site/headers");
    const headers = encodeURIComponent(JSON.stringify({ "x-test": "kept" }));
    const res = await fetch("http://127.0.0.1:43211/api/v1/proxy?url=" + target + "&headers=" + headers);
    return res.json().x;
  }
}''', 'run');
        expect(result.error, isNull);
        expect(result.value, 'kept');
      });

      test("fetch's redirect and timeout options hold", () async {
        final result = await call('''
class Provider {
  async run() {
    const out = {};
    try { await fetch("$site/moved", { redirect: "error" }); out.redirect = "followed"; }
    catch (e) { out.redirect = "rejected"; }
    out.follow = (await fetch("$site/moved")).status;
    try { await fetch("$site/slow", { timeout: 1 }); out.timeout = "answered"; }
    catch (e) { out.timeout = "rejected"; }
    return out;
  }
}''', 'run');
        expect(result.error, isNull);
        expect(result.value, {'redirect': 'rejected', 'follow': 200, 'timeout': 'rejected'});
      });

      test("LoadDoc reads pages with goquery's selections", () async {
        final result = await call('''
class Provider {
  async run() {
    const \$ = LoadDoc((await fetch("$site/page")).text());
    const eps = \$("li.ep");
    const nums = eps.map((i, el) => Number(el.data("num")));
    const links = [];
    eps.each((i, el) => links.push(el.find("a").attr("href")));
    return {
      length: eps.length(), nums: nums, links: links,
      first: eps.first().text(), last: eps.eq(1).find("a").text(),
      filtered: eps.filter((i, el) => el.attr("data-num") === "2").length(),
      missing: \$("li.none").attr("href") === undefined,
      attrs: eps.first().attrs()
    };
  }
}''', 'run');
        expect(result.error, isNull);
        final value = result.value! as Map;
        expect(value['length'], 2);
        expect(value['nums'], [1, 2]);
        expect(value['links'], ['/e/1', '/e/2']);
        expect(value['first'], 'One');
        expect(value['last'], 'Two');
        expect(value['filtered'], 1);
        expect(value['missing'], isTrue);
        expect(value['attrs'], {'class': 'ep', 'data-num': '1'});
      });

      test('settings and the store hold', () async {
        const code = '''
class Provider {
  run() {
    const before = \$store.get("count") || 0;
    \$store.set("count", before + 1);
    return { pref: \$getUserPreference("lang"), filled: "{{lang}}", before: before };
  }
}''';
        final first = await call(code, 'run', const [], const SeanimeExtensionState(), {
          'lang': 'en',
        });
        expect(first.value, {'pref': 'en', 'filled': 'en', 'before': 0});
        final second = await call(code, 'run', const [], first.state, {'lang': 'en'});
        expect((second.value! as Map)['before'], 1);
        expect(second.state.store['count'], 2);
      });

      test("an episode's sources: matched, listed, every server asked", () async {
        final result = await runtime.run(
          code: '''
class Provider {
  getSettings() { return { episodeServers: ["A", "B", "Broken"], supportsDub: false } }
  async search(opts) {
    globalThis.searched = (globalThis.searched || 0) + 1;
    return (await fetch("$site/search")).json();
  }
  async findEpisodes(id) {
    return [1, 2, 3].map(n => ({ id: id + "-" + n, number: n, url: "u" + n }));
  }
  async findEpisodeServer(ep, server) {
    if (server === "Broken") throw new Error("down");
    return {
      server: server, headers: { Referer: "https://site.example/" },
      videoSources: [{ url: "https://cdn.example/" + ep.id + "/" + server + ".m3u8", type: "m3u8", quality: "auto", subtitles: [] }]
    };
  }
}''',
          extensionId: 'test',
          op: 'streams',
          args: {
            'media': {
              'id': 154587,
              'romajiTitle': 'Sousou no Frieren',
              'englishTitle': "Frieren: Beyond Journey's End",
              'synonyms': <String>[],
              'episodeCount': 28,
              'isAdult': false,
            },
            'episode': 2,
            'dub': false,
          },
          timeout: const Duration(seconds: 20),
        );
        expect(result.error, isNull);
        final value = result.value! as Map;
        expect(value['matches'], {'154587|sub': 'frieren'});
        final sources = value['sources'] as List;
        expect(sources.map((s) => (s as Map)['server']), unorderedEquals(['A', 'B']));
        expect(
          ((sources.first as Map)['videoSources'] as List).first['url'],
          contains('frieren-2/'),
        );
        expect(value['errors'], ['Broken: down']);
      });

      test("a torrent search: the episode's torrents, best seeded first", () async {
        final result = await runtime.run(
          code: '''
class Provider {
  getSettings() { return { canSmartSearch: false, supportsAdult: false, type: "main" } }
  async search(opts) {
    return [
      { name: "[Group] Show - 02 [1080p].mkv", seeders: 5, infoHash: "aaa", link: "l" },
      { name: "[Group] Show - 03 [1080p].mkv", seeders: 50, infoHash: "bbb", link: "l" },
      { name: "[Other] Show - 02 [720p].mkv", seeders: 40, magnetLink: "magnet:?xt=urn:btih:ccc", link: "l" },
      { name: "[Batch] Show (01-12)", seeders: 99, isBatch: true, infoHash: "ddd", link: "l" },
      { name: "[Group] Show - 02 [480p].mkv", seeders: 1, link: "l" }
    ];
  }
  async getTorrentMagnetLink(t) { return "magnet:?xt=urn:btih:eee"; }
}''',
          extensionId: 'test',
          op: 'torrents',
          args: {
            'media': {'id': 1, 'romajiTitle': 'Show', 'episodeCount': 12, 'synonyms': <String>[]},
            'episode': 2,
          },
          timeout: const Duration(seconds: 20),
        );
        expect(result.error, isNull);
        final names = [for (final t in result.value! as List) (t as Map)['name']];
        expect(names, [
          '[Other] Show - 02 [720p].mkv',
          '[Group] Show - 02 [1080p].mkv',
          '[Group] Show - 02 [480p].mkv',
          '[Batch] Show (01-12)',
        ]);
        final magnets = [for (final t in result.value! as List) (t as Map)['magnet']];
        expect(magnets[1], startsWith('magnet:?xt=urn:btih:aaa'));
        expect(magnets[2], 'magnet:?xt=urn:btih:eee');
      });

      test("another season's releases are left out of this season's episode", () async {
        final result = await runtime.run(
          code: """
class Provider {
  getSettings() { return { canSmartSearch: false } }
  async search(opts) {
    globalThis.asked = (globalThis.asked || []).concat([opts.query]);
    if (opts.query.endsWith(" 01")) return [
      { name: "[SubsPlease] Sousou no Frieren S2 - 01 (1080p).mkv", seeders: 900, infoHash: "s2" },
      { name: "Sousou.no.Frieren.S02E01.1080p.WEB", seeders: 800, infoHash: "s2b" }
    ];
    return [
      { name: "[SubsPlease] Sousou no Frieren - 01 (1080p).mkv", seeders: 10, infoHash: "s1" },
      { name: "[SubsPlease] Sousou no Frieren S2 - 01 (720p).mkv", seeders: 700, infoHash: "s2c" }
    ];
  }
}""",
          extensionId: 'test',
          op: 'torrents',
          args: {
            'media': {'id': 1, 'romajiTitle': 'Sousou no Frieren', 'episodeCount': 28, 'synonyms': <String>[]},
            'episode': 1,
          },
          timeout: const Duration(seconds: 20),
        );
        expect(result.error, isNull);
        expect(
          [for (final t in result.value! as List) (t as Map)['name']],
          ['[SubsPlease] Sousou no Frieren - 01 (1080p).mkv'],
        );
      });

      test("a sequel's own season is the one kept", () async {
        final result = await runtime.run(
          code: """
class Provider {
  getSettings() { return { canSmartSearch: false } }
  async search(opts) {
    return [
      { name: "[Erai-raws] Jujutsu Kaisen 2nd Season - 03 [1080p]", seeders: 5, infoHash: "a" },
      { name: "Jujutsu Kaisen S02E03 1080p", seeders: 4, infoHash: "b" },
      { name: "Jujutsu Kaisen S01E03 1080p", seeders: 90, infoHash: "c" },
      { name: "[Old] Jujutsu Kaisen S3 (Batch)", seeders: 99, isBatch: true, infoHash: "d" },
      { name: "Jujutsu Kaisen - 03 [1080p]", seeders: 1, downloadUrl: "https://t.example/dl.php?id=3" },
      { name: "Jujutsu Kaisen - 03 [720p]", seeders: 0, downloadUrl: "https://t.example/3.torrent" }
    ];
  }
}""",
          extensionId: 'test',
          op: 'torrents',
          args: {
            'media': {'id': 2, 'romajiTitle': 'Jujutsu Kaisen 2nd Season', 'episodeCount': 23, 'synonyms': <String>[]},
            'episode': 3,
          },
          timeout: const Duration(seconds: 20),
        );
        expect(result.error, isNull);
        final picked = [for (final t in result.value! as List) t as Map];
        expect(picked.map((t) => t['name']), [
          '[Erai-raws] Jujutsu Kaisen 2nd Season - 03 [1080p]',
          'Jujutsu Kaisen S02E03 1080p',
          'Jujutsu Kaisen - 03 [720p]',
        ]);
        expect(picked.last['magnet'], 'https://t.example/3.torrent');
      });

      test("a title the site doesn't know by its full name is found by its short one", () async {
        final result = await runtime.run(
          code: """
class Provider {
  getSettings() { return { episodeServers: ["A"], supportsDub: false } }
  async search(opts) {
    globalThis.asked = (globalThis.asked || []).concat([opts.query]);
    return opts.query === "Frieren" ? [{ id: "frieren-s1", title: "Frieren: Saison 1" }] : [];
  }
  async findEpisodes(id) { return [{ id: id + "-movie", number: 0, url: "u" }]; }
  async findEpisodeServer(ep, server) {
    return { server: server, headers: {}, videoSources: [{ url: "https://cdn.example/" + ep.id + ".m3u8", type: "m3u8", quality: "auto", subtitles: [] }] };
  }
}""",
          extensionId: 'test',
          op: 'streams',
          args: {
            'media': {
              'id': 154587,
              'romajiTitle': 'Sousou no Frieren',
              'englishTitle': "Frieren: Beyond Journey's End",
              'synonyms': <String>['葬送のフリーレン'],
              'episodeCount': 1,
              'format': 'MOVIE',
            },
            'episode': 1,
            'dub': false,
          },
          timeout: const Duration(seconds: 20),
        );
        expect(result.error, isNull);
        final value = result.value! as Map;
        expect(value['matches'], {'154587|sub': 'frieren-s1'});
        final sources = value['sources'] as List;
        expect(
          ((sources.single as Map)['videoSources'] as List).single['url'],
          'https://cdn.example/frieren-s1-movie.m3u8',
        );
      });

      test("a site that doesn't have the title is not answered with another", () async {
        Future<SeanimeRunResult> episodes(List<Map<String, String>> found) => runtime.run(
          code: """
class Provider {
  getSettings() { return { episodeServers: [], supportsDub: false } }
  async search(opts) { return ${jsonEncode(found)}; }
  async findEpisodes(id) { return [{ id: id, number: 1, url: "u" }]; }
}""",
          extensionId: 'test',
          op: 'episodes',
          args: {
            'media': {
              'id': 21,
              'romajiTitle': 'ONE PIECE',
              'englishTitle': 'ONE PIECE',
              'synonyms': <String>['ワンピース', 'OP'],
              'episodeCount': -1,
            },
            'dub': false,
          },
          timeout: const Duration(seconds: 20),
        );
        final junk = await episodes([
          {'id': 'defense-fully-open', 'title': 'Defense fully open'},
          {'id': 'qi', 'title': 'Stop at the level of Refining Qi'},
        ]);
        expect(junk.error, 'No match for ONE PIECE');
        final real = await episodes([
          {'id': 'defense-fully-open', 'title': 'Defense fully open'},
          {'id': 'op', 'title': 'One Piece (TV)'},
        ]);
        expect((real.value! as Map)['matches'], {'21|sub': 'op'});
        // A site in another script can't be judged, and is taken at its word.
        final cyrillic = await episodes([
          {'id': 'van-pis', 'title': 'Ван-Пис'},
        ]);
        expect((cyrillic.value! as Map)['matches'], {'21|sub': 'van-pis'});
        // One in a script the media has names in is judged by those.
        final japanese = await episodes([
          {'id': 'other', 'title': '【人妻に電マし続けて】'},
          {'id': 'wanpisu', 'title': 'ワンピース 第1話'},
        ]);
        expect((japanese.value! as Map)['matches'], {'21|sub': 'wanpisu'});
        final unrelated = await episodes([
          {'id': 'other', 'title': '【人妻に電マし続けて】'},
        ]);
        expect(unrelated.error, 'No match for ONE PIECE');
      });

      test("a spin-off is not the series, and a long series' share holds its episode", () async {
        Future<SeanimeRunResult> streams(List<Map<String, String>> found, int episode, {Map<String, String>? matches}) => runtime.run(
          code: """
class Provider {
  getSettings() { return { episodeServers: ["A"], supportsDub: false } }
  async search(opts) { return ${jsonEncode(found)}; }
  async findEpisodes(id) {
    var from = id.indexOf("#") > 0 ? +id.split("#")[1] : 1;
    var out = [];
    for (var n = from; n < from + 3; n++) out.push({ id: id + "@" + n, number: n, url: "u" });
    return out;
  }
  async findEpisodeServer(ep, server) {
    return { server: server, headers: {}, videoSources: [{ url: "https://cdn.example/" + ep.id, type: "mp4", quality: "720p", subtitles: [] }] };
  }
}""",
          extensionId: 'test',
          op: 'streams',
          args: {
            'media': {
              'id': 21,
              'romajiTitle': 'ONE PIECE',
              'englishTitle': 'ONE PIECE',
              'synonyms': <String>['ワンピース', 'OP'],
              'episodeCount': -1,
            },
            'episode': episode,
            'dub': false,
          },
          state: SeanimeExtensionState(matches: matches ?? const {}),
          timeout: const Duration(seconds: 20),
        );
        String played(SeanimeRunResult r) =>
            ((((r.value! as Map)['sources'] as List).single as Map)['videoSources'] as List).single['url'] as String;

        final spinOffs = await streams([
          {'id': 'heroines', 'title': 'One Piece: Heroines'},
          {'id': 'live', 'title': 'One Piece Live Action 2nd Season'},
          {'id': 'films', 'title': 'One Piece: Films'},
        ], 1);
        expect(((spinOffs.value! as Map)['errors'] as List).single, 'No match for ONE PIECE');

        final sagas = [
          {'id': 'saga1', 'title': 'One Piece: Saga 1 East Blue [Episode 1 à 61]'},
          {'id': 'saga2#62', 'title': 'One Piece: Saga 2 Alabasta [Episode 62 à 143]'},
          {'id': 'films', 'title': 'One Piece: Films'},
          {'id': 'saga12', 'title': 'One Piece: Saga 12 Elbaf [Episode 1156 à ...]'},
          {'id': 'kai', 'title': 'One Piece: Kai - Saga 1 (East Blue)'},
        ];
        final second = await streams(sagas, 63);
        expect(second.error, isNull);
        expect(played(second), 'https://cdn.example/saga2#62@63');
        final saved = ((second.value! as Map)['matches'] as Map)['21|sub'] as String;
        // The newest share counts from its own first episode.
        final latest = await streams(sagas, 1157, matches: {'21|sub': saved});
        expect(played(latest), 'https://cdn.example/saga12@2');
        // A site with the whole series too: that, not a share.
        final whole = await streams([...sagas, {'id': 'all', 'title': 'One Piece (VOSTFR)'}], 2);
        expect(played(whole), 'https://cdn.example/all@2');
      });
    },
    skip: engine == null || engine.isEmpty
        ? 'needs the QuickJS engine (LIBQUICKJSC_TEST_PATH)'
        : false,
  );
}
