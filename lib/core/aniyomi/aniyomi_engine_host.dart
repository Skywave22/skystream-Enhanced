/// Hosting an Aniyomi extension `.jar` on the JVM sidecar (iOS/macOS/Windows/Linux)
/// or on Android, through a cross-platform engine bridge.
///
/// The engine exposes a Dart-friendly protocol on a fixed channel; this provider
/// keeps one channel open while an Aniyomi plugin lives and holds all state needed
/// to run it (plugins it installed, screens it opened, downloads it tracks).
///
/// Platform-specific code overrides [aniyomiEngineHostProvider] with a real
/// implementation (JVM sidecar on desktop, embedded VM on iOS, in-process on
/// Android).  The mock used in tests is [MockAniyomiEngineHost].
library;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'aniyomi_engine_host_android.dart';
import 'aniyomi_engine_host_desktop.dart';
import 'aniyomi_engine_host_ios.dart';

/// Whether an Aniyomi extension's own screens can be drawn here: wherever SkyStream runs.
bool get aniyomiScreensSupported =>
    _screens.contains(defaultTargetPlatform);

const _screens = {
  TargetPlatform.android,
  TargetPlatform.iOS,
  TargetPlatform.macOS,
  TargetPlatform.windows,
  TargetPlatform.linux,
};

/// What an Aniyomi engine host can do for Dart: load a `.jar`, list its sources,
/// open its screens, download what it serves, and respond to UI actions.
abstract interface class AniyomiEngineHost {
  /// The stream of events the engine sends: plugin downloads and UI screen events.
  Stream<Map<String, dynamic>> get events;

  /// Loads [jarUrl]'s `.jar` on a fixed channel id (what the extension's screens
  /// address), returning that id once the jar has loaded enough to register.
  Future<int> loadJar(String jarUrl);

  /// Lists what [jarUrl]'s `.jar` registered: one [AnProviderInfo] per source.
  Future<List<Map<String, dynamic>>> listProviders(String jarUrl);

  /// Opens [sourceId]'s screen [node] for a download or settings page.
  Future<void> openSource(int sourceId, int node);

  /// Answers a UI action the person sent: [session] ids the screen, [node] ids the
  /// control, [action] is what it does, [value] is its payload if any.
  /// [sourceName]/[sourceLang] name the jar's own source when it registers
  /// several, so the call reaches that variant rather than the first one.
  Future<Map<String, dynamic>> uiAction(
    int session,
    int node,
    String action, [
    Object? value,
    String? sourceName,
    String? sourceLang,
  ]);

  /// Answers a navigation: [page] is the page the person chose, [details] what it
  /// needs to keep showing.
  Future<void> navigate(int page, Map<String, dynamic> details);

  /// Closes [session]'s screen: [force] dismisses every window at once.
  Future<void> closeUi(int session, {bool force = false});

  /// Downloads [item] from [jarUrl], reporting progress on [events] and finishing
  /// with `downloadFinished` / `downloadFailed`.
  Future<void> download(String jarUrl, Map<String, dynamic> item);

  /// Answers the person's text input on [session]'s screen [node].
  Future<void> typeText(int session, int node, String text);

  /// Releases [jarUrl]'s channel: screens it opened close, downloads stop.
  /// [forget] also deletes the engine's cached copy of the package, so the
  /// next load downloads it again: an update served from the same URL.
  Future<void> unloadJar(String jarUrl, {bool forget = false});

  /// Disposes this host and every channel it holds.
  Future<void> dispose();
}

/// One Aniyomi plugin loaded on the engine: its channel id, sources, downloads, UI.
class AniyomiLoadedJar {
  AniyomiLoadedJar({
    required this.channelId,
    required this.jarUrl,
    this.providers = const [],
  });

  /// The fixed channel id this jar's screens address.
  final int channelId;

  /// Where it came from.
  final String jarUrl;

  /// The sources [listProviders] said it registers, in order.
  List<Map<String, dynamic>> providers;

  /// Downloads this jar is tracking: id to what each needs.
  final Map<int, Map<String, dynamic>> downloads = {};

  /// Screens this jar opened: id to what each needs.
  final Map<int, Map<String, dynamic>> sessions = {};

  /// Why it stopped loading at last try, if it did.
  String? loadError;

  void addSession(int id, Map<String, dynamic> details) => sessions[id] = details;
  void removeSession(int id) => sessions.remove(id);
  void addDownload(int id, Map<String, dynamic> details) => downloads[id] = details;
  void removeDownload(int id) => downloads.remove(id);
}

/// Provides one Aniyomi engine host: created per platform and kept alive while
/// anything uses it.  No throw on creation — platform-specific code provides the
/// real implementation (JVM sidecar on desktop, embedded VM on iOS,
/// in-process on Android), and [MockAniyomiEngineHost] is used everywhere else.
/// Uses a plain [Provider] (no [riverpod] code generation) so the engine host
/// can be overridden per platform without requiring build_runner.
final aniyomiEngineHostProvider = Provider<AniyomiEngineHost>((ref) {
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return AndroidAniyomiEngineHost();
    case TargetPlatform.iOS:
      return IosAniyomiEngineHost();
    case TargetPlatform.macOS:
    case TargetPlatform.windows:
    case TargetPlatform.linux:
      return DesktopAniyomiEngineHost();
    default:
      return MockAniyomiEngineHost();
  }
});

/// A mock [AniyomiEngineHost] for tests: no engine, no plugins, every call
/// answers with "not loaded" so the app stays usable without Aniyomi support.
class MockAniyomiEngineHost implements AniyomiEngineHost {
  MockAniyomiEngineHost();

  @override
  final Stream<Map<String, dynamic>> events = const Stream.empty();

  @override
  Future<int> loadJar(String jarUrl) async => throw UnimplementedError('MockAniyomiEngineHost.loadJar');

  @override
  Future<List<Map<String, dynamic>>> listProviders(String jarUrl) async => const [];

  @override
  Future<void> openSource(int sourceId, int node) async {}

  @override
  Future<Map<String, dynamic>> uiAction(
    int session,
    int node,
    String action, [
    Object? value,
    String? sourceName,
    String? sourceLang,
  ]) async =>
      const {};

  @override
  Future<void> navigate(int page, Map<String, dynamic> details) async {}

  @override
  Future<void> closeUi(int session, {bool force = false}) async {}

  @override
  Future<void> download(String jarUrl, Map<String, dynamic> item) async {}

  @override
  Future<void> typeText(int session, int node, String text) async {}

  @override
  Future<void> unloadJar(String jarUrl, {bool forget = false}) async {}

  @override
  Future<void> dispose() async {}
}
