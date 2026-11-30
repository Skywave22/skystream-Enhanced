/// Compile check for the Aniyomi extensions screen.
///
/// The repository tests import the core Aniyomi files; this pulls the page
/// itself in the way `compile_smoke_test` pulls in the rest of the app, so a
/// missing import or a renamed l10n getter fails here in seconds instead of
/// in a platform build.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/aniyomi/presentation/aniyomi_extension_page.dart';

void main() {
  test('the Aniyomi extensions screen compiles', () {
    expect(AniyomiExtensionPage, isNotNull);
  });
}
