import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/aniyomi/aniyomi_repository.dart';
import 'package:skystream/core/cloudstream/cloudstream_provider.dart';
import 'package:skystream/core/seanime/seanime_provider.dart';
import 'package:skystream/core/vega/vega_provider.dart';
import 'package:skystream/features/search/presentation/search_sources.dart';
import 'package:skystream/features/search/presentation/widgets/search_source_tag.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The tag naming a search section's system.
void main() {
  testWidgets('names each system', (tester) async {
    for (final (kind, label) in [
      (SearchSourceKind.skystream, 'SkyStream'),
      (SearchSourceKind.cloudstream, 'CloudStream'),
      (SearchSourceKind.stremio, 'Stremio'),
      (SearchSourceKind.nuvio, 'Nuvio'),
      (SearchSourceKind.aniyomi, 'Aniyomi'),
      (SearchSourceKind.vega, 'Vega'),
      (SearchSourceKind.seanime, 'Seanime'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: Center(child: SearchSourceTag(kind))),
        ),
      );
      expect(find.text(label), findsOneWidget, reason: '$kind');
    }
  });

  test("an extension's section is tagged by its provider id", () {
    expect(
      searchSourceKindOf('com.example.plugin'),
      SearchSourceKind.skystream,
    );
    expect(
      searchSourceKindOf(CloudStreamProvider.idFor('repo/plugin', 'Site')),
      SearchSourceKind.cloudstream,
    );
    expect(
      searchSourceKindOf(AniyomiProvider.idFor('ext', 'Site')),
      SearchSourceKind.aniyomi,
    );
    expect(
      searchSourceKindOf(VegaProvider.idFor('Zenda-Cross', 'vega')),
      SearchSourceKind.vega,
    );
    expect(
      searchSourceKindOf(SeanimeProvider.idFor('animepahe')),
      SearchSourceKind.seanime,
    );
  });
}
