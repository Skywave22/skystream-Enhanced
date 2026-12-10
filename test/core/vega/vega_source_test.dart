/// Vega sources are named as vega-app names them: the same shortcode or link
/// must reach the same manifest and be filed under the same key.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/vega/vega_source.dart';

void main() {
  group('a shortcode', () {
    test('is a GitHub author with vega-providers on main', () {
      final source = parseVegaSource('Zenda-Cross');
      expect(source.key, 'Zenda-Cross');
      expect(
        source.manifest,
        'https://raw.githubusercontent.com/Zenda-Cross/vega-providers/refs/heads/main/manifest.json',
      );
      expect(
        source.urlsJson,
        'https://raw.githubusercontent.com/Zenda-Cross/vega-providers/refs/heads/main/urls.json',
      );
    });

    test('may start with @ and carry a host suffix', () {
      expect(parseVegaSource('@vega-org').key, 'vega-org');
      expect(parseVegaSource('someone@gh').key, 'someone');
      final codeberg = parseVegaSource('someone@cb');
      expect(codeberg.key, 'someone@cb');
      expect(
        codeberg.url,
        'https://codeberg.org/someone/vega-providers/raw/branch/main',
      );
      expect(
        parseVegaSource('someone@BB').url,
        'https://bitbucket.org/someone/vega-providers/raw/main',
      );
      expect(
        parseVegaSource('someone@gl').url,
        'https://gitlab.com/someone/vega-providers/-/raw/main',
      );
    });

    test('with an unknown suffix, a space or a slash is refused', () {
      for (final bad in ['someone@xx', 'two words', 'a/b', '', '   ']) {
        expect(
          () => parseVegaSource(bad),
          throwsA(isA<VegaSourceException>()),
          reason: bad,
        );
      }
    });
  });

  group('a link', () {
    test('to a GitHub repository, tree or raw manifest', () {
      expect(
        parseVegaSource('https://github.com/Zenda-Cross/vega-providers').url,
        'https://raw.githubusercontent.com/Zenda-Cross/vega-providers/refs/heads/main',
      );
      final tree = parseVegaSource(
        'https://www.github.com/me/my-providers/tree/dev/next',
      );
      expect(tree.key, 'me');
      expect(
        tree.url,
        'https://raw.githubusercontent.com/me/my-providers/refs/heads/dev/next',
      );
      final raw = parseVegaSource(
        'https://raw.githubusercontent.com/me/repo/refs/heads/beta/manifest.json',
      );
      expect(
        raw.manifest,
        'https://raw.githubusercontent.com/me/repo/refs/heads/beta/manifest.json',
      );
    });

    test('to Codeberg, Bitbucket and GitLab, subgroups included', () {
      expect(
        parseVegaSource('https://codeberg.org/me/repo/src/branch/dev').url,
        'https://codeberg.org/me/repo/raw/branch/dev',
      );
      expect(
        parseVegaSource('https://bitbucket.org/team/repo/src/release').url,
        'https://bitbucket.org/team/repo/raw/release',
      );
      final gitlab = parseVegaSource(
        'https://gitlab.com/group/sub/repo/-/tree/feature',
      );
      expect(gitlab.key, 'group/sub@gl');
      expect(gitlab.url, 'https://gitlab.com/group/sub/repo/-/raw/feature');
    });

    test('to a known host that names no repository is an error', () {
      expect(
        () => parseVegaSource('https://github.com/only-a-user'),
        throwsA(isA<VegaSourceException>()),
      );
    });

    test('to any other site is that folder, or that manifest file', () {
      final folder = parseVegaSource('https://cdn.example.com/vega/');
      expect(folder.key, 'cdn.example.com/vega');
      expect(folder.url, 'https://cdn.example.com/vega');
      expect(folder.manifest, 'https://cdn.example.com/vega/manifest.json');

      final file = parseVegaSource(
        'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/manifest-nsfw.json?x=1',
      );
      expect(file.url, 'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main');
      expect(
        file.manifest,
        'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/manifest-nsfw.json?x=1',
      );
    });
  });

  test('a source survives being saved and read back', () {
    final source = parseVegaSource('https://example.com/p/list.json');
    expect(VegaSource.fromJson(source.toJson()), source);
    expect(VegaSource.fromJson({'key': ''}), isNull);
  });

  group('manifest entries', () {
    test('read every field and skip what cannot be used', () {
      final entries = VegaManifestEntry.listFrom([
        {
          'display_name': 'VMovies',
          'value': 'vega',
          'version': '2.52',
          'icon': 'https://x/vega.png',
          'type': 'global',
          'disabled': false,
          'hasSettings': true,
        },
        {'value': 'moved', 'version': '1', 'path': 'providers/moved'},
        {'value': 'escape', 'path': '../outside'},
        {'display_name': 'no id'},
        'junk',
      ]);
      expect(entries.map((e) => e.value), ['vega', 'moved']);
      expect(entries.first.displayName, 'VMovies');
      expect(entries.first.hasSettings, isTrue);
      expect(entries.last.displayName, 'moved');
    });

    test('a manifest that is not a list is not a manifest', () {
      expect(
        () => VegaManifestEntry.listFrom({'value': 'x'}),
        throwsFormatException,
      );
    });

    test('files are under dist/{value}, or the path the manifest gives', () {
      final source = parseVegaSource('Zenda-Cross');
      expect(
        vegaProviderFilesUrl(source, 'vega'),
        '${source.url}/dist/vega',
      );
      expect(
        vegaProviderFilesUrl(source, 'x', '/providers//x/'),
        '${source.url}/providers/x',
      );
    });
  });

  test('provider paths may not leave their source folder', () {
    for (final good in ['a', 'a/b', '/a/b/']) {
      expect(isValidVegaProviderPath(good), isTrue, reason: good);
    }
    for (final bad in [
      '..',
      'a/../b',
      './a',
      '%2e%2e/a',
      r'a\b',
      'a?b',
      'a#b',
      'https://evil/x',
      '',
      '/',
      42,
    ]) {
      expect(isValidVegaProviderPath(bad), isFalse, reason: '$bad');
    }
  });

  test('versions compare part by part', () {
    expect(isNewerVegaVersion('2.10', '2.9'), isTrue);
    expect(isNewerVegaVersion('2.9', '2.10'), isFalse);
    expect(isNewerVegaVersion('1.0.1', '1.0'), isTrue);
    expect(isNewerVegaVersion('1.0', '1.0.0'), isFalse);
    expect(isNewerVegaVersion('1.1-beta', '1.1-alpha'), isTrue);
  });
}
