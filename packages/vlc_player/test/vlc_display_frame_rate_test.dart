import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vlc_player/vlc_player.dart';

/// A television's refresh rate for another engine's video (libmpv).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('vlc_player');

  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(methods, null));

  test('asks for a rate under a policy, then hands the display back', () async {
    await VlcDisplayFrameRate.match(23.976, VlcFrameRateMatch.seamless);
    await VlcDisplayFrameRate.release();
    expect(calls.map((c) => c.method), [
      'matchDisplayFrameRate',
      'releaseDisplayFrameRate',
    ]);
    expect(calls.first.arguments, {'frameRate': 23.976, 'policy': 'seamless'});
  });
}
