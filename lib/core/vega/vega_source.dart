/// Vega provider sources: where a set of providers is published, and what
/// each source's manifest offers.
///
/// The parsing is vega-app's (`src/lib/utils/helpers.ts`), so a shortcode or
/// link that works there works here and names the same source.
library;

/// A place providers are installed from: a repository folder holding
/// `manifest.json` and each provider's modules under `dist/{value}/`.
class VegaSource {
  const VegaSource({
    required this.key,
    required this.url,
    this.manifestUrl,
  });

  /// Who the source is: the GitHub author (`Zenda-Cross`), `author@cb` on
  /// another host, or the host and folder of any other address. Provider ids,
  /// stored data and cookies are kept apart by it.
  final String key;

  /// The folder provider files are resolved against, without a trailing `/`.
  final String url;

  /// Where the manifest is when it is not `{url}/manifest.json`.
  final String? manifestUrl;

  String get manifest => manifestUrl ?? '$url/manifest.json';

  /// `{url}/urls.json`: each provider's current site address.
  String get urlsJson => '$url/urls.json';

  Map<String, dynamic> toJson() => {
    'key': key,
    'url': url,
    if (manifestUrl != null) 'manifestUrl': manifestUrl,
  };

  static VegaSource? fromJson(Object? json) {
    if (json is! Map) return null;
    final key = json['key'];
    final url = json['url'];
    if (key is! String || url is! String || key.isEmpty || url.isEmpty) {
      return null;
    }
    final manifestUrl = json['manifestUrl'];
    return VegaSource(
      key: key,
      url: url,
      manifestUrl: manifestUrl is String && manifestUrl.isNotEmpty
          ? manifestUrl
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VegaSource &&
      other.key == key &&
      other.url == url &&
      other.manifestUrl == manifestUrl;

  @override
  int get hashCode => Object.hash(key, url, manifestUrl);
}

/// Why a shortcode or link could not be read as a source.
class VegaSourceException implements Exception {
  const VegaSourceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// One provider a manifest offers.
class VegaManifestEntry {
  const VegaManifestEntry({
    required this.value,
    required this.displayName,
    required this.version,
    this.icon = '',
    this.type = 'global',
    this.disabled = false,
    this.adult = false,
    this.hasSettings = false,
    this.path,
  });

  /// The provider's id within its source, and its folder under `dist/`.
  final String value;
  final String displayName;
  final String version;
  final String icon;
  final String type;

  /// Listed but switched off by its author.
  final bool disabled;
  final bool adult;
  final bool hasSettings;

  /// Where its files are when not `dist/{value}`, relative to the source.
  final String? path;

  /// A manifest item, or null when it lacks an id or names a path that
  /// would leave the source's folder.
  static VegaManifestEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final value = json['value'];
    if (value is! String || value.trim().isEmpty) return null;
    final path = json['path'];
    if (path != null && path != '' && !isValidVegaProviderPath(path)) {
      return null;
    }
    String text(Object? raw, String fallback) =>
        raw == null ? fallback : raw.toString();
    return VegaManifestEntry(
      value: value.trim(),
      displayName: text(json['display_name'], value),
      version: text(json['version'], '0'),
      icon: text(json['icon'], ''),
      type: text(json['type'], 'global'),
      disabled: json['disabled'] == true,
      adult: json['adult'] == true,
      hasSettings: json['hasSettings'] == true,
      path: path is String && path.isNotEmpty ? path : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'value': value,
    'display_name': displayName,
    'version': version,
    'icon': icon,
    'type': type,
    'disabled': disabled,
    'adult': adult,
    'hasSettings': hasSettings,
    if (path != null) 'path': path,
  };

  /// The manifest's items, skipping any that can't be used.
  static List<VegaManifestEntry> listFrom(Object? json) {
    if (json is! List) {
      throw const FormatException('A Vega manifest is a JSON array');
    }
    return [for (final item in json) ?VegaManifestEntry.fromJson(item)];
  }
}

/// Whether [a] is a newer version than [b]: numeric parts compared in turn
/// (`2.10` > `2.9`), text compared as text.
bool isNewerVegaVersion(String a, String b) {
  final left = a.split('.');
  final right = b.split('.');
  for (var i = 0; i < left.length || i < right.length; i++) {
    final x = i < left.length ? left[i] : '0';
    final y = i < right.length ? right[i] : '0';
    final nx = int.tryParse(x);
    final ny = int.tryParse(y);
    final order = nx != null && ny != null ? nx.compareTo(ny) : x.compareTo(y);
    if (order != 0) return order > 0;
  }
  return false;
}

const _defaultRepo = 'vega-providers';
const _defaultBranch = 'main';
const _rawGithub = 'raw.githubusercontent.com';
const _github = 'github.com';
const _codeberg = 'codeberg.org';
const _bitbucket = 'bitbucket.org';
const _gitlab = 'gitlab.com';
const _knownHosts = {_rawGithub, _github, _codeberg, _bitbucket, _gitlab};

enum _Host { github, codeberg, bitbucket, gitlab }

/// The short suffix of a shortcode (`author@cb`), by host.
const _suffixes = {
  'gh': _Host.github,
  'cb': _Host.codeberg,
  'bb': _Host.bitbucket,
  'gl': _Host.gitlab,
};

typedef _Parsed = ({_Host host, String author, String repo, String branch});

/// Reads a shortcode or link the way vega-app does:
///
/// - `author` — GitHub's `author/vega-providers` on `main`;
///   `author@cb`, `author@bb`, `author@gl` — the same on Codeberg,
///   Bitbucket or GitLab;
/// - a repository, tree or raw link on any of those hosts;
/// - any other http(s) address of a manifest (`….json`) or of the folder
///   holding `manifest.json`.
///
/// Throws [VegaSourceException] for anything else, including a malformed
/// link to one of the known hosts.
VegaSource parseVegaSource(String value) {
  final input = value.trim();
  if (input.isEmpty) {
    throw const VegaSourceException('Enter a shortcode or a link');
  }
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(input)) {
    final uri = Uri.tryParse(input);
    if (uri == null || uri.host.isEmpty) {
      throw const VegaSourceException('That link is not a valid address');
    }
    for (final parse in [
      _rawGithubLink,
      _githubLink,
      _codebergLink,
      _bitbucketLink,
      _gitlabLink,
    ]) {
      final parsed = parse(uri);
      if (parsed != null) return _source(parsed);
    }
    if (_knownHosts.contains(_hostOf(uri))) {
      throw const VegaSourceException(
        'That link does not point at a repository',
      );
    }
    return _customSource(uri);
  }
  final match = RegExp(
    r'^@?([^\s@/]+)(?:@([a-z]+))?$',
    caseSensitive: false,
  ).firstMatch(input);
  final host = match == null
      ? null
      : _suffixes[(match.group(2) ?? 'gh').toLowerCase()];
  if (match == null || host == null) {
    throw const VegaSourceException(
      'Use a shortcode like Zenda-Cross or author@cb, or a link',
    );
  }
  return _source((
    host: host,
    author: match.group(1)!,
    repo: _defaultRepo,
    branch: _defaultBranch,
  ));
}

/// True for a manifest `path` that stays inside its source's folder:
/// relative segments only, no `.` or `..` (encoded or not), query, fragment,
/// backslash or scheme.
bool isValidVegaProviderPath(Object? path) {
  if (path is! String ||
      RegExp(r'[\\?#]|%2e', caseSensitive: false).hasMatch(path)) {
    return false;
  }
  final segments = path.split('/').where((s) => s.isNotEmpty).toList();
  return segments.isNotEmpty &&
      !RegExp(r'^[a-z][a-z0-9+.-]*:', caseSensitive: false).hasMatch(path) &&
      segments.every((s) => s != '.' && s != '..');
}

/// The folder holding a provider's modules: the manifest's [path] under the
/// source, or `dist/{value}`.
String vegaProviderFilesUrl(VegaSource source, String value, [String? path]) {
  final base = source.url.replaceAll(RegExp(r'/+$'), '');
  if (path == null || path.isEmpty) return '$base/dist/$value';
  if (!isValidVegaProviderPath(path)) {
    throw VegaSourceException('Invalid provider path: $path');
  }
  return '$base/${path.split('/').where((s) => s.isNotEmpty).join('/')}';
}

String _hostOf(Uri uri) =>
    uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');

/// Path segments without a trailing `manifest.json`, so a link to the
/// manifest itself names its folder.
List<String> _segments(Uri uri) {
  final segments = uri.path.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.isNotEmpty && segments.last == 'manifest.json') {
    segments.removeLast();
  }
  return segments;
}

String _branch(List<String> segments) => segments.isEmpty
    ? _defaultBranch
    : Uri.decodeComponent(segments.join('/'));

_Parsed? _rawGithubLink(Uri uri) {
  if (_hostOf(uri) != _rawGithub) return null;
  final s = _segments(uri);
  if (s.length < 4) return null;
  final branch = s[2] == 'refs' && s[3] == 'heads' && s.length > 4
      ? _branch(s.sublist(4))
      : _defaultBranch;
  return (host: _Host.github, author: s[0], repo: s[1], branch: branch);
}

_Parsed? _githubLink(Uri uri) {
  if (_hostOf(uri) != _github) return null;
  final s = _segments(uri);
  if (s.length < 2) return null;
  final branch = s.length > 3 && s[2] == 'tree'
      ? _branch(s.sublist(3))
      : _defaultBranch;
  return (host: _Host.github, author: s[0], repo: s[1], branch: branch);
}

/// `codeberg.org/{owner}/{repo}[/src|raw/branch/{branch}]`.
_Parsed? _codebergLink(Uri uri) {
  if (_hostOf(uri) != _codeberg) return null;
  final s = _segments(uri);
  if (s.length < 2) return null;
  final branch =
      s.length > 4 && (s[2] == 'src' || s[2] == 'raw') && s[3] == 'branch'
      ? _branch(s.sublist(4))
      : _defaultBranch;
  return (host: _Host.codeberg, author: s[0], repo: s[1], branch: branch);
}

/// `bitbucket.org/{workspace}/{repo}[/src|raw/{branch}]`.
_Parsed? _bitbucketLink(Uri uri) {
  if (_hostOf(uri) != _bitbucket) return null;
  final s = _segments(uri);
  if (s.length < 2) return null;
  final branch = s.length > 3 && (s[2] == 'src' || s[2] == 'raw')
      ? _branch(s.sublist(3))
      : _defaultBranch;
  return (host: _Host.bitbucket, author: s[0], repo: s[1], branch: branch);
}

/// `gitlab.com/{group}[/{subgroup}…]/{repo}[/-/tree|raw|blob/{branch}]`: the
/// namespace may hold subgroups, so the repository is the segment before `-`.
_Parsed? _gitlabLink(Uri uri) {
  if (_hostOf(uri) != _gitlab) return null;
  final s = _segments(uri);
  final separator = s.indexOf('-');
  final project = separator >= 0 ? s.sublist(0, separator) : s;
  if (project.length < 2) return null;
  final view = separator >= 0 && separator + 1 < s.length
      ? s[separator + 1]
      : null;
  final branch =
      (view == 'tree' || view == 'raw' || view == 'blob') &&
          s.length > separator + 2
      ? _branch(s.sublist(separator + 2))
      : _defaultBranch;
  return (
    host: _Host.gitlab,
    author: project.sublist(0, project.length - 1).join('/'),
    repo: project.last,
    branch: branch,
  );
}

VegaSource _source(_Parsed p) {
  final url = switch (p.host) {
    _Host.codeberg => 'https://$_codeberg/${p.author}/${p.repo}/raw/branch/${p.branch}',
    _Host.bitbucket => 'https://$_bitbucket/${p.author}/${p.repo}/raw/${p.branch}',
    _Host.gitlab => 'https://$_gitlab/${p.author}/${p.repo}/-/raw/${p.branch}',
    _Host.github => 'https://$_rawGithub/${p.author}/${p.repo}/refs/heads/${p.branch}',
  };
  // GitHub keeps the plain author, as vega-app stores it; other hosts carry
  // their suffix so one name on two hosts is two sources.
  final suffix = _suffixes.entries.firstWhere((e) => e.value == p.host).key;
  return VegaSource(
    key: p.host == _Host.github ? p.author : '${p.author}@$suffix',
    url: url,
  );
}

/// Any other address: a manifest file (a path ending in `.json`) or the
/// folder holding `manifest.json`. The key is the host and folder, so two
/// sites never share provider data or cookies.
VegaSource _customSource(Uri uri) {
  final segments = uri.path.split('/').where((s) => s.isNotEmpty).toList();
  final manifestFile =
      segments.isNotEmpty &&
          RegExp(r'\.json$', caseSensitive: false).hasMatch(segments.last)
      ? segments.removeLast()
      : 'manifest.json';
  final folder = segments.isEmpty ? '' : '/${segments.join('/')}';
  final base = '${uri.scheme}://${uri.authority}$folder';
  return VegaSource(
    key: '${uri.authority.toLowerCase()}$folder',
    url: base,
    manifestUrl: '$base/$manifestFile${uri.hasQuery ? '?${uri.query}' : ''}',
  );
}
