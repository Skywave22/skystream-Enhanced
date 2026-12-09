/// The Aniyomi extensions screen stays light on large indexes, offers updates,
/// and shows the settings gear only on extensions that have settings.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/aniyomi/aniyomi_engine_host.dart';
import 'package:skystream/core/aniyomi/aniyomi_models.dart';
import 'package:skystream/core/aniyomi/aniyomi_repository.dart';
import 'package:skystream/core/extensions/base_provider.dart';
import 'package:skystream/core/extensions/extension_manager.dart';
import 'package:skystream/features/aniyomi/presentation/aniyomi_extension_page.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const _bigUrl = 'https://big.test/index.min.json';
const _smallUrl = 'https://small.test/index.min.json';

AnPluginInfo _plugin(String name, String repositoryUrl, {int version = 1}) => AnPluginInfo(
  internalName: name,
  name: name,
  url: '$repositoryUrl/$name.apk',
  repositoryUrl: repositoryUrl,
  version: version,
);

class _NoopExtensionManager extends ExtensionManager {
  @override
  List<SkyStreamProvider> build() => const <SkyStreamProvider>[];
}

/// A repository holding a fixed state: no disk, no network, no engine.
AniyomiRepository _repository(Ref ref) {
  final repository = AniyomiRepository(ref, MockAniyomiEngineHost());
  repository.repositories.addAll([
    AnRepository(
      url: _bigUrl,
      name: 'Big',
      plugins: [
        for (var i = 0; i < 1500; i++) _plugin('big$i', _bigUrl),
        // A newer build of what is installed from the small repository.
        _plugin('quiet', _bigUrl, version: 5),
      ],
    ),
    AnRepository(
      url: _smallUrl,
      name: 'Small',
      plugins: [_plugin('quiet', _smallUrl), _plugin('tunable', _smallUrl)],
    ),
  ]);
  repository.installed.addAll({
    'quiet': AnInstalledPlugin(
      info: _plugin('quiet', _smallUrl),
      filePath: '/x/quiet.jar',
      hasSettings: false,
    ),
    'tunable': AnInstalledPlugin(
      info: _plugin('tunable', _smallUrl),
      filePath: '/x/tunable.jar',
      hasSettings: true,
    ),
  });
  return repository;
}

Finder _pluginRows() => find.byWidgetPredicate(
  (widget) => widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('an_plugin_'),
);

void main() {
  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aniyomiRepositoryProvider.overrideWith(_repository),
          extensionManagerProvider.overrideWith(_NoopExtensionManager.new),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AniyomiExtensionPage(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('installed extensions show their update, and a gear only when they have settings', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('v1 → v5'), findsOneWidget, reason: 'the newest version any repository offers');
    expect(find.byKey(const ValueKey('cs3_aniyomi_settings_tunable')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('cs3_aniyomi_settings_quiet')),
      findsNothing,
      reason: 'no settings screen, no gear',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a repository of 1500 extensions builds only the rows on screen', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Repositories'));
    await tester.pumpAndSettle();

    // Big starts closed (it is long); Small starts open (it is short).
    expect(find.text('Big'), findsOneWidget);
    expect(find.text('Small'), findsOneWidget);
    expect(find.byKey(const ValueKey('an_plugin_tunable')), findsOneWidget);
    expect(find.byKey(const ValueKey('an_plugin_big0')), findsNothing);

    await tester.tap(find.text('Big'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('an_plugin_big0')), findsOneWidget);
    expect(
      _pluginRows().evaluate().length,
      lessThan(60),
      reason: 'rows are built as they scroll into view, not all 1500 at once',
    );

    await tester.tap(find.text('Big'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('an_plugin_big0')), findsNothing, reason: 'closes again');
    expect(tester.takeException(), isNull);
  });
}
