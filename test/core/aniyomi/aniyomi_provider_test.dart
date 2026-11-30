/// What an Aniyomi provider answers with, without an engine: its identity,
/// its types and languages, the quality it reads from a link, and its token
/// round trip.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/aniyomi/aniyomi_engine_host.dart';
import 'package:skystream/core/aniyomi/aniyomi_models.dart';
import 'package:skystream/core/aniyomi/aniyomi_repository.dart';
import 'package:skystream/core/extensions/base_provider.dart';

AnPluginInfo _info() => const AnPluginInfo(
  internalName: 'ext.test',
  name: 'Ext',
  url: 'https://repo.test/apk/ext-1.0.0.apk',
  repositoryUrl: 'https://repo.test/index.min.json',
  version: 3,
  languages: const ['en'],
);

AniyomiProvider _provider({AnProviderInfo info = const AnProviderInfo(name: 'Source')}) {
  final plugin = AnInstalledPlugin(
    info: _info(),
    filePath: '/tmp/extensions/aniyomi/ext.test.jar',
    providers: [info],
  );
  return AniyomiProvider(
    plugin: plugin,
    provider: info,
    host: MockAniyomiEngineHost(),
    ensureLoaded: (_) async => 1,
  );
}

void main() {
  test('its id names its plugin and source, and reads back as Aniyomi', () {
    expect(AniyomiProvider.idFor('ext.test', 'Source'), 'aniyomi:ext.test/Source');
    expect(AniyomiProvider.isAniyomiId('aniyomi:ext.test/Source'), isTrue);
    expect(AniyomiProvider.isAniyomiId('other.provider'), isFalse);
    expect(AniyomiProvider.isAniyomiId(null), isFalse);
  });

  test('its types come from the source, or other when it named none', () {
    expect(
      _provider(info: const AnProviderInfo(name: 'S', types: ['ANIME'])).supportedTypes,
      {ProviderType.anime},
    );
    expect(
      _provider(info: const AnProviderInfo(name: 'S', types: ['ANIME', 'MOVIE'])).supportedTypes,
      {ProviderType.anime, ProviderType.movie},
    );
    expect(_provider().supportedTypes, {ProviderType.other});
  });

  test('languages prefer the source language, else the plugin list', () {
    expect(_provider(info: const AnProviderInfo(name: 'S', lang: 'ja')).languages, ['ja']);
    expect(_provider().languages, ['en']);
  });

  test('its identity carries the plugin version it was installed from', () {
    final provider = _provider();
    expect(provider.packageName, 'aniyomi:ext.test/Source');
    expect(provider.name, 'Source');
    expect(provider.version, '3');
    expect(provider.checkSource, provider.packageName);
  });

  test("a link's quality is its height; an unnamed M3U8 is the player's adaptive", () {
    expect(AniyomiProvider.adaptiveQuality({'quality': 1080}), 1080);
    expect(AniyomiProvider.adaptiveQuality({'quality': 720, 'type': 'M3U8'}), 720);
    expect(AniyomiProvider.adaptiveQuality({'type': 'M3U8'}), 0);
    // The label already says it; 400 is the index's "unknown" marker.
    expect(AniyomiProvider.adaptiveQuality({'type': 'M3U8', 'name': '1080p'}), isNull);
    expect(AniyomiProvider.adaptiveQuality({'quality': 400}), isNull);
    expect(AniyomiProvider.adaptiveQuality({}), isNull);
  });

  test('a label carries the height when the link gives one', () {
    expect(AniyomiProvider.label({'name': 'Src', 'quality': 1080}), 'Src · 1080p');
    expect(AniyomiProvider.label({'name': 'Src'}), 'Src');
    expect(AniyomiProvider.label({'source': 'Other'}), 'Other');
    expect(AniyomiProvider.label({}), 'Link');
  });

  test('a data token carries its payload both ways', () {
    const url = 'https://site.test/watch/1';
    final token = AniyomiProvider.token(url);
    expect(AniyomiProvider.decodeToken(token), (data: url, torrent: false));

    const magnet = 'magnet:?xt=urn:btih:abc';
    final torrent = AniyomiProvider.token(magnet, torrent: true);
    expect(AniyomiProvider.decodeToken(torrent), (data: magnet, torrent: true));

    // Not a token of ours: passed through as the address itself.
    expect(AniyomiProvider.decodeToken(url), (data: url, torrent: false));
  });

  test('search answers nothing while the engine has none', () async {
    expect(await _provider().search('query'), isEmpty);
  });
}
