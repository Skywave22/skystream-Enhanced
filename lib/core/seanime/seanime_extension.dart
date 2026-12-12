/// Seanime extension manifests, marketplaces, and where they are added from.
///
/// A Seanime extension is described by a manifest: its id, name, version,
/// type, language and code (`payload` inline, or `payloadURI`). A
/// marketplace is a JSON array of manifests. Both are added by link.
library;

/// The kinds of extension Seanime has, as manifests name them.
enum SeanimeExtensionType {
  onlineStream('onlinestream-provider'),
  animeTorrent('anime-torrent-provider'),
  manga('manga-provider'),
  plugin('plugin'),
  customSource('custom-source'),
  unknown('');

  const SeanimeExtensionType(this.wire);
  final String wire;

  static SeanimeExtensionType parse(Object? value) {
    final text = value?.toString().trim().toLowerCase() ?? '';
    return values.firstWhere(
      (t) => t != unknown && t.wire == text,
      orElse: () => unknown,
    );
  }

  /// Whether the app can play what this kind of extension finds: online
  /// streams directly, torrents through the app's torrent streaming. Manga
  /// has no reader here, and plugins and custom sources hook into Seanime's
  /// own app.
  bool get isSupported => this == onlineStream || this == animeTorrent;
}

/// One of an extension's settings, as its manifest's `userConfig` lists.
class SeanimeConfigField {
  const SeanimeConfigField({
    required this.name,
    required this.label,
    required this.type,
    this.defaultValue = '',
    this.options = const [],
    this.description = '',
  });

  /// `text`, `switch` or `select`.
  final String type;
  final String name;
  final String label;
  final String defaultValue;
  final List<({String value, String label})> options;

  /// A line under the field saying what it is for, when the manifest has one.
  final String description;

  /// [value] as this field can hold it: a select's must be one of its
  /// options - else its default when that is one, else the first option -
  /// a switch's is `true` or `false`, and an empty one is the default, as
  /// Seanime saves a field left empty (`value || default`).
  String normalize(String? value) {
    final given = value == null || value.isEmpty ? null : value;
    switch (type) {
      case 'select':
        if (options.isEmpty) return given ?? defaultValue;
        bool offered(String? v) => options.any((o) => o.value == v);
        if (given != null && offered(given)) return given;
        return offered(defaultValue) ? defaultValue : options.first.value;
      case 'switch':
        return '${(given ?? defaultValue).trim().toLowerCase() == 'true'}';
      default:
        return given ?? defaultValue;
    }
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'name': name,
    'label': label,
    if (defaultValue.isNotEmpty) 'default': defaultValue,
    if (description.isNotEmpty) 'description': description,
    if (options.isNotEmpty)
      'options': [
        for (final o in options) {'value': o.value, 'label': o.label},
      ],
  };

  static SeanimeConfigField? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name']?.toString().trim() ?? '';
    if (name.isEmpty) return null;
    return SeanimeConfigField(
      name: name,
      label: json['label']?.toString() ?? name,
      type: json['type']?.toString() ?? 'text',
      defaultValue: json['default']?.toString() ?? '',
      description: json['description']?.toString().trim() ?? '',
      options: [
        if (json['options'] is List)
          for (final o in json['options'] as List)
            if (o is Map && o['value'] != null)
              (
                value: o['value'].toString(),
                label: o['label']?.toString() ?? o['value'].toString(),
              ),
      ],
    );
  }
}

/// An extension's manifest, without its code.
class SeanimeManifest {
  const SeanimeManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.type,
    required this.language,
    this.manifestUri = '',
    this.payloadUri = '',
    this.description = '',
    this.author = '',
    this.icon = '',
    this.website = '',
    this.lang = '',
    this.configVersion = 0,
    this.requiresConfig = false,
    this.configFields = const [],
    this.broken = false,
    this.deprecated = false,
    this.working = false,
    this.inDevelopment = false,
    this.stars = 0,
    this.notes = '',
  });

  final String id;
  final String name;
  final String version;
  final SeanimeExtensionType type;

  /// `javascript`, `typescript` or `go`.
  final String language;
  final String manifestUri;
  final String payloadUri;
  final String description;
  final String author;
  final String icon;
  final String website;

  /// The language of what it finds (`en`, `multi`, ...).
  final String lang;
  final int configVersion;

  /// Seanime's `userConfig.requiresConfig`: it will not run until the person
  /// saved its settings (a server address, a key) - Seanime itself refuses
  /// to load it until then.
  final bool requiresConfig;
  final List<SeanimeConfigField> configFields;

  /// The marketplace's verdict (Bas1874's `brokenTag`, `deprecatedTag`,
  /// `workingTag`): the community tested it and it fails, was abandoned, or
  /// works on the Seanime version it last scanned.
  final bool broken;
  final bool deprecated;
  final bool working;

  /// `isDevelopment`: unfinished, published to test.
  final bool inDevelopment;

  /// How many people starred it in the marketplace.
  final int stars;

  /// The marketplace's note on it (a known issue, what it needs).
  final String notes;

  /// Whether it gets a settings gear: its manifest's `userConfig` declares
  /// fields - what Seanime's own extension card opens its preferences for.
  /// One without `userConfig`, or with no fields in it, has nothing to set.
  bool get hasSettings => configFields.isNotEmpty;

  /// Whether the version is one the manifest gave; a missing one reads as
  /// `0.0.0`, which is not worth showing.
  bool get hasVersion => version != '0.0.0';

  /// Whether the app can run it: a kind it plays, in a language it runs.
  bool get isSupported =>
      type.isSupported && (language == 'javascript' || language == 'typescript');

  bool get isTypeScript => language == 'typescript';

  /// Its settings' values when the person set none - each in a shape its
  /// field can hold, so a select never starts on a value it doesn't offer.
  Map<String, String> get defaults => {
    for (final field in configFields) field.name: field.normalize(null),
  };

  /// What Seanime saves from its settings form: a value for every field -
  /// what was filled in, else the field's default - and nothing else.
  Map<String, String> configToSave(Map<String, String> form) => {
    for (final field in configFields) field.name: field.normalize(form[field.name]),
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'version': version,
    'type': type.wire,
    'language': language,
    if (manifestUri.isNotEmpty) 'manifestURI': manifestUri,
    if (payloadUri.isNotEmpty) 'payloadURI': payloadUri,
    if (description.isNotEmpty) 'description': description,
    if (author.isNotEmpty) 'author': author,
    if (icon.isNotEmpty) 'icon': icon,
    if (website.isNotEmpty) 'website': website,
    if (lang.isNotEmpty) 'lang': lang,
    if (configFields.isNotEmpty)
      'userConfig': {
        'version': configVersion,
        if (requiresConfig) 'requiresConfig': true,
        'fields': [for (final f in configFields) f.toJson()],
      },
  };

  /// The manifest [json] describes; null without an id or name.
  static SeanimeManifest? fromJson(Object? json) {
    if (json is! Map) return null;
    String text(String key) => json[key]?.toString().trim() ?? '';
    final id = text('id');
    final name = text('name');
    if (id.isEmpty || name.isEmpty) return null;
    final config = json['userConfig'];
    return SeanimeManifest(
      id: id,
      name: name,
      version: text('version').isEmpty ? '0.0.0' : text('version'),
      type: SeanimeExtensionType.parse(json['type']),
      language: text('language').toLowerCase(),
      manifestUri: text('manifestURI'),
      payloadUri: text('payloadURI'),
      description: text('description'),
      author: text('author'),
      icon: text('icon'),
      website: text('website'),
      lang: text('lang'),
      configVersion: switch (config is Map ? config['version'] : null) {
        final num v => v.toInt(),
        final String v => int.tryParse(v.trim()) ?? 0,
        _ => 0,
      },
      requiresConfig: config is Map && config['requiresConfig'] == true,
      configFields: [
        if (config is Map && config['fields'] is List)
          for (final f in config['fields'] as List)
            ?SeanimeConfigField.fromJson(f),
      ],
      broken: json['brokenTag'] == true,
      deprecated: json['deprecatedTag'] == true,
      working: json['workingTag'] == true,
      inDevelopment: json['isDevelopment'] == true,
      stars: json['stars'] is num ? (json['stars'] as num).toInt() : 0,
      notes: text('notes'),
    );
  }

  /// The inline code of manifest [json], if it has any.
  static String? payloadOf(Object? json) {
    if (json is! Map) return null;
    final payload = json['payload'];
    return payload is String && payload.trim().isNotEmpty ? payload : null;
  }

  /// The manifests [decoded] holds: a marketplace's list, or one manifest.
  /// Duplicated ids keep their first entry.
  static List<SeanimeManifest> listFrom(Object? decoded) {
    final raw = decoded is List ? decoded : [decoded];
    final seen = <String>{};
    return [
      for (final item in raw)
        if (fromJson(item) case final manifest? when seen.add(manifest.id))
          manifest,
    ];
  }
}

class SeanimeSourceException implements Exception {
  const SeanimeSourceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Where extensions are added from: a marketplace (a list of manifests) or a
/// single manifest, by link.
class SeanimeSource {
  const SeanimeSource({required this.url, this.name = ''});

  final String url;

  /// The name it is shown by; its link's owner when empty.
  final String name;

  String get key => url;

  String get displayName {
    if (name.isNotEmpty) return name;
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    if (uri.host == 'raw.githubusercontent.com' &&
        uri.pathSegments.length >= 2) {
      return '${uri.pathSegments[0]}/${uri.pathSegments[1]}';
    }
    return uri.host;
  }

  Map<String, dynamic> toJson() => {
    'url': url,
    if (name.isNotEmpty) 'name': name,
  };

  static SeanimeSource? fromJson(Object? json) {
    if (json is! Map || json['url'] is! String) return null;
    return SeanimeSource(
      url: json['url'] as String,
      name: json['name']?.toString() ?? '',
    );
  }
}

/// The marketplaces wotaku.wiki lists for Seanime that carry extensions the
/// app can run, offered when adding a source. None is added for the person.
const List<SeanimeSource> seanimeSuggestedSources = [
  SeanimeSource(
    name: 'Bas1874 Marketplace',
    url:
        'https://raw.githubusercontent.com/Bas1874/Seanime-Marketplace/refs/heads/main/Marketplace/Main.json',
  ),
  SeanimeSource(
    name: 'Pal (Seanime-Providers)',
    url:
        'https://raw.githubusercontent.com/Pal-droid/Seanime-Providers/main/marketplace/main.json',
  ),
  SeanimeSource(
    name: 'Sleepy (Seanime-Stuff)',
    url:
        'https://raw.githubusercontent.com/ASleepyDrink/Seanime-Stuff/main/marketplace.json',
  ),
  SeanimeSource(
    name: 'Jhoorodre',
    url:
        'https://raw.githubusercontent.com/Jhoorodre/seanime-provider/master/marketplace.json',
  ),
  SeanimeSource(
    name: 'gcoderp',
    url:
        'https://raw.githubusercontent.com/gcoderp/seanime-extensions/main/marketplace.json',
  ),
];

/// The links [input] could name, best first: a raw file as given; a GitHub
/// page of a file as its raw file; a GitHub repository as the marketplace
/// files repositories keep at their root.
List<String> seanimeSourceCandidates(String input) {
  final text = input.trim();
  if (text.isEmpty) {
    throw const SeanimeSourceException('Enter a marketplace or manifest link');
  }
  final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (uri == null ||
      !(uri.scheme == 'https' || uri.scheme == 'http') ||
      uri.host.isEmpty ||
      !uri.host.contains('.')) {
    throw const SeanimeSourceException(
      'That is not a link to a marketplace or manifest',
    );
  }
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (uri.host == 'github.com' && segments.length >= 2) {
    final owner = segments[0];
    final repo = segments[1].replaceAll(RegExp(r'\.git$'), '');
    final raw = 'https://raw.githubusercontent.com/$owner/$repo';
    // github.com/<owner>/<repo>/blob/<ref>/<path>
    if (segments.length >= 5 &&
        (segments[2] == 'blob' || segments[2] == 'raw')) {
      return ['$raw/${segments.sublist(3).join('/')}'];
    }
    if (segments.length == 2 || segments[2] == 'tree') {
      final ref = segments.length >= 4 && segments[2] == 'tree'
          ? segments[3]
          : 'HEAD';
      return [
        for (final file in const [
          'marketplace.json',
          'marketplace/main.json',
          'Marketplace/Main.json',
          'manifest.json',
        ])
          '$raw/$ref/$file',
      ];
    }
  }
  return [uri.toString()];
}

/// Whether [offered] is a newer version than [installed]: numbers compared
/// part by part, so `1.10.0` is newer than `1.9.2`.
bool isNewerSeanimeVersion(String offered, String installed) {
  List<int> parts(String v) => [
    for (final part in v.replaceFirst(RegExp(r'^[vV]'), '').split(RegExp(r'[.\-+]')))
      int.tryParse(RegExp(r'^\d+').stringMatch(part) ?? '') ?? 0,
  ];
  final a = parts(offered);
  final b = parts(installed);
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}
