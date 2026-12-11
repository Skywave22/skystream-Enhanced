/// iOS implementation of [AniyomiEngineHost]: talks to the embedded VM engine
/// over a Flutter `MethodChannel`.
///
/// `Cs3EnginePlugin.m` (which owns the one JVM the app runs) registers the
/// handler on channel `dev.akash.skystream/aniyomi` and feeds its events
/// channel, with the same method names and shapes as Android's
/// `AniyomiEngineChannel.kt`. A channel with no handler surfaces as a clear
/// error instead of a crash.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:flutter/services.dart';

import '../cloudstream/cloudstream_engine.dart' show CloudStreamPaths;
import 'aniyomi_engine_host.dart';

/// The channel the iOS engine host listens on, matched by AppDelegate.
const _kChannel = 'dev.akash.skystream/aniyomi';
const _kEventsChannel = 'dev.akash.skystream/aniyomi/events';

/// iOS engine host: every call crosses the MethodChannel to Swift code.
class IosAniyomiEngineHost implements AniyomiEngineHost {
  IosAniyomiEngineHost() {
    _eventChannel.receiveBroadcastStream().listen(
      _onEvent,
      onError: (Object error, StackTrace? stack) {
        if (kDebugMode) {
          debugPrint('[Aniyomi] iOS event channel error: $error');
        }
      },
      cancelOnError: false,
    );
  }

  final _channel = const MethodChannel(_kChannel);
  final _eventChannel = const EventChannel(_kEventsChannel);

  final _eventController = StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> get events => _eventController.stream;

  void _onEvent(dynamic event) {
    // The codec hands events over as `Map<Object?, Object?>`, never as
    // `Map<String, dynamic>`: without the conversion every event was dropped
    // here before the repository could see it.
    if (event is! Map) return;
    try {
      _eventController.add(
        event is Map<String, dynamic> ? event : Map<String, dynamic>.from(event),
      );
    } catch (error) {
      if (kDebugMode) debugPrint('[Aniyomi] discarding a malformed event: $error');
    }
  }

  /// Converts a `PlatformException` into a clear, non-crashing failure.
  ///
  /// Rather than crash the extension page, we surface the failure as a typed
  /// error the repository layer can record and show.
  static Never _fail(Object error, String what) {
    if (kDebugMode) {
      debugPrint('[Aniyomi] iOS $what failed: $error');
    }
    // The engine answering with an error means it is running: say what the
    // extension did, not that the engine is gone. Only a transport failure
    // (no handler on the channel) makes it unavailable.
    if (error is PlatformException && error.code == 'aniyomi') {
      throw Exception('Aniyomi $what failed: ${error.message}');
    }
    throw Exception('Aniyomi engine unavailable: $what ($error)');
  }

  /// One channel call with the engine's data dir attached — the native side
  /// roots the engine there, exactly as the CloudStream channel's `call` does.
  Future<T?> _invoke<T>(String method, [Map<String, Object?> args = const {}]) async {
    try {
      final dataDir = (await CloudStreamPaths.engine()).path;
      return await _channel.invokeMethod<T>(method, {...args, 'dataDir': dataDir});
    } on Exception catch (e) {
      return _fail(e, method);
    }
  }

  @override
  Future<int> loadJar(String jarUrl) async {
    final result = await _invoke<int>('loadJar', {'jarUrl': jarUrl});
    if (result == null || result == 0) {
      _fail(StateError('the engine returned no channel for $jarUrl'), 'loadJar');
    }
    return result;
  }

  @override
  Future<List<Map<String, dynamic>>> listProviders(String jarUrl) async {
    final result = await _invoke<List<Object?>>('listProviders', {'jarUrl': jarUrl});
    return (result ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map((e) => Map<String, dynamic>.from(e.cast<Object?, Object?>()))
        .toList();
  }

  @override
  Future<void> openSource(int sourceId, int node) =>
      _invoke<void>('openSource', {'sourceId': sourceId, 'node': node});

  @override
  Future<Map<String, dynamic>> uiAction(
    int session,
    int node,
    String action, [
    Object? value,
    String? sourceName,
    String? sourceLang,
  ]) async {
    final result = await _invoke<Map<Object?, Object?>>('uiAction', {
      'session': session,
      'node': node,
      'action': action,
      'value': value,
      'sourceName': sourceName,
      'sourceLang': sourceLang,
    });
    return Map<String, dynamic>.from(result?.cast<Object?, Object?>() ?? const {});
  }

  @override
  Future<void> navigate(int page, Map<String, dynamic> details) =>
      _invoke<void>('navigate', {'page': page, 'details': details});

  @override
  Future<void> closeUi(int session, {bool force = false}) =>
      _invoke<void>('closeUi', {'session': session, 'force': force});

  @override
  Future<void> download(String jarUrl, Map<String, dynamic> item) =>
      _invoke<void>('download', {'jarUrl': jarUrl, 'item': item});

  @override
  Future<void> typeText(int session, int node, String text) =>
      _invoke<void>('typeText', {'session': session, 'node': node, 'text': text});

  @override
  Future<void> unloadJar(String jarUrl, {bool forget = false}) =>
      _invoke<void>('unloadJar', {'jarUrl': jarUrl, 'forget': forget});

  @override
  Future<void> dispose() async {
    try {
      await _channel.invokeMethod<void>('dispose');
    } on PlatformException catch (_) {
      // Best effort: the native side may already be gone.
    }
    await _eventController.close();
  }
}
