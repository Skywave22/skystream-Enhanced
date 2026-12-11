import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/config/tracker_keys.dart';
import 'package:skystream/core/storage/secure_token_storage.dart';
import 'package:skystream/features/tracking/data/mal_service.dart';
import 'package:skystream/features/tracking/data/simkl_service.dart';
import 'package:skystream/features/tracking/data/trakt_service.dart';

/// A build made without the trackers' API apps - every fork's, until its
/// owner adds the repository secrets - has no client ids, and each sign-in
/// failed at the tracker. The person can now enter an app of their own; these
/// pin that it's kept, that it falls back to the build's, and that the
/// services sign in with it.
class _FakeTokenStorage implements SecureTokenStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _Recorder implements HttpClientAdapter {
  _Recorder(this.reply);

  final ResponseBody Function(RequestOptions options) reply;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Map<String, dynamic> body, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

void main() {
  group('TrackerKeys', () {
    test('falls back to the build when nothing is saved', () async {
      final keys = TrackerKeys(_FakeTokenStorage());
      await keys.ready;
      for (final key in TrackerKey.values) {
        expect(keys[key], key.builtIn);
        expect(keys.saved(key), isEmpty);
      }
      for (final tracker in Tracker.values) {
        expect(keys.usesOwnApp(tracker), isFalse);
      }
    });

    test('keeps what was saved, trimmed, across a restart', () async {
      final storage = _FakeTokenStorage();
      final keys = TrackerKeys(storage);
      await keys.save(Tracker.trakt, {
        TrackerKey.traktClientId: '  my-id ',
        TrackerKey.traktClientSecret: 'my-secret',
      });
      expect(keys[TrackerKey.traktClientId], 'my-id');
      expect(keys.isConfigured(Tracker.trakt), isTrue);
      expect(keys.usesOwnApp(Tracker.trakt), isTrue);

      final restarted = TrackerKeys(storage);
      await restarted.ready;
      expect(restarted[TrackerKey.traktClientId], 'my-id');
      expect(restarted[TrackerKey.traktClientSecret], 'my-secret');
    });

    test('an empty value goes back to the build', () async {
      final storage = _FakeTokenStorage();
      final keys = TrackerKeys(storage);
      await keys.save(Tracker.aniList, {TrackerKey.aniListClientId: '123'});
      await keys.save(Tracker.aniList, const {});
      expect(keys.usesOwnApp(Tracker.aniList), isFalse);
      expect(
        keys[TrackerKey.aniListClientId],
        TrackerKey.aniListClientId.builtIn,
      );
      expect(storage.values, isEmpty);
    });

    test("a tracker isn't set up without its required values", () async {
      final keys = TrackerKeys.builtIn({TrackerKey.traktClientId: 'id'});
      // Trakt's token exchange needs the secret as well.
      if (TrackerKey.traktClientSecret.builtIn.isEmpty) {
        expect(keys.isConfigured(Tracker.trakt), isFalse);
      }
      // MyAnimeList's secret is optional.
      final mal = TrackerKeys.builtIn({TrackerKey.malClientId: 'id'});
      expect(mal.isConfigured(Tracker.myAnimeList), isTrue);
    });

    test('tells listeners when it changes', () async {
      final keys = TrackerKeys(_FakeTokenStorage());
      var told = 0;
      keys.changes.addListener(() => told++);
      await keys.save(Tracker.simkl, {TrackerKey.simklClientId: 'x'});
      expect(told, 1);
    });
  });

  group('the services sign in with the person’s app', () {
    test('Trakt asks for a device code with it', () async {
      final adapter = _Recorder((_) => _json(const {}, status: 403));
      final dio = Dio()..httpClientAdapter = adapter;
      final service = TraktService(
        dio,
        _FakeTokenStorage(),
        keys: TrackerKeys.builtIn({
          TrackerKey.traktClientId: 'own-trakt',
          TrackerKey.traktClientSecret: 'own-secret',
        }),
      );
      expect(await service.login(), isFalse);
      expect(adapter.requests.single.path, endsWith('/oauth/device/code'));
      expect((adapter.requests.single.data as Map)['client_id'], 'own-trakt');
    });

    test('MyAnimeList exchanges the code with its id and secret', () async {
      final adapter = _Recorder(
        (_) => _json({
          'access_token': 'a',
          'refresh_token': 'r',
          'expires_in': 3600,
        }),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final service = MalService(
        dio,
        _FakeTokenStorage(),
        keys: TrackerKeys.builtIn({
          TrackerKey.malClientId: 'own-mal',
          TrackerKey.malClientSecret: 'own-mal-secret',
        }),
      );
      final ok = await service.exchangeCodeForToken(
        'http://localhost/?code=abc',
        'verifier',
        redirectUri: 'http://localhost',
      );
      expect(ok, isTrue);
      final body = adapter.requests.single.data;
      final fields = body is Map
          ? body.map((k, v) => MapEntry('$k', '$v'))
          : Uri.splitQueryString('$body');
      expect(fields['client_id'], 'own-mal');
      expect(fields['client_secret'], 'own-mal-secret');
    });

    test(
      'Simkl falls back to the PIN when V2 doesn’t know the own app',
      () async {
        final adapter = _Recorder((options) {
          if (options.path.endsWith('/oauth2/device')) {
            return _json(const {
              'error': 'invalid_client',
              'error_description': 'Unknown or missing client_id',
            }, status: 401);
          }
          return _json(const {'error': 'client_id_failed'}, status: 412);
        });
        final dio = Dio()..httpClientAdapter = adapter;
        final service = SimklService(
          dio,
          _FakeTokenStorage(),
          appVersion: () async => '1.0.0',
          keys: TrackerKeys.builtIn({TrackerKey.simklClientId: 'own-simkl'}),
        );
        expect(await service.login(), isFalse);
        expect(adapter.requests, hasLength(2));
        expect(adapter.requests.last.path, endsWith('/oauth/pin'));
        expect(adapter.requests.last.queryParameters['client_id'], 'own-simkl');
      },
    );
  });
}
