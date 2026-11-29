/// Aniyomi's repository and plugin records, as saved and read back. Installed plugins are
/// saved with paths relative to Aniyomi's folder: on iOS an app update can move the app's
/// container, and an absolute path would then lose every installed plugin.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/aniyomi/aniyomi_models.dart';

const _repoUrl = 'https://repo.test/repo.json';

AnPluginInfo _plugin() => AnPluginInfo.fromJson({
  'internalName': 'Alpha',
  'name': 'Alpha',
  'url': 'https://repo.test/Alpha.jar',
  'version': 3,
  'status': 2,
  'authors': ['a'],
  'languages': ['en'],
  'iconUrl': 'https://icons.test/alpha?size=%size%',
  'fileSize': 2048,
}, _repoUrl);

void main() {
  test('a plugin entry reads, with the icon size filled in', () {
    final plugin = _plugin();
    expect(plugin.version, 3);
    expect(plugin.status, 2);
    expect(plugin.iconUrl, 'https://icons.test/alpha?size=128');
    expect(plugin.repositoryUrl, _repoUrl);
    expect(plugin.internalName, 'Alpha');
  });

  test('a repository survives saving and reading back', () {
    final repo = AnRepository(
      url: _repoUrl,
      name: 'Test',
      description: 'd',
      plugins: [_plugin()],
    );
    final back = AnRepository.fromJson(repo.toJson());
    expect(back.url, _repoUrl);
    expect(back.name, 'Test');
    expect(back.plugins.single.internalName, 'Alpha');
    expect(back.withError('down').error, 'down');
    expect(back.withError('down').plugins, hasLength(1));
  });

  group('installed plugins', () {
    const root = '/var/mobile/Containers/Data/Application/NEW/Library/Application Support/extensions/aniyomi';

    test('are saved relative to Aniyomi\'s folder and read back under it', () {
      final installed = AnInstalledPlugin(
        info: _plugin(),
        filePath: '$root/plugins/0a1b2c3d4e/Alpha.jar',
        providers: const [AnProviderInfo(name: 'Alpha', sections: ['Latest'])],
      );
      final json = installed.toJson(root);
      expect(json['file'], 'plugins/0a1b2c3d4e/Alpha.jar');
      final back = AnInstalledPlugin.fromJson(json, root);
      expect(back.filePath, '$root/plugins/0a1b2c3d4e/Alpha.jar');
      expect(back.providers.single.sections, ['Latest']);
    });

    test('saved with an absolute path before are found under the current folder', () {
      final json = AnInstalledPlugin(info: _plugin(), filePath: 'x').toJson(root)
        ..remove('file')
        ..['filePath'] =
            '/var/mobile/Containers/Data/Application/OLD/Library/Application Support/extensions/aniyomi/plugins/0a1b2c3d4e/Alpha.jar';
      expect(AnInstalledPlugin.fromJson(json, root).filePath, '$root/plugins/0a1b2c3d4e/Alpha.jar');
    });

    test('keep Windows paths working', () {
      const windowsRoot = r'C:\Users\a\AppData\Roaming\skystream\extensions\aniyomi';
      final installed = AnInstalledPlugin(info: _plugin(), filePath: '$windowsRoot\\plugins\\0a\\Alpha.jar');
      expect(installed.toJson(windowsRoot)['file'], 'plugins/0a/Alpha.jar');
    });
  });

  group('a repository that writes its fields differently', () {
    test('a plugin still reads', () {
      final plugin = AnPluginInfo.fromJson({
        'name': 'Alpha',
        'url': 'https://repo.test/Alpha.jar',
        'internalName': 'Alpha',
      }, _repoUrl);
      expect(plugin.name, 'Alpha');
      expect(plugin.internalName, 'Alpha');
      expect(plugin.isDown, false);
    });

    test('a down plugin is marked down', () {
      final plugin = AnPluginInfo.fromJson({
        'name': 'Down',
        'url': 'https://repo.test/Down.jar',
        'status': 0,
      }, _repoUrl);
      expect(plugin.isDown, true);
    });

    test('plugins that do not read are left out of the repository', () {
      final repo = AnRepository.fromJson({
        'url': _repoUrl,
        'plugins': [
          {'name': 'Good', 'url': 'https://repo.test/Good.jar'},
          {'url': 'https://repo.test/'},
          {'name': 'AlsoGood', 'url': 'https://repo.test/AlsoGood.jar'},
        ],
      });
      expect(repo.plugins, hasLength(2));
      expect(repo.plugins.map((p) => p.name), containsAll(['Good', 'AlsoGood']));
    });
  });
}
