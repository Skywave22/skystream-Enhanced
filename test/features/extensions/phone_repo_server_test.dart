/// "Manage from phone": the page the TV serves its repository list on, and
/// the confirm-on-the-TV round trip (NuvioTV's flow).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/extensions/phone/phone_repo_server.dart';

class _Target implements PhoneRepoTarget {
  final repos = <PhoneRepo>[
    const PhoneRepo(url: 'https://a/repo.json', name: 'A'),
    const PhoneRepo(url: 'https://b/repo.json', name: 'B'),
  ];
  ({List<String> add, List<String> remove})? applied;

  @override
  String get title => 'Test';

  @override
  String get inputHint => 'Link';

  @override
  List<PhoneRepo> list() => [...repos];

  @override
  Future<List<String>> apply({required List<String> add, required List<String> remove}) async {
    applied = (add: add, remove: remove);
    repos
      ..removeWhere((r) => remove.contains(r.url))
      ..addAll([for (final url in add) PhoneRepo(url: url, name: url)]);
    return const [];
  }
}

void main() {
  test('a proposal is what it adds and removes, trimmed and once each', () {
    final diff = diffPhoneRepos(
      ['a', 'b', 'c'],
      [' a ', '', 'd', 'd', 'c', 'e'],
    );
    expect(diff.add, ['d', 'e']);
    expect(diff.remove, ['b']);
  });

  group('the server', () {
    late _Target target;
    late PhoneRepoServer server;
    late HttpClient client;

    setUp(() async {
      target = _Target();
      server = await PhoneRepoServer.start(
        target,
        address: '127.0.0.1',
        bindTo: InternetAddress.loopbackIPv4,
        port: 18090,
      );
      client = HttpClient();
    });

    tearDown(() async {
      client.close(force: true);
      await server.close();
    });

    Future<(int, Object?)> call(String method, String path, {Object? body, bool token = true}) async {
      final uri = Uri.parse('http://127.0.0.1:${server.port}$path').replace(
        queryParameters: token ? {'t': server.token} : null,
      );
      final request = await client.openUrl(method, uri);
      if (body != null) request.write(jsonEncode(body));
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      final type = response.headers.contentType?.mimeType;
      return (response.statusCode, type == 'application/json' ? jsonDecode(text) : text);
    }

    test('refuses anyone without the QR code token', () async {
      expect((await call('GET', '/api/repositories', token: false)).$1, HttpStatus.forbidden);
      expect((await call('GET', '/', token: false)).$1, HttpStatus.forbidden);
      expect(server.url, 'http://127.0.0.1:${server.port}/?t=${server.token}');
      expect(server.token, hasLength(32));
    });

    test('serves its page and the list', () async {
      final (status, page) = await call('GET', '/');
      expect(status, HttpStatus.ok);
      expect(page, contains('Test repositories'));
      final (_, list) = await call('GET', '/api/repositories');
      expect(list, [
        {'url': 'https://a/repo.json', 'name': 'A'},
        {'url': 'https://b/repo.json', 'name': 'B'},
      ]);
    });

    test('applies a change only once the TV confirms it', () async {
      final proposals = <PhoneRepoChange>[];
      final sub = server.proposals.listen(proposals.add);
      final (status, body) = await call(
        'POST',
        '/api/repositories',
        body: {
          'urls': ['https://a/repo.json', 'https://c/repo.json'],
        },
      );
      expect(status, HttpStatus.ok);
      final reply = body! as Map;
      final id = reply['id'] as String;
      expect(reply['status'], 'pending_confirmation');
      await pumpEventQueue();
      final change = proposals.single;
      expect(change.add, ['https://c/repo.json']);
      expect(change.remove, ['https://b/repo.json']);
      expect((await call('GET', '/api/status/$id')).$2, {'status': 'pending'});

      // Another waits until this one is answered.
      final (busy, _) = await call('POST', '/api/repositories', body: {'urls': <String>[]});
      expect(busy, HttpStatus.conflict);

      await target.apply(add: change.add, remove: change.remove);
      server.resolve(change, accepted: true);
      expect((await call('GET', '/api/status/$id')).$2, {'status': 'confirmed'});
      expect(target.list().map((r) => r.url), ['https://a/repo.json', 'https://c/repo.json']);
      expect((await call('GET', '/api/status/nope')).$2, {'status': 'not_found'});
      await sub.cancel();
    });

    test('a rejected change says so, an unchanged list needs no TV', () async {
      final proposals = <PhoneRepoChange>[];
      final sub = server.proposals.listen(proposals.add);
      final (_, same) = await call(
        'POST',
        '/api/repositories',
        body: {
          'urls': ['https://a/repo.json', 'https://b/repo.json'],
        },
      );
      expect((same! as Map)['status'], 'confirmed');
      final (_, body) = await call('POST', '/api/repositories', body: {'urls': <String>[]});
      await pumpEventQueue();
      server.resolve(proposals.single, accepted: false);
      expect(
        (await call('GET', '/api/status/${(body! as Map)['id']}')).$2,
        {'status': 'rejected'},
      );
      expect(target.applied, isNull);
      expect((await call('POST', '/api/repositories', body: {'x': 1})).$1, HttpStatus.badRequest);
      await sub.cancel();
    });
  });
}
