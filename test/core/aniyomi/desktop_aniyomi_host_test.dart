/// The desktop engine host against a fake sidecar: the framing regression the
/// real engine exposed (responses carrying string ids) and the id-less event
/// routing, without needing a JVM in the test.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/aniyomi/aniyomi_engine_host_desktop.dart';

void main() {
  late Directory dataDir;

  setUp(() {
    dataDir = Directory.systemTemp.createTempSync('aniyomi-host-test');
  });

  tearDown(() {
    try {
      dataDir.deleteSync(recursive: true);
    } catch (_) {
      // Already gone.
    }
  });

  DesktopAniyomiEngineHost host() => DesktopAniyomiEngineHost(
    java: 'test/fixtures/fake_aniyomi_jvm.sh',
    dataDir: dataDir.path,
  );

  test('matches string request ids and routes id-less events', () async {
    final engine = host();
    final events = <Map<String, dynamic>>[];
    final subscription = engine.events.listen(events.add);

    // The sidecar answers {"id":"1"} — a string — and the host must still
    // complete this call instead of hanging forever.
    expect(await engine.loadJar('https://example.com/x.apk'), 1);

    final providers = await engine.listProviders('https://example.com/x.apk');
    expect(providers.single['name'], 'FakeProvider');

    final home = await engine.uiAction(1, 0, 'home');
    expect((home['sections'] as List).length, 1);

    await pumpEventQueue();
    expect(events.map((e) => e['event']), contains('jarLoaded'));

    await engine.dispose();
    await subscription.cancel();
  });

  test('surfaces engine errors with the unavailable prefix', () async {
    final engine = host();
    await expectLater(
      engine.uiAction(1, 0, 'no-such-action'),
      throwsA(
        predicate(
          (e) => '$e'.contains('Aniyomi engine unavailable') &&
              '$e'.contains('unknown action'),
        ),
      ),
    );
    await engine.dispose();
  });
}
