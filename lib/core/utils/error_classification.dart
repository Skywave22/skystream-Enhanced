/// What a content-load failure actually is, so the screen that shows it can
/// say the right thing: an extension asking for setup, a site answering with
/// nothing, or a site that could not be reached at all.
enum ContentErrorKind {
  /// No connection at all.
  offline,

  /// The extension is asking for configuration — a path, a login, an API key.
  setup,

  /// The site answered, with nothing to show.
  empty,

  /// The site could not be reached.
  network,
}

/// Classifies a Home/Explore load failure from the wording the engine and the
/// extensions actually produce. [noInternet] is the localized offline string
/// the connectivity check throws, matched exactly.
ContentErrorKind classifyContentError(
  String message, {
  required String noInternet,
}) {
  if (message == noInternet) return ContentErrorKind.offline;
  final text = message.toLowerCase();
  // The setup asks extensions and bridges make: Google Drive's path, AniHQ's
  // login, an API-key gate, an HTTP 401.
  const setupMarkers = [
    'extension settings',
    'logged in',
    'path(s)',
    'enter drive',
    'api key',
    'configure',
    'configuration',
    'addons must',
    'http 401',
    'unauthorized',
    'sign in',
  ];
  if (setupMarkers.any(text.contains)) return ContentErrorKind.setup;
  // The engine's own wording when every section came back empty.
  if (text.contains('no home content') || text.contains('no content')) {
    return ContentErrorKind.empty;
  }
  return ContentErrorKind.network;
}
