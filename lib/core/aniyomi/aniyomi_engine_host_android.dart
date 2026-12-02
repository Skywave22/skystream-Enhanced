/// Android implementation of [AniyomiEngineHost]: talks to the JVM engine
/// running in-process over a Flutter `MethodChannel`.
///
/// The Kotlin side lives in `MainActivity` and registers a handler on channel
/// `dev.akash.skystream/aniyomi`.  Until it does, every call surfaces as a
/// clear error instead of a crash.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:flutter/services.dart';

import 'aniyomi_engine_host.dart';

/// The channel the Android engine host listens on, matched by MainActivity.
const _kChannel = 'dev.akash.skystream/aniyomi';
const _kEventsChannel = 'dev.akash.skystream/aniyomi/events';

/// Android engine host: every call crosses the MethodChannel to Kotlin code.
class AndroidAniyomiEngineHost implements AniyomiEngineHost {
  AndroidAniyomiEngineHost() {
    _eventChannel.receiveBroadcastStream().listen(
      _onEvent,
      onError: (Object error, StackTrace? stack) {
        if (kDebugMode) {
          debugPrint('[Aniyomi] Android event channel error: $error');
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
        event is Map<String, dynamic>
            ? event
            : Map<String, dynamic>.from(event),
      );
    } catch (error) {
      if (kDebugMode)
        debugPrint('[Aniyomi] discarding a malformed event: $error');
    }
  }

  /// Converts a `PlatformException` into a clear, non-crashing failure.
  ///
  /// The native side is not yet implemented, so MethodChannel calls throw.
  /// Rather than crash the extension page, we surface the failure as a typed
  /// error the repository layer can record and show.
  static Never _fail(Object error, String what) {
    if (kDebugMode) {
      debugPrint('[Aniyomi] Android $what failed: $error');
    }
    // The engine answering with an error means it is running: say what the
    // extension did, not that the engine is gone. Only a transport failure
    // (no handler on the channel) makes it unavailable.
    if (error is PlatformException && error.code == 'aniyomi') {
      throw Exception('Aniyomi $what failed: ${error.message}');
    }
    throw Exception('Aniyomi engine unavailable: $what ($error)');
  }

  @override
  Future<int> loadJar(String jarUrl) async {
    try {
      final result = await _channel.invokeMethod<int>('loadJar', {
        'jarUrl': jarUrl,
      });
      if (result == null) {
        _fail(
          StateError('the engine returned no channel for $jarUrl'),
          'loadJar',
        );
      }
      return result;
    } on Exception catch (e) {
      _fail(e, 'loadJar');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> listProviders(String jarUrl) async {
    try {
      final result = await _channel.invokeMethod<List<Object?>>(
        'listProviders',
        {'jarUrl': jarUrl},
      );
      return (result ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map((e) => Map<String, dynamic>.from(e.cast<Object?, Object?>()))
          .toList();
    } on Exception catch (e) {
      _fail(e, 'listProviders');
    }
  }

  @override
  Future<void> openSource(int sourceId, int node) async {
    try {
      await _channel.invokeMethod<void>('openSource', {
        'sourceId': sourceId,
        'node': node,
      });
    } on Exception catch (e) {
      _fail(e, 'openSource');
    }
  }

  @override
  Future<Map<String, dynamic>> uiAction(
    int session,
    int node,
    String action, [
    Object? value,
    String? sourceName,
    String? sourceLang,
  ]) async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'uiAction',
        {
          'session': session,
          'node': node,
          'action': action,
          'value': value,
          'sourceName': sourceName,
          'sourceLang': sourceLang,
        },
      );
      return Map<String, dynamic>.from(
        result?.cast<Object?, Object?>() ?? const {},
      );
    } on Exception catch (e) {
      _fail(e, 'uiAction');
    }
  }

  @override
  Future<void> navigate(int page, Map<String, dynamic> details) async {
    try {
      await _channel.invokeMethod<void>('navigate', {
        'page': page,
        'details': details,
      });
    } on Exception catch (e) {
      _fail(e, 'navigate');
    }
  }

  @override
  Future<void> closeUi(int session, {bool force = false}) async {
    try {
      await _channel.invokeMethod<void>('closeUi', {
        'session': session,
        'force': force,
      });
    } on Exception catch (e) {
      _fail(e, 'closeUi');
    }
  }

  @override
  Future<void> download(String jarUrl, Map<String, dynamic> item) async {
    try {
      await _channel.invokeMethod<void>('download', {
        'jarUrl': jarUrl,
        'item': item,
      });
    } on Exception catch (e) {
      _fail(e, 'download');
    }
  }

  @override
  Future<void> typeText(int session, int node, String text) async {
    try {
      await _channel.invokeMethod<void>('typeText', {
        'session': session,
        'node': node,
        'text': text,
      });
    } on Exception catch (e) {
      _fail(e, 'typeText');
    }
  }

  @override
  Future<void> unloadJar(String jarUrl) async {
    try {
      await _channel.invokeMethod<void>('unloadJar', {'jarUrl': jarUrl});
    } on Exception catch (e) {
      _fail(e, 'unloadJar');
    }
  }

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
