import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/aniyomi/aniyomi_models.dart';
import 'package:skystream/core/aniyomi/aniyomi_repository.dart';
import 'package:skystream/core/domain/entity/multimedia_item.dart';
import 'package:skystream/core/extensions/base_provider.dart';
import 'package:skystream/core/extensions/extension_manager.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/extensions/providers/extensions_controller.dart';
import 'package:skystream/features/home/presentation/home_provider.dart';
import 'package:skystream/features/home/presentation/home_screen.dart';
import 'package:skystream/features/home/presentation/home_state.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Enough rows to overflow the dialog so the list can actually fling.
const int _providerCount = 40;

class _FakeProvider extends SkyStreamProvider {
  final int index;
  _FakeProvider(this.index);

  @override
  String get packageName => 'fake.provider.$index';
  @override
  String get name => 'Provider $index';
  @override
  String get mainUrl => 'https://fake.test/$index';
  @override
  String get version => '1.0.0';
  @override
  List<String> get languages => const ['en'];
  @override
  Set<ProviderType> get supportedTypes =>
      index.isEven ? {ProviderType.movie} : {ProviderType.series};

  @override
  Future<List<MultimediaItem>> search(
    String query, {
    CancelToken? cancelToken,
  }) => throw UnimplementedError();
  @override
  Future<Map<String, List<MultimediaItem>>> getHome() =>
      throw UnimplementedError();
  @override
  Future<MultimediaItem> getDetails(String url) => throw UnimplementedError();
  @override
  Future<List<StreamResult>> loadStreams(String url) =>
      throw UnimplementedError();
}

/// A provider with the id and name of another ecosystem's.
class _NamedProvider extends _FakeProvider {
  _NamedProvider(this.packageName, this.name) : super(0);

  @override
  final String packageName;
  @override
  final String name;
}

/// Nothing installed: the picker falls back to the id's extension name.
class _NoAniyomi implements AniyomiRepository {
  @override
  Map<String, AnInstalledPlugin> get installed => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The real notifiers reach for Hive-backed storage on every write; these
/// keep the state transitions and drop the persistence.
class _FakeHomeFilter extends HomeFilter {
  @override
  ProviderType? build() => null;

  @override
  Future<void> setFilter(ProviderType? type) async {
    state = type;
  }
}

class _FakeActiveProvider extends ActiveProvider {
  @override
  SkyStreamProvider? build() => null;

  @override
  Future<void> set(SkyStreamProvider? provider) async {
    state = provider;
  }
}

class _FakeHomeData extends HomeData {
  @override
  HomeState build() => const HomeNoProvider();
}

class _FakeExtensionsController extends ExtensionsController {
  @override
  ExtensionsState build() => const ExtensionsSuccess(
    installedPlugins: [],
    repositories: [],
    availablePlugins: {},
    availableUpdates: {},
  );

  @override
  Future<void> ensureInitialized() async {}
}

class _Host extends StatelessWidget {
  final VoidCallback onClosed;
  final List<SkyStreamProvider>? providers;
  const _Host({required this.onClosed, this.providers});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () async {
          await showProviderSelectorDialog(
            context,
            providers:
                providers ?? List.generate(_providerCount, _FakeProvider.new),
            activeProvider: null,
          );
          onClosed();
        },
        child: const Text('open'),
      ),
    ),
  );
}

Future<ProviderContainer> _pumpHost(
  WidgetTester tester, {
  required VoidCallback onClosed,
  List<SkyStreamProvider>? providers,
}) async {
  final container = ProviderContainer(
    overrides: [
      homeFilterProvider.overrideWith(_FakeHomeFilter.new),
      activeProviderProvider.overrideWith(_FakeActiveProvider.new),
      homeDataProvider.overrideWith(_FakeHomeData.new),
      extensionsControllerProvider.overrideWith(_FakeExtensionsController.new),
      deviceProfileProvider.overrideWithValue(
        const AsyncValue.data(DeviceProfile()),
      ),
      aniyomiRepositoryProvider.overrideWithValue(_NoAniyomi()),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: _Host(onClosed: onClosed, providers: providers),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('closing during a fling survives the exit transition', (
    tester,
  ) async {
    var closed = false;
    await _pumpHost(tester, onClosed: () => closed = true);

    // A disposed ScrollController drops off its positions, so it only bites
    // once a Scrollable re-attaches to it. Every Scrollable does exactly that
    // when the device pixel ratio changes - a window crossing to another
    // display - and the ballistic fling still in flight then notifies the
    // dead controller on the next frame. With the dialog already popped, a
    // controller disposed in `.then` of `showDialog` died right here.
    await tester.fling(find.byType(ListView), const Offset(0, -300), 2000);
    await tester.tap(find.text('Close'));
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 2.0;

    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('filtering then picking a provider selects it and pops', (
    tester,
  ) async {
    var closed = false;
    final container = await _pumpHost(tester, onClosed: () => closed = true);

    // 'None' is the auto-focused row when nothing is active, which is the
    // D-pad landing spot on TV.
    expect(Focus.of(tester.element(find.text('None'))).hasFocus, isTrue);

    await tester.fling(
      find.byType(SingleChildScrollView),
      const Offset(-200, 0),
      1500,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    expect(find.text('None'), findsNothing);
    expect(find.text('Provider 1'), findsNothing);

    // Read while the dialog still watches it: the filter is autoDispose and
    // resets once its last listener goes away with the route.
    expect(container.read(homeFilterProvider), ProviderType.movie);

    await tester.tap(find.text('Provider 2'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();

    expect(closed, isTrue);
    expect(
      container.read(activeProviderProvider)?.packageName,
      'fake.provider.2',
    );
  });

  group('rows say which ecosystem they come from', () {
    final providers = <SkyStreamProvider>[
      _NamedProvider('aniyomi:eu.kanade.pahe/AnimePahe', 'AnimePahe'),
      _NamedProvider('aniyomi:eu.kanade.multi/Hindi Dub (hi)', 'Hindi Dub'),
      _NamedProvider('vega:hdhub', 'HDHub'),
      _NamedProvider('seanime:kaa', 'KickAssAnime'),
      _NamedProvider('plain.provider', 'Plain'),
    ];

    testWidgets('Aniyomi, Vega and Seanime rows carry their label', (
      tester,
    ) async {
      await _pumpHost(tester, onClosed: () {}, providers: providers);

      expect(find.text('Aniyomi'), findsNWidgets(2));
      expect(find.text('Vega'), findsOneWidget);
      expect(find.text('Seanime'), findsOneWidget);
      // The extension is named only when it says more than the row.
      expect(find.text('eu.kanade.multi'), findsOneWidget);
      expect(find.text('eu.kanade.pahe'), findsOneWidget);
    });

    testWidgets('searching an ecosystem finds its rows', (tester) async {
      await _pumpHost(tester, onClosed: () {}, providers: providers);

      await tester.enterText(find.byType(TextField), 'aniyomi');
      await tester.pumpAndSettle();

      expect(find.text('AnimePahe'), findsOneWidget);
      expect(find.text('Hindi Dub'), findsOneWidget);
      expect(find.text('HDHub'), findsNothing);
      expect(find.text('Plain'), findsNothing);
    });
  });
}
