/// Seanime manifests and marketplaces as they are read, the links a source
/// can be added by, and what an extension finds as the app's streams.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/domain/entity/multimedia_item.dart';
import 'package:skystream/core/seanime/seanime_extension.dart';
import 'package:skystream/core/seanime/seanime_provider.dart';

void main() {
  group('a manifest', () {
    test("reads the marketplace's verdict, stars and notes", () {
      final manifest = SeanimeManifest.fromJson({
        'id': 'anidream',
        'name': 'AniDream',
        'type': 'onlinestream-provider',
        'language': 'typescript',
        'brokenTag': true,
        'workingTag': false,
        'deprecatedTag': false,
        'isDevelopment': true,
        'stars': 3,
        'notes': 'Needs a proxy',
        'userConfig': {
          'version': '2',
          'fields': [
            {
              'type': 'select',
              'name': 'domain',
              'label': 'Domain',
              'default': 'https://gone.to',
              'description': 'Mirror to use',
              'options': [
                {'value': 'https://a.to'},
                {'value': 'https://b.to'},
              ],
            },
            {'type': 'switch', 'name': 'adult', 'label': 'Adult', 'default': 'True'},
            {'type': 'text', 'name': 'apiKey', 'label': 'Key'},
          ],
        },
      })!;
      expect(manifest.broken, isTrue);
      expect(manifest.working, isFalse);
      expect(manifest.inDevelopment, isTrue);
      expect(manifest.stars, 3);
      expect(manifest.notes, 'Needs a proxy');
      expect(manifest.hasVersion, isFalse, reason: 'none given: not shown');
      expect(manifest.configVersion, 2, reason: 'a version written as text');
      expect(manifest.configFields.first.description, 'Mirror to use');
      expect(
        manifest.defaults,
        {'domain': 'https://a.to', 'adult': 'true', 'apiKey': ''},
        reason: 'a select starts on an option it offers',
      );
      final installed = SeanimeInstalled(
        manifest: manifest,
        source: const SeanimeSource(url: 'https://m.test/list.json'),
        prefs: const {'domain': 'https://dropped.to', 'apiKey': 'k'},
      );
      expect(installed.effectivePrefs['domain'], 'https://a.to',
          reason: 'a saved option an update dropped falls back');
      expect(installed.effectivePrefs['apiKey'], 'k');
    });

    test('is read with its settings, kind and language', () {
      final manifest = SeanimeManifest.fromJson({
        'id': 'animepahe',
        'name': ' AnimePahe ',
        'version': '1.2.0',
        'type': 'onlinestream-provider',
        'language': 'TypeScript',
        'manifestURI': 'https://example.com/animepahe.json',
        'payloadURI': 'https://example.com/animepahe.ts',
        'lang': 'en',
        'userConfig': {
          'version': 2,
          'requiresConfig': false,
          'fields': [
            {'type': 'text', 'name': 'domain', 'label': 'Domain', 'default': 'https://x.to'},
            {
              'type': 'select',
              'name': 'server',
              'label': 'Server',
              'default': 'kwik',
              'options': [
                {'value': 'kwik', 'label': 'Kwik'},
                {'value': 'other'},
              ],
            },
            {'type': 'switch', 'label': 'nameless, dropped'},
          ],
        },
      })!;
      expect(manifest.name, 'AnimePahe');
      expect(manifest.type, SeanimeExtensionType.onlineStream);
      expect(manifest.isTypeScript, isTrue);
      expect(manifest.isSupported, isTrue);
      expect(manifest.configVersion, 2);
      expect(manifest.configFields.map((f) => f.name), ['domain', 'server']);
      expect(manifest.configFields[1].options.last.label, 'other');
      expect(manifest.defaults, {'domain': 'https://x.to', 'server': 'kwik'});

      final again = SeanimeManifest.fromJson(manifest.toJson())!;
      expect(again.toJson(), manifest.toJson());
    });

    test('one that requires its settings waits for them, as in Seanime', () {
      Map<String, dynamic> json({required bool requires}) => {
        'id': 'self-hosted',
        'name': 'Self hosted',
        'type': 'onlinestream-provider',
        'language': 'javascript',
        'userConfig': {
          'version': 1,
          'requiresConfig': requires,
          'fields': [
            {'type': 'text', 'name': 'server', 'label': 'Server address'},
          ],
        },
      };
      final manifest = SeanimeManifest.fromJson(json(requires: true))!;
      expect(manifest.requiresConfig, isTrue);
      expect(SeanimeManifest.fromJson(manifest.toJson())!.requiresConfig, isTrue);
      const source = SeanimeSource(url: 'https://example.com/m.json');
      final fresh = SeanimeInstalled(source: source, manifest: manifest);
      expect(fresh.needsSetup, isTrue);
      expect(fresh.copyWith(prefs: {'server': 'http://nas:8080'}).needsSetup, isFalse);
      final optional = SeanimeManifest.fromJson(json(requires: false))!;
      expect(optional.requiresConfig, isFalse);
      expect(optional.toJson()['userConfig'], isNot(contains('requiresConfig')));
      expect(SeanimeInstalled(source: source, manifest: optional).needsSetup, isFalse);
    });

    test('gets a settings gear only when its userConfig declares fields', () {
      SeanimeManifest manifest(Object? userConfig) => SeanimeManifest.fromJson({
        'id': 'x',
        'name': 'X',
        'type': 'onlinestream-provider',
        'language': 'typescript',
        'userConfig': ?userConfig,
      })!;
      const source = SeanimeSource(url: 'https://example.com/m.json');
      expect(manifest(null).hasSettings, isFalse, reason: 'no userConfig');
      expect(manifest({'version': 1, 'fields': <Object>[]}).hasSettings, isFalse,
          reason: 'an empty form is not a settings screen');
      expect(
        manifest({
          'version': 1,
          'fields': [
            {'type': 'text', 'label': 'nameless'},
          ],
        }).hasSettings,
        isFalse,
        reason: 'a field without a name cannot be saved or substituted',
      );
      final declaredOnly = manifest({'version': 1, 'requiresConfig': true});
      expect(declaredOnly.hasSettings, isFalse);
      expect(SeanimeInstalled(source: source, manifest: declaredOnly).needsSetup, isFalse,
          reason: 'nothing to fill in, so nothing blocks it');
      final real = manifest({
        'version': 1,
        'fields': [
          {'type': 'text', 'name': 'apiKey', 'label': 'API key'},
        ],
      });
      expect(real.hasSettings, isTrue);
      expect(SeanimeManifest.fromJson(real.toJson())!.hasSettings, isTrue,
          reason: 'kept across a restart');
    });

    test('an empty value is the default, and the form saves every field', () {
      final manifest = SeanimeManifest.fromJson({
        'id': 'x',
        'name': 'X',
        'type': 'onlinestream-provider',
        'language': 'javascript',
        'userConfig': {
          'version': 3,
          'fields': [
            {'type': 'text', 'name': 'domain', 'label': 'Domain', 'default': 'https://a.to'},
            {'type': 'switch', 'name': 'dub', 'label': 'Dub', 'default': 'false'},
            {
              'type': 'select',
              'name': 'server',
              'label': 'Server',
              'default': 'kwik',
              'options': [
                {'value': 'kwik', 'label': 'Kwik'},
                {'value': 'other', 'label': 'Other'},
              ],
            },
          ],
        },
      })!;
      expect(manifest.configFields.first.normalize(''), 'https://a.to');
      expect(manifest.configToSave({'domain': '', 'server': 'gone', 'extra': '1'}), {
        'domain': 'https://a.to',
        'dub': 'false',
        'server': 'kwik',
      });
      const source = SeanimeSource(url: 'https://example.com/m.json');
      // What an older build saved, with no form version: taken as current.
      final legacy = SeanimeInstalled.fromJson({
        'source': source.toJson(),
        'manifest': manifest.toJson(),
        'prefs': {'domain': ''},
      })!;
      expect(legacy.prefsVersion, isNull);
      expect(legacy.needsSetup, isFalse);
      expect(legacy.effectivePrefs['domain'], 'https://a.to',
          reason: 'an empty saved value runs as the default');
      final old = legacy.copyWith(prefs: {'domain': 'b.to'}, prefsVersion: 2);
      expect(old.configOutdated, isTrue);
      expect(old.needsSetup, isTrue);
      final again = SeanimeInstalled.fromJson(old.toJson())!;
      expect(again.prefsVersion, 2);
      expect(again.configOutdated, isTrue);
    });

    test('of a kind or language the app cannot run is not supported', () {
      SeanimeManifest of(String type, String language) => SeanimeManifest.fromJson(
        {'id': 'x', 'name': 'X', 'type': type, 'language': language},
      )!;
      expect(of('anime-torrent-provider', 'javascript').isSupported, isTrue);
      expect(of('manga-provider', 'javascript').isSupported, isFalse);
      expect(of('plugin', 'typescript').isSupported, isFalse);
      expect(of('onlinestream-provider', 'go').isSupported, isFalse);
      expect(of('something-new', 'javascript').type, SeanimeExtensionType.unknown);
    });

    test('a marketplace keeps the first of each id and skips the nameless', () {
      final list = SeanimeManifest.listFrom([
        {'id': 'a', 'name': 'A', 'version': '1.0.0'},
        {'id': 'a', 'name': 'A again', 'version': '2.0.0'},
        {'name': 'no id'},
        'not a manifest',
        {'id': 'b', 'name': 'B'},
      ]);
      expect(list.map((m) => m.name), ['A', 'B']);
      expect(list.last.version, '0.0.0');
      expect(SeanimeManifest.payloadOf({'payload': '  '}), isNull);
      expect(SeanimeManifest.payloadOf({'payload': 'class Provider {}'}), isNotNull);
    });
  });

  group('a source', () {
    test('a raw link is taken as given', () {
      const raw = 'https://raw.githubusercontent.com/o/r/main/marketplace.json';
      expect(seanimeSourceCandidates(' $raw '), [raw]);
      expect(seanimeSourceCandidates('example.com/list.json'), ['https://example.com/list.json']);
    });

    test("a GitHub page is its raw file; a repository, its marketplace's usual files", () {
      expect(
        seanimeSourceCandidates('https://github.com/o/r/blob/main/dir/m.json'),
        ['https://raw.githubusercontent.com/o/r/main/dir/m.json'],
      );
      final repo = seanimeSourceCandidates('https://github.com/o/r.git');
      expect(repo.first, 'https://raw.githubusercontent.com/o/r/HEAD/marketplace.json');
      expect(repo, contains('https://raw.githubusercontent.com/o/r/HEAD/Marketplace/Main.json'));
      expect(
        seanimeSourceCandidates('https://github.com/o/r/tree/dev').first,
        'https://raw.githubusercontent.com/o/r/dev/marketplace.json',
      );
    });

    test('what is not a link is refused', () {
      expect(() => seanimeSourceCandidates(''), throwsA(isA<SeanimeSourceException>()));
      expect(() => seanimeSourceCandidates('ftp://x.com/a'), throwsA(isA<SeanimeSourceException>()));
      expect(() => seanimeSourceCandidates('nothing'), throwsA(isA<SeanimeSourceException>()));
    });

    test('is named by its owner and repository without a name', () {
      expect(
        const SeanimeSource(url: 'https://raw.githubusercontent.com/o/r/main/m.json').displayName,
        'o/r',
      );
      expect(const SeanimeSource(url: 'https://x.org/m.json', name: 'Mine').displayName, 'Mine');
      expect(seanimeSuggestedSources.map((s) => s.url).toSet(), hasLength(seanimeSuggestedSources.length));
    });

    test('versions compare part by part', () {
      expect(isNewerSeanimeVersion('1.10.0', '1.9.2'), isTrue);
      expect(isNewerSeanimeVersion('v2.0', '1.99.99'), isTrue);
      expect(isNewerSeanimeVersion('1.0.0', '1.0'), isFalse);
      expect(isNewerSeanimeVersion('1.0.0-beta', '1.0.1'), isFalse);
    });
  });

  group('what an extension finds', () {
    test("online sources: each server's headers, adaptive HLS, subtitles, dubs", () {
      final streams = SeanimeProvider.onlineStreams({
        'sources': [
          {
            'dub': false,
            'server': 'Kwik',
            'headers': {'Referer': 'https://kwik.si/', 'Empty': ''},
            'videoSources': [
              {
                'url': 'https://cdn.example/master.m3u8',
                'type': 'm3u8',
                'quality': 'auto',
                'subtitles': [
                  {'id': '1', 'url': 'https://cdn.example/en.vtt', 'language': 'English'},
                  {'id': '2', 'url': ''},
                ],
              },
              {'url': 'https://cdn.example/720.mp4', 'type': 'mp4', 'quality': '720p - English'},
              {'url': 'https://cdn.example/720.mp4', 'type': 'mp4', 'quality': '720p'},
            ],
          },
          {
            'dub': true,
            'server': 'Kwik',
            'videoSources': [
              {'url': 'https://cdn.example/720.mp4', 'type': 'mp4', 'quality': '1080p'},
            ],
          },
          {'server': 'broken'},
        ],
      }, providerName: 'Pahe');
      expect(streams, hasLength(3));
      expect(streams[0].quality, 0);
      expect(streams[0].headers, {'Referer': 'https://kwik.si/'});
      expect(streams[0].subtitles!.single.label, 'English');
      expect(streams[1].quality, 720);
      expect(streams[2].source, contains('Dub'));
      expect(streams[2].quality, 1080);
      expect(streams.every((s) => s.providerName == 'Pahe'), isTrue);
      expect(SeanimeProvider.onlineStreams('nonsense', providerName: 'x'), isEmpty);
    });

    test('torrents are magnets with their seeders and resolution', () {
      final streams = SeanimeProvider.torrentStreams([
        {
          'name': '[Group] Frieren - 01 [1080p].mkv',
          'magnet': 'magnet:?xt=urn:btih:abc',
          'seeders': 120,
          'resolution': '1080p',
          'size': '1.4 GiB',
        },
        {'name': 'no magnet', 'seeders': 5},
      ], providerName: 'Nyaa');
      expect(streams, hasLength(1));
      expect(streams.single.url, startsWith('magnet:'));
      expect(streams.single.quality, 1080);
      expect(streams.single.source, contains('120 seeders'));
    });

    test('quality names give their height', () {
      expect(streamQualityIn('1080p'), 1080);
      expect(streamQualityIn('720p - English'), 720);
      expect(streamQualityIn('HD 720 (sub)'), 720);
      expect(streamQualityIn('4K HDR'), 2160);
      expect(streamQualityIn('Server 2024'), isNull);
      expect(streamQualityIn('default'), isNull);
    });
  });
}
