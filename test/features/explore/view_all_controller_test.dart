import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/domain/entity/multimedia_item.dart';
import 'package:skystream/core/extensions/base_provider.dart';
import 'package:skystream/features/explore/data/explore_language_provider.dart';
import 'package:skystream/features/explore/presentation/controllers/view_all_controller.dart';
import 'package:skystream/features/explore/presentation/view_all_screen.dart';

class _FixedLanguage extends Language {
  @override
  String build() => 'en';
}

MultimediaItem _item(String id) =>
    MultimediaItem(title: id, url: 'https://site.test/$id', posterUrl: '');

List<String> _titles(ViewAllState state) => [
  for (final item in state.items) item.title,
];

/// "View more" on a provider's home row (upstream #170): page 1 is what Home
/// showed, and later pages come from the provider while it says there are any.
void main() {
  late ProviderContainer container;
  const category = ViewAllCategory.providerContent;

  setUp(() {
    container = ProviderContainer(
      overrides: [languageProvider.overrideWith(_FixedLanguage.new)],
    );
  });
  tearDown(() => container.dispose());

  ViewAllController controller() {
    // Held, as the screen holds it, so the auto-dispose family stays alive.
    container.listen(viewAllControllerProvider(category), (_, _) {});
    return container.read(viewAllControllerProvider(category).notifier);
  }

  ViewAllState state() => container.read(viewAllControllerProvider(category));

  test('asks for page 2 and on, and stops when the plugin has no more', () async {
    final asked = <int>[];
    controller().init(
      [_item('a'), _item('b')],
      loadPage: (page) async {
        asked.add(page);
        return HomeSectionPage(
          items: [_item('p$page')],
          hasNext: page < 3,
        );
      },
    );
    expect(state().hasMore, isTrue);

    await controller().fetchNextPage();
    await controller().fetchNextPage();
    expect(state().hasMore, isFalse);
    await controller().fetchNextPage();

    expect(asked, <int>[2, 3]);
    expect(_titles(state()), <String>['a', 'b', 'p2', 'p3']);
  });

  test('a row whose provider cannot page shows only what Home showed', () async {
    controller().init([_item('a')]);
    expect(state().hasMore, isFalse);
    await controller().fetchNextPage();
    expect(_titles(state()), <String>['a']);
  });

  test('a page of nothing new ends the list, even if it claims more', () async {
    var calls = 0;
    controller().init(
      [_item('a')],
      // A plugin that ignores the page number: page 1 again, forever.
      loadPage: (_) async {
        calls++;
        return HomeSectionPage(items: [_item('a')], hasNext: true);
      },
    );
    await controller().fetchNextPage();
    await controller().fetchNextPage();
    expect(calls, 1);
    expect(state().hasMore, isFalse);
    expect(_titles(state()), <String>['a']);
  });

  test('a failed page ends the list instead of being fetched again', () async {
    var calls = 0;
    controller().init(
      [_item('a')],
      loadPage: (_) async {
        calls++;
        throw Exception('offline');
      },
    );
    await controller().fetchNextPage();
    await controller().fetchNextPage();
    expect(calls, 1);
    expect(state().isLoading, isFalse);
    expect(state().hasMore, isFalse);
    expect(_titles(state()), <String>['a']);
  });
}
