/// The desktop host against the real engine JVM: spawn, classpath, protocol
/// and framing, end to end. Skipped unless `ANIYOMI_E2E_APK` names an
/// extension APK on disk (CI has none) — run locally with
///
///   ANIYOMI_E2E_APK=/path/to/ext.apk flutter test \
///     test/core/aniyomi/desktop_aniyomi_e2e_test.dart
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/aniyomi/aniyomi_engine_host_desktop.dart';

void main() {
  final apk = Platform.environment['ANIYOMI_E2E_APK'];
  final java = Platform.environment['CS3_JAVA'];

  test(
    'real JVM: loadJar → listProviders → home',
    skip: apk == null || !File(apk).existsSync()
        ? 'set ANIYOMI_E2E_APK to an extension APK'
        : false,
    () async {
      // Serve the APK over http like production (the engine fetches jarUrls).
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        request.response.headers.contentType = ContentType.binary;
        await request.response.addStream(File(apk!).openRead());
        await request.response.close();
      });
      final jarUrl = 'http://127.0.0.1:${server.port}/extension.apk';

      final dataDir = Directory.systemTemp.createTempSync('aniyomi-e2e');
      final engine = DesktopAniyomiEngineHost(
        java: java,
        assetsDir: 'packages/cs3_engine/assets',
        dataDir: dataDir.path,
      );
      try {
        final channel = await engine.loadJar(jarUrl);
        expect(channel, greaterThan(0));

        final providers = await engine.listProviders(jarUrl);
        expect(providers, isNotEmpty);
        expect(providers.first['name'], isNotEmpty);

        final home = await engine.uiAction(channel, 0, 'home');
        final sections = (home['sections'] as List).cast<Map<String, dynamic>>();
        expect(sections, isNotEmpty);
        // Real content, not just a shaped response: at least one section
        // carries items (site-side outages would fail this).
        expect(
          sections.any((s) => ((s['items'] as List?) ?? []).isNotEmpty),
          isTrue,
          reason: 'home came back with no items: $home',
        );
      } finally {
        await engine.dispose();
        await server.close(force: true);
        try {
          dataDir.deleteSync(recursive: true);
        } catch (_) {
          // Already gone.
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
