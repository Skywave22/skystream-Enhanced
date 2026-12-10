/// A rejection is reported only if it is still unhandled once the engine's
/// job queue drains, as browsers and Node do. Code that awaits a call which
/// already failed attaches its handler a job later; reporting at the moment of
/// rejection filled the log with "unhandled promise rejection" for errors the
/// provider caught.
library;

import 'dart:io';

import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The engine's QuickJS is native; CI builds it for the host tests.
  final engine = Platform.environment['LIBQUICKJSC_TEST_PATH'];

  test(
    'only a rejection nothing handles is reported',
    () {
      final reported = <String>[];
      final runtime = QuickJsRuntime2(
        hostPromiseRejectionHandler: (reason) => reported.add('$reason'),
      );
      addTearDown(runtime.dispose);

      runtime.evaluate('''
        async function fails() { throw new Error('caught'); }
        (async () => { try { await fails(); } catch (e) {} })();
        fails().then(null, () => {});
        Promise.reject(new Error('lost'));
        // Not the rejection itself as the script's value, which evaluate
        // takes up and so handles.
        0;
      ''');
      runtime.executePendingJob();

      expect(reported, hasLength(1));
      expect(reported.single, contains('lost'));
    },
    skip: engine == null || !File(engine).existsSync()
        ? 'needs the QuickJS engine (LIBQUICKJSC_TEST_PATH)'
        : false,
  );
}
