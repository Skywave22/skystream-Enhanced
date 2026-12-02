/// The UA artwork is fetched with: the browser string image hosts gate on
/// (a bare OkHttp or `Dart/…` agent gets 403 from some CDNs).
const kArtworkUserAgent =
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

/// Headers for loading artwork at [url]: a `Referer` of the image's own
/// origin — hotlink-protected uploads (AnimeXin's WordPress answers 403
/// without one) — plus [kArtworkUserAgent].
///
/// Null when [url] isn't a parseable http(s) URL, so callers can pass the
/// result straight to `CachedNetworkImage.httpHeaders`.
Map<String, String>? artworkHeadersFor(String? url) {
  final uri = Uri.tryParse(url ?? '');
  if (uri == null || uri.host.isEmpty) return null;
  if (!uri.isScheme('http') && !uri.isScheme('https')) return null;
  return {
    'Referer': '${uri.origin}/',
    'User-Agent': kArtworkUserAgent,
  };
}
