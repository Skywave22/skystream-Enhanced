import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../network/clearance/clearance.dart';
import '../nuvio/data/nuvio_engine.dart';
import '../nuvio/data/nuvio_isolate_pool.dart';
import '../nuvio/data/nuvio_runtime.dart';
import 'vega_js.dart';

/// What a provider keeps between calls: its `providerGlobal`, its kvStore,
/// and the cookies the sites it reached set (vega-app keeps one jar per
/// source; here it is one per provider, which never shares less).
class VegaProviderState {
  const VegaProviderState({
    this.state = const {},
    this.kv = const {},
    this.cookies = const {},
  });

  final Map<String, dynamic> state;
  final Map<String, dynamic> kv;
  final Map<String, Map<String, String>> cookies;

  /// Most a provider may keep, as JSON: a provider that stores without
  /// bound must not grow the app's data, and over it nothing is kept.
  static const int maxBytes = 512 * 1024;

  Map<String, dynamic> toJson() => {
    'state': state,
    'kv': kv,
    'cookies': cookies,
  };

  static VegaProviderState fromJson(Object? json) {
    if (json is! Map) return const VegaProviderState();
    Map<String, dynamic> map(Object? raw) =>
        raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return VegaProviderState(
      state: map(json['state']),
      kv: map(json['kv']),
      cookies: NuvioEngineRequest.cookieJarFrom(json['cookies']),
    );
  }
}

/// One call's outcome: its value or error, and the provider's state after
/// it — kept either way, since a call that failed may still have been handed
/// the cookie its retry needs.
class VegaRunResult {
  const VegaRunResult({this.value, required this.state, this.error});
  final Object? value;
  final VegaProviderState state;
  final String? error;

  /// [value], or the call's error thrown.
  Object? get valueOrThrow {
    final error = this.error;
    if (error != null) throw VegaRuntimeException(error);
    return value;
  }
}

class VegaRuntimeException implements Exception {
  const VegaRuntimeException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Runs Vega provider modules on the Nuvio engine: QuickJS in worker
/// isolates, the app's DOM behind cheerio, and the app's browser for the bot
/// checks sites put up.
class VegaRuntime {
  VegaRuntime({NuvioIsolatePool? pool})
    : _pool = pool ?? NuvioIsolatePool(size: 2, broker: NuvioRuntime.answerWithApp);

  final NuvioIsolatePool _pool;

  /// Vega's providers chain redirects and mirror pages; a minute is what
  /// vega-app allows a call too.
  static const Duration defaultTimeout = Duration(seconds: 60);

  void dispose() => _pool.dispose();

  /// Calls [exportName] of [code] with [args], or reads the [resolve]
  /// exports (calling those that are functions).
  ///
  /// [source] is what a bot check met on the way is filed under, and
  /// [personWaiting] whether someone waits on the result, so a check that
  /// wants a click is shown.
  Future<VegaRunResult> run({
    required String code,
    required String providerId,
    required String source,
    String? exportName,
    List<String> resolve = const [],
    Map<String, dynamic> args = const {},
    VegaProviderState state = const VegaProviderState(),
    Map<String, dynamic> baseUrls = const {},
    Duration timeout = defaultTimeout,
    bool personWaiting = false,
  }) async {
    final raw = await _pool.execute(
      NuvioEngineRequest(
        code: code,
        scraperId: providerId,
        scraperName: providerId,
        mode: 'script',
        prelude: vegaPrelude(
          state: state.state,
          kv: state.kv,
          baseUrls: baseUrls,
        ),
        script: vegaInvoke(exportName: exportName, resolve: resolve, args: args),
        cookieJar: state.cookies,
        timeoutMs: timeout.inMilliseconds,
        source: source,
        personWaiting: personWaiting,
        grants: NuvioRuntime.runGrants(Clearance.instance),
      ),
    );
    return parseResult(raw, previous: state);
  }

  /// [raw]'s value or error. The state it reports replaces [previous]; a run
  /// that timed out or broke reports none, and keeps it.
  @visibleForTesting
  static VegaRunResult parseResult(
    String raw, {
    VegaProviderState previous = const VegaProviderState(),
  }) {
    Map<String, dynamic> doc;
    try {
      final decoded = jsonDecode(raw);
      doc = decoded is Map ? Map<String, dynamic>.from(decoded) : const {};
    } catch (_) {
      return VegaRunResult(
        state: previous,
        error: 'The provider returned an unreadable result',
      );
    }
    final next = VegaProviderState(
      state: doc['state'] is Map
          ? Map<String, dynamic>.from(doc['state'] as Map)
          : previous.state,
      kv: doc['kv'] is Map ? Map<String, dynamic>.from(doc['kv'] as Map) : previous.kv,
      cookies: doc['cookies'] is Map
          ? NuvioEngineRequest.cookieJarFrom(doc['cookies'])
          : previous.cookies,
    );
    final kept = jsonEncode(next.toJson()).length <= VegaProviderState.maxBytes
        ? next
        : previous;
    return VegaRunResult(
      value: doc['result'],
      state: kept,
      error: doc['error']?.toString(),
    );
  }
}
