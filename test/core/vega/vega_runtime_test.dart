/// Vega modules run as they do in vega-app: CommonJS, called with a
/// providerContext whose axios, kvStore, getBaseUrl and providerGlobal
/// behave as the published providers expect, the state they keep carried
/// from one call to the next.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/vega/vega_runtime.dart';

void main() {
  group('a result', () {
    const before = VegaProviderState(
      state: {'token': 'old'},
      kv: {'k': 1},
      cookies: {
        'site': {'a': '1'},
      },
    );

    test('carries its value and the state it reports', () {
      final result = VegaRuntime.parseResult(
        jsonEncode({
          'result': [1, 2],
          'state': {'token': 'new'},
          'kv': {'k': 2},
        }),
        previous: before,
      );
      expect(result.value, [1, 2]);
      expect(result.error, isNull);
      expect(result.state.state, {'token': 'new'});
      expect(result.state.kv, {'k': 2});
      expect(result.state.cookies, before.cookies, reason: 'none reported');
    });

    test('that failed still keeps the state it reports', () {
      final result = VegaRuntime.parseResult(
        jsonEncode({
          'error': 'Request failed with status code 403',
          'cookies': {
            'site': {'cf': 'x'},
          },
        }),
        previous: before,
      );
      expect(() => result.valueOrThrow, throwsA(isA<VegaRuntimeException>()));
      expect(result.state.cookies, {
        'site': {'cf': 'x'},
      });
      expect(result.state.state, before.state);
    });

    test('that cannot be read keeps the state as it was', () {
      final result = VegaRuntime.parseResult('not json', previous: before);
      expect(result.error, isNotNull);
      expect(result.state, same(before));
    });

    test('that would keep too much keeps nothing new', () {
      final result = VegaRuntime.parseResult(
        jsonEncode({
          'result': true,
          'kv': {'big': 'x' * (VegaProviderState.maxBytes + 1)},
        }),
        previous: before,
      );
      expect(result.value, isTrue);
      expect(result.state, same(before));
    });

    test('state survives being saved and read back', () {
      final back = VegaProviderState.fromJson(
        jsonDecode(jsonEncode(before.toJson())),
      );
      expect(back.state, before.state);
      expect(back.kv, before.kv);
      expect(back.cookies, before.cookies);
      expect(VegaProviderState.fromJson('junk').state, isEmpty);
    });
  });

  // The engine's QuickJS is native; CI builds it for the host tests.
  final engine = Platform.environment['LIBQUICKJSC_TEST_PATH'];
  group(
    'a module',
    () {
      late VegaRuntime runtime;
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
              response.write(jsonEncode({
                'q': request.uri.queryParameters['q'],
                'ua': request.headers.value('user-agent') ?? '',
              }));
            case '/page':
              response.headers.contentType = ContentType.html;
              response.write(
                '<div class="post"><a href="/one">One</a><img src="1.jpg"></div>'
                '<div class="post"><a href="/two">Two</a><img src="2.jpg"></div>',
              );
            case '/echo':
              response.write(await utf8.decoder.bind(request).join());
            case '/form':
              final type = request.headers.contentType;
              final body = await utf8.decoder.bind(request).join();
              response.write('${type?.mimeType}|${type?.parameters['boundary'] != null}|$body');
            case final hop when hop.startsWith('/hop/'):
              // A mirror that hops across domains: `/hop/<n>` redirects n
              // more times, then lands on the page.
              final left = int.parse(hop.substring(5));
              response
                ..statusCode = 301
                ..headers.set('location', left > 1 ? '/hop/${left - 1}' : '/page');
            default:
              response.statusCode = 404;
              response.write('gone');
          }
          await response.close();
        });
        runtime = VegaRuntime();
      });

      tearDownAll(() async {
        runtime.dispose();
        await server.close(force: true);
      });

      Future<VegaRunResult> call(
        String code,
        String exportName, {
        Map<String, dynamic> args = const {},
        VegaProviderState state = const VegaProviderState(),
      }) => runtime.run(
        code: code,
        providerId: 'vega:test/p',
        source: 'test',
        exportName: exportName,
        args: args,
        state: state,
        baseUrls: {
          'p': {'name': 'P', 'url': site},
        },
      );

      test('reads its site through axios and cheerio', () async {
        const posts = '''
          exports.getPosts = async function ({ filter, page, providerValue, providerContext }) {
            const { axios, cheerio, getBaseUrl } = providerContext;
            const base = await getBaseUrl(providerValue);
            const res = await axios.get(base + filter);
            const \$ = cheerio.load(res.data);
            return \$('.post').map((i, el) => ({
              title: \$(el).find('a').text(),
              link: \$(el).find('a').attr('href'),
              image: \$(el).find('img').attr('src'),
            })).get();
          };
        ''';
        final result = await call(
          posts,
          'getPosts',
          args: {'filter': '/page', 'page': 1, 'providerValue': 'p'},
        );
        expect(result.error, isNull);
        expect(result.value, [
          {'title': 'One', 'link': '/one', 'image': '1.jpg'},
          {'title': 'Two', 'link': '/two', 'image': '2.jpg'},
        ]);
      });

      test('gets axios params, JSON bodies and axios-shaped errors', () async {
        const code = '''
          module.exports = {
            getSearchPosts: async ({ searchQuery, providerContext }) => {
              const { axios, getBaseUrl } = providerContext;
              const base = await getBaseUrl('p');
              const json = await axios.get(base + '/search', { params: { q: searchQuery } });
              const echo = await axios.post(base + '/echo', { a: 1 });
              let status = 0;
              try { await axios.get(base + '/missing'); }
              catch (e) { status = e.response && e.response.status; }
              const kept = await axios.get(base + '/missing', { validateStatus: () => true });
              return [{ title: json.data.q, link: JSON.stringify(echo.data), image: String(status) + kept.status }];
            },
          };
        ''';
        final result = await call(
          code,
          'getSearchPosts',
          args: {'searchQuery': 'dark knight'},
        );
        expect(result.error, isNull);
        final post = (result.value! as List).single as Map;
        expect(post['title'], 'dark knight');
        expect(jsonDecode(post['link'] as String), {'a': 1});
        expect(post['image'], '404404');
      });

      test('runs extractor code as the shared extractors write it', () async {
        // hubcloud's extractor walks selections with for...of, calls axios as
        // a function, and its hosts redirect through several mirrors.
        const code = '''
          exports.getStream = async ({ link, providerContext }) => {
            const { axios, cheerio } = providerContext;
            const res = await axios(link, { maxRedirects: 5 });
            const \$ = cheerio.load(res.data);
            const hrefs = [];
            for (const el of \$('.post a')) hrefs.push(\$(el).attr('href'));
            const images = [...\$('img')].map((el) => \$(el).attr('src'));
            const titles = \$('a').map((i, el) => \$(el).text());
            const form = new FormData();
            form.append('token', 'a,b');
            const posted = await axios.post(link.replace(/hop.*/, 'form'), form);
            return [
              { server: hrefs.join(' '), link: images.join(' '), type: titles[1] },
              { server: 'form', link: posted.data, type: 'text' },
            ];
          };
        ''';
        final result = await call(
          code,
          'getStream',
          args: {'link': '$site/hop/7'},
        );
        expect(result.error, isNull);
        final streams = (result.value! as List).cast<Map<String, dynamic>>();
        expect(streams.first, {
          'server': '/one /two',
          'link': '1.jpg 2.jpg',
          'type': 'Two',
        });
        final posted = streams.last['link'] as String;
        expect(posted, startsWith('multipart/form-data|true|'));
        expect(posted, contains('name="token"\r\n\r\na,b\r\n'));
      });

      test('keeps providerGlobal and kvStore from one call to the next', () async {
        const code = '''
          exports.getMeta = async ({ link, providerContext }) => {
            const { kvStore } = providerContext;
            const seen = (await kvStore.get('seen')) || 0;
            await kvStore.set('seen', seen + 1);
            providerGlobal.last = link;
            return { title: String(seen), previous: providerGlobal.before || '' };
          };
        ''';
        final first = await call(code, 'getMeta', args: {'link': 'a'});
        expect(first.value, {'title': '0', 'previous': ''});
        final second = await call(
          code,
          'getMeta',
          args: {'link': 'b'},
          state: VegaProviderState(
            state: {...first.state.state, 'before': first.state.state['last']},
            kv: first.state.kv,
          ),
        );
        expect(second.value, {'title': '1', 'previous': 'a'});
        expect(second.state.kv, {'seen': 2});
        expect(second.state.state['last'], 'b');
      });

      test('a provider that throws reports its message', () async {
        final result = await call(
          'exports.getStream = async () => { throw new Error("no servers"); };',
          'getStream',
        );
        expect(result.error, contains('no servers'));
      });

      test('a missing export is named', () async {
        final result = await call('exports.other = 1;', 'getStream');
        expect(result.error, contains('getStream'));
      });
    },
    skip: engine == null || !File(engine).existsSync()
        ? 'needs the QuickJS engine (LIBQUICKJSC_TEST_PATH)'
        : false,
  );
}
