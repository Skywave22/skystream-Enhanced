import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A key written twice in one ARB is not an error to JSON or to gen-l10n:
/// the last one silently wins, and every screen using the first one shows
/// the second one's words. This catches it here instead.
void main() {
  test('no ARB file declares a key twice', () {
    final key = RegExp(r'^  "([^"]+)":', multiLine: true);
    final duplicates = <String>[];
    final files = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.arb'));
    for (final file in files) {
      final seen = <String>{};
      for (final match in key.allMatches(file.readAsStringSync())) {
        final name = match.group(1)!;
        if (!seen.add(name)) {
          duplicates.add('${file.uri.pathSegments.last}: $name');
        }
      }
    }
    expect(duplicates, isEmpty);
  });
}
