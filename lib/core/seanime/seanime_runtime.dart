import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../network/clearance/clearance.dart';
import '../nuvio/data/nuvio_engine.dart';
import '../nuvio/data/nuvio_isolate_pool.dart';
import '../nuvio/data/nuvio_runtime.dart';
import 'seanime_js.dart';

/// What an extension keeps between calls: its `$store`, which of a site's
/// titles each AniList entry was matched to, and the cookies its sites set.
class SeanimeExtensionState {
  const SeanimeExtensionState({
    this.store = const {},
    this.matches = const {},
    this.cookies = const {},
  });

  final Map<String, dynamic> store;

  /// `<AniList id>|sub` or `|dub` → the extension's id for that title, so a
  /// title is searched for once rather than on every episode.
  final Map<String, String> matches;
  final Map<String, Map<String, String>> cookies;

  /// Most an extension may keep, as JSON; over it nothing new is kept.
  static const int maxBytes = 512 * 1024;

  /// Most matches kept: the oldest go first.
  static const int maxMatches = 400;

  SeanimeExtensionState copyWith({
    Map<String, dynamic>? store,
    Map<String, String>? matches,
    Map<String, Map<String, String>>? cookies,
  }) => SeanimeExtensionState(
    store: store ?? this.store,
    matches: matches ?? this.matches,
    cookies: cookies ?? this.cookies,
  );

  /// [found] added to the matches, the oldest dropped past [maxMatches].
  SeanimeExtensionState withMatches(Map<String, String> found) {
    if (found.isEmpty) return this;
    final next = {...matches}
      ..removeWhere((key, _) => found.containsKey(key))
      ..addAll(found);
    while (next.length > maxMatches) {
      next.remove(next.keys.first);
    }
    return copyWith(matches: next);
  }

  Map<String, dynamic> toJson() => {
    'store': store,
    'matches': matches,
    'cookies': cookies,
  };

  static SeanimeExtensionState fromJson(Object? json) {
    if (json is! Map) return const SeanimeExtensionState();
    return SeanimeExtensionState(
      store: json['store'] is Map
          ? Map<String, dynamic>.from(json['store'] as Map)
          : const {},
      matches: {
        if (json['matches'] is Map)
          for (final e in (json['matches'] as Map).entries)
            e.key.toString(): e.value.toString(),
      },
      cookies: NuvioEngineRequest.cookieJarFrom(json['cookies']),
    );
  }
}

/// One call's outcome: its value or error, and the state after it — kept
/// either way, since a call that failed may have been handed a cookie.
class SeanimeRunResult {
  const SeanimeRunResult({this.value, required this.state, this.error});
  final Object? value;
  final SeanimeExtensionState state;
  final String? error;

  Object? get valueOrThrow {
    final error = this.error;
    if (error != null) throw SeanimeRuntimeException(error);
    return value;
  }
}

class SeanimeRuntimeException implements Exception {
  const SeanimeRuntimeException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Runs Seanime extensions on the Nuvio engine: QuickJS in worker isolates,
/// the app's DOM behind `LoadDoc`, and the app's browser for bot checks.
class SeanimeRuntime {
  SeanimeRuntime({NuvioIsolatePool? pool, Future<String> Function()? stripper})
    : _pool =
          pool ?? NuvioIsolatePool(size: 2, broker: NuvioRuntime.answerWithApp),
      _stripper = stripper;

  final NuvioIsolatePool _pool;

  /// The TypeScript stripper's code (sucrase), read when first needed.
  final Future<String> Function()? _stripper;
  Future<String>? _stripperCode;

  /// An episode's sources take a search, an episode list and one call per
  /// server, most of them over pages behind bot checks.
  static const Duration defaultTimeout = Duration(seconds: 90);

  void dispose() => _pool.dispose();

  /// Runs [op] (see [seanimeInvoke]) on [code], a payload already in
  /// JavaScript, with the person's [prefs].
  Future<SeanimeRunResult> run({
    required String code,
    required String extensionId,
    required String op,
    Map<String, dynamic> args = const {},
    Map<String, String> prefs = const {},
    SeanimeExtensionState state = const SeanimeExtensionState(),
    Duration timeout = defaultTimeout,
    bool personWaiting = false,
  }) async {
    final raw = await _pool.execute(
      NuvioEngineRequest(
        code: seanimeModule(withPreferences(code, prefs)),
        scraperId: extensionId,
        scraperName: extensionId,
        mode: 'script',
        prelude: seanimePrelude(prefs: prefs, store: state.store),
        script: seanimeInvoke(op, {
          ...args,
          if (op != 'call') 'matches': state.matches,
        }),
        cookieJar: state.cookies,
        timeoutMs: timeout.inMilliseconds,
        source: 'seanime:$extensionId',
        personWaiting: personWaiting,
        grants: NuvioRuntime.runGrants(Clearance.instance),
      ),
    );
    return parseResult(raw, previous: state);
  }

  /// [payload] with Seanime's `{{name}}` placeholders filled from [prefs],
  /// as Seanime fills them before it loads the payload.
  @visibleForTesting
  static String withPreferences(String payload, Map<String, String> prefs) {
    var out = payload;
    for (final entry in prefs.entries) {
      out = out.replaceAll('{{${entry.key}}}', entry.value);
    }
    return out;
  }

  /// [source] with its TypeScript types taken out, so QuickJS can run it.
  Future<String> stripTypes(String source) async {
    final stripper = _stripper;
    if (stripper == null) {
      throw const SeanimeRuntimeException('TypeScript is not supported here');
    }
    final code = await (_stripperCode ??= stripper());
    final raw = await _pool.execute(
      NuvioEngineRequest(
        code: code,
        scraperId: 'seanime-typescript',
        scraperName: 'seanime-typescript',
        mode: 'script',
        script:
            '(function () {\n'
            '  var doc;\n'
            '  try { doc = { result: globalThis.__seanimeStripTypes(${jsonEncode(source)}) }; }\n'
            '  catch (e) { doc = { error: (e && e.message) ? String(e.message) : String(e) }; }\n'
            '  __nuvio_result(JSON.stringify(doc));\n'
            '})();\n',
        timeoutMs: 30000,
      ),
    );
    final decoded = _decode(raw);
    final result = decoded?['result'];
    if (result is String && result.trim().isNotEmpty) return result;
    throw SeanimeRuntimeException(
      'The TypeScript could not be read: ${decoded?['error'] ?? 'no result'}',
    );
  }

  static Map<String, dynamic>? _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  /// [raw]'s value or error, and the state it reports in place of
  /// [previous]; a run that timed out or broke reports none, and keeps it.
  @visibleForTesting
  static SeanimeRunResult parseResult(
    String raw, {
    SeanimeExtensionState previous = const SeanimeExtensionState(),
  }) {
    final doc = _decode(raw);
    if (doc == null) {
      return SeanimeRunResult(
        state: previous,
        error: 'The extension returned an unreadable result',
      );
    }
    final next = previous.copyWith(
      store: doc['store'] is Map
          ? Map<String, dynamic>.from(doc['store'] as Map)
          : null,
      cookies: doc['cookies'] is Map
          ? NuvioEngineRequest.cookieJarFrom(doc['cookies'])
          : null,
    );
    final kept = jsonEncode(next.toJson()).length <=
            SeanimeExtensionState.maxBytes
        ? next
        : previous;
    return SeanimeRunResult(
      value: doc['result'],
      state: kept,
      error: doc['error']?.toString(),
    );
  }
}
