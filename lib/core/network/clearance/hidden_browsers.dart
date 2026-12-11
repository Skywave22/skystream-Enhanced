import 'dart:async';
import 'dart:convert';

import 'clearance_solver.dart';

/// Hidden browser pages that extension code drives step by step: Seanime's
/// `ChromeDP` - open, navigate, run a script, close - on the app's own
/// browser rather than a desktop Chrome.
///
/// A page comes from the solver's page budget, so no more than [most] are
/// held at once, and one its extension forgot to close - or whose run ended
/// before it could - closes itself once nothing has been asked of it for
/// [idleLimit].
class HiddenBrowsers {
  HiddenBrowsers(
    this._borrow, {
    this.most = 2,
    this.idleLimit = const Duration(seconds: 60),
    this.pollEvery = const Duration(milliseconds: 250),
  });

  final Future<CheckPage> Function() _borrow;

  /// Most pages held at once.
  final int most;

  /// A page nothing was asked of for this long closes.
  final Duration idleLimit;

  /// How often a navigation, or a wait for an element, looks again.
  final Duration pollEvery;

  final Map<String, _Held> _held = {};
  var _next = 0;

  /// Pages held now.
  int get open => _held.length;

  /// [step] (`{action, browser, url, script, timeoutMs}`) done: `{value}`,
  /// or `{error}`. Never throws.
  Future<Map<String, Object?>> answer(Map<dynamic, dynamic> step) async {
    try {
      return {'value': await _do(step)};
    } on TimeoutException catch (e) {
      return {'error': e.message ?? 'The browser took too long'};
    } catch (e) {
      return {'error': '$e'};
    }
  }

  Future<Object?> _do(Map<dynamic, dynamic> step) async {
    final action = step['action']?.toString();
    final key = step['browser']?.toString();
    final ms = (step['timeoutMs'] as num?)?.toInt() ?? 30000;
    final timeout = Duration(milliseconds: ms.clamp(1000, 120000));
    switch (action) {
      case 'open':
        if (_held.length >= most) {
          throw StateError('Too many browser pages are open');
        }
        final page = await _borrow().timeout(timeout);
        final id = 'b${_next++}';
        _held[id] = _Held(page)..touch(idleLimit, () => close(id));
        return id;
      case 'close':
        if (key != null) await close(key);
        return null;
    }
    final held = _held[key];
    if (held == null) throw StateError('The browser has closed');
    held.touch(idleLimit, () => close(key!));
    final deadline = DateTime.now().add(timeout);
    switch (action) {
      case 'navigate':
        final url = Uri.tryParse(step['url']?.toString() ?? '');
        if (url == null || !url.isScheme('http') && !url.isScheme('https')) {
          throw ArgumentError('navigate needs a web address');
        }
        final before = (await held.page.glance())?.href;
        await held.page.load(url.toString());
        await _settle(held.page, before, deadline);
        return null;
      case 'evaluate':
        return _decoded(
          await held.page
              .evaluate(step['script']?.toString() ?? 'null')
              .timeout(timeout),
        );
      case 'waitFor':
        // Until the script answers something truthy: an element there.
        final script = step['script']?.toString() ?? 'false';
        while (true) {
          final glance = await held.page.glance();
          if (glance != null && glance.onSite && !glance.checking) {
            try {
              final found = _decoded(await held.page.evaluate(script));
              if (found != null && found != false && found != '' && found != 0) {
                return found;
              }
            } catch (_) {
              // Between documents.
            }
          }
          if (DateTime.now().isAfter(deadline)) {
            throw TimeoutException('waiting for the page timed out');
          }
          await Future<void>.delayed(pollEvery);
        }
    }
    throw ArgumentError('The browser cannot $action');
  }

  /// Waits for [page] to show the site it was sent to, past any bot check
  /// of the site's: a new address, a document no longer loading.
  Future<void> _settle(CheckPage page, String? before, DateTime deadline) async {
    final started = DateTime.now();
    while (true) {
      await Future<void>.delayed(pollEvery);
      final glance = await page.glance();
      if (glance != null && glance.onSite) {
        if (glance.blocked) throw StateError('The site blocks the browser');
        // The same address again is a reload: given a moment to begin.
        final moved =
            glance.href != before ||
            DateTime.now().difference(started) > const Duration(seconds: 2);
        if (moved && !glance.checking && glance.ready != 'loading') return;
      }
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException(
          glance != null && glance.checking
              ? "The site's bot check did not clear"
              : 'The page did not load in time',
        );
      }
    }
  }

  static Object? _decoded(String json) {
    try {
      return jsonDecode(json);
    } catch (_) {
      return json;
    }
  }

  /// Closes [id]'s page, if it is still open.
  Future<void> close(String id) async {
    final held = _held.remove(id);
    if (held == null) return;
    held.idle?.cancel();
    try {
      await held.page.dispose();
    } catch (_) {
      // Already gone.
    }
  }

  /// Closes every page.
  Future<void> closeAll() async {
    for (final id in _held.keys.toList()) {
      await close(id);
    }
  }
}

class _Held {
  _Held(this.page);

  final CheckPage page;
  Timer? idle;

  void touch(Duration limit, void Function() expire) {
    idle?.cancel();
    idle = Timer(limit, expire);
  }
}
