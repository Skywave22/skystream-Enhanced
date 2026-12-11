/// Desktop implementation of [AniyomiEngineHost] (macOS, Windows, Linux):
/// a `java` sidecar process speaking the engine's JSON protocol over stdio.
///
/// The JVM half is `dev.akash.skystream.aniyomi.jvm.AniyomiMainKt` (built by
/// `packages/cs3_engine/engine`'s `:engine-jvm:dist`): it loads Aniyomi
/// extension APKs (dex → jar, child-first classloading) and answers one JSON
/// request per stdin line. Responses carry the request's `id`; events arrive
/// between them as id-less lines — the same framing CloudStream's own desktop
/// sidecar uses, so both processes are driven the same way here.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cs3_engine/cs3_engine.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

import '../cloudstream/cloudstream_engine.dart' show CloudStreamPaths;
import 'aniyomi_engine_host.dart';

/// Desktop engine host: every call crosses stdin/stdout of the sidecar.
class DesktopAniyomiEngineHost implements AniyomiEngineHost {
  /// [java], [assetsDir] and [dataDir] default to the packaged runtime and the
  /// app's engine directory; the tests point them at a fake sidecar, or at the
  /// real jars with an extension APK at hand.
  DesktopAniyomiEngineHost({String? java, String? assetsDir, String? dataDir})
    : _java = java,
      _assetsDir = assetsDir,
      _dataDir = dataDir;

  final String? _java;
  final String? _assetsDir;
  final String? _dataDir;

  /// Started on first use, once: the sidecar's data dir lives beside the
  /// CloudStream engine's (`…/extensions/cloudstream/engine/aniyomi`), so the
  /// converted-jar cache and trust store survive restarts.
  late final Future<_AniyomiSidecar> _starting = _start();

  final _eventController = StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> get events => _eventController.stream;

  Future<_AniyomiSidecar> _start() async {
    final dataDir =
        _dataDir ??
        '${(await CloudStreamPaths.engine()).path}${Platform.pathSeparator}aniyomi';
    await Directory(dataDir).create(recursive: true);
    final executable = await Cs3Engine.desktopJava(dataDir, java: _java);
    final classpath =
        '${_assetsDir ?? Cs3Engine.engineAssetsDir}'
        '${Platform.pathSeparator}engine${Platform.pathSeparator}*';
    try {
      // Same detached-on-Linux rule as the CloudStream sidecar: while Dart
      // waits on a child it started, it collects any child of the app that
      // ends, which starves libVLC's helper (see _SidecarTransport._detached).
      final detached = Platform.isLinux;
      final process = await Process.start(
        executable,
        [
          '-cp',
          classpath,
          'dev.akash.skystream.aniyomi.jvm.AniyomiMainKt',
          '--stdio',
          dataDir,
        ],
        mode: detached
            ? ProcessStartMode.detachedWithStdio
            : ProcessStartMode.normal,
      );
      return _AniyomiSidecar(process, _eventController, detached: detached);
    } on ProcessException catch (e) {
      throw StateError(
        'Aniyomi engine unavailable: extensions need Java 17 or newer, which '
        'could not be started ($executable): ${e.message}',
      );
    }
  }

  Future<Object?> _call(
    String method, [
    Map<String, Object?> params = const {},
  ]) async {
    final sidecar = await _starting;
    return sidecar.request(method, params);
  }

  @override
  Future<int> loadJar(String jarUrl) async {
    final channel = await _call('loadJar', {'jarUrl': jarUrl});
    if (channel is! int) {
      throw StateError('the engine returned no channel for $jarUrl ($channel)');
    }
    return channel;
  }

  @override
  Future<List<Map<String, dynamic>>> listProviders(String jarUrl) async {
    final result = await _call('listProviders', {'jarUrl': jarUrl});
    return (result as List<dynamic>? ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Future<void> openSource(int sourceId, int node) =>
      _call('openSource', {'sourceId': sourceId, 'node': node});

  @override
  Future<Map<String, dynamic>> uiAction(
    int session,
    int node,
    String action, [
    Object? value,
    String? sourceName,
    String? sourceLang,
  ]) async {
    final result = await _call('uiAction', {
      'session': session,
      'node': node,
      'action': action,
      'value': value,
      'sourceName': sourceName,
      'sourceLang': sourceLang,
    });
    return result is Map<String, dynamic> ? result : const {};
  }

  @override
  Future<void> navigate(int page, Map<String, dynamic> details) =>
      _call('navigate', {'page': page, 'details': details});

  @override
  Future<void> closeUi(int session, {bool force = false}) =>
      _call('closeUi', {'session': session, 'force': force});

  @override
  Future<void> download(String jarUrl, Map<String, dynamic> item) =>
      _call('download', {'jarUrl': jarUrl, 'item': item});

  @override
  Future<void> typeText(int session, int node, String text) =>
      _call('typeText', {'session': session, 'node': node, 'text': text});

  @override
  Future<void> unloadJar(String jarUrl, {bool forget = false}) =>
      _call('unloadJar', {'jarUrl': jarUrl, 'forget': forget});

  @override
  Future<void> dispose() async {
    _AniyomiSidecar? sidecar;
    try {
      sidecar = await _starting;
      await sidecar
          .request('dispose', const {})
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // Never started, already gone, or failed to answer: closing is enough.
    }
    await sidecar?.close();
    await _eventController.close();
  }
}

/// One sidecar process: JSON lines in, JSON lines out, events on [events].
class _AniyomiSidecar {
  _AniyomiSidecar(this._process, this._events, {required bool detached}) {
    final output = Completer<void>();
    _process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(_onLine, onDone: output.complete);
    _process.stderr.transform(const Utf8Decoder(allowMalformed: true)).listen((
      text,
    ) {
      if (_stderr.length > 64 * 1024) {
        final tail = _stderr.toString().substring(_stderr.length - 16 * 1024);
        _stderr
          ..clear()
          ..write(tail);
      }
      _stderr.write(text);
    });
    _process.stdin.done.catchError((Object _) {});
    _gone = detached
        ? output.future.then((_) => null)
        : _process.exitCode.then<int?>((code) => code);
    _gone.then((code) {
      final tail = _stderr
          .toString()
          .split('\n')
          .reversed
          .take(20)
          .toList()
          .reversed
          .join('\n');
      final error = _exitError = StateError(
        'Aniyomi engine exited${code == null ? '' : ' with code $code'}:\n$tail',
      );
      if (kDebugMode && tail.isNotEmpty) {
        debugPrint('[Aniyomi] sidecar stderr tail:\n$tail');
      }
      for (final pending in _pending.values) {
        pending.completeError(error);
      }
      _pending.clear();
    });
  }

  final Process _process;
  final StreamController<Map<String, dynamic>> _events;
  final _pending = <int, Completer<Object?>>{};
  final _stderr = StringBuffer();
  late final Future<int?> _gone;
  StateError? _exitError;
  int _nextId = 0;
  bool _closing = false;

  /// Sends one request and returns its `result`, or throws the engine's error.
  Future<Object?> request(String method, Map<String, Object?> params) async {
    final exited = _exitError;
    if (exited != null) throw exited;
    if (_closing) throw StateError('the Aniyomi engine was disposed');
    final id = ++_nextId;
    final completer = _pending[id] = Completer<Object?>();
    try {
      _process.stdin.writeln(
        jsonEncode({'id': id, 'method': method, 'params': params}),
      );
    } catch (error) {
      _pending.remove(id);
      throw StateError('the Aniyomi engine is not accepting requests: $error');
    }
    return completer.future;
  }

  void _onLine(String line) {
    final Object? message;
    try {
      message = jsonDecode(line);
    } on FormatException {
      // Not a protocol message (native code or the JVM writing to stdout).
      _stderr.writeln(line);
      return;
    }
    if (message is! Map<String, dynamic>) return;
    // Events arrive between responses and carry no request id.
    if (!message.containsKey('id')) {
      if (!_events.isClosed) _events.add(message);
      return;
    }
    // The sidecar echoes the request's id. It arrives as a JSON number in
    // current builds and as a string in older ones; both must find their waiter.
    final rawId = message['id'];
    final id = rawId is int ? rawId : int.tryParse('$rawId');
    if (id == null) return;
    final completer = _pending.remove(id);
    if (completer == null) return;
    final error = message['error'] as Map<String, dynamic>?;
    if (error != null) {
      final type = error['type'] as String? ?? 'error';
      final text = error['message'] as String? ?? '';
      completer.completeError(
        Exception('Aniyomi engine unavailable: $type: $text'),
      );
    } else {
      completer.complete(message['result']);
    }
  }

  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    try {
      await _process.stdin.close();
    } catch (_) {
      // Already gone.
    }
    try {
      await _gone.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      _process.kill();
      await _gone.timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          _process.kill(ProcessSignal.sigkill);
          return -1;
        },
      );
    }
  }
}
