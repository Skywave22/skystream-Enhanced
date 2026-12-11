import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../storage/secure_token_storage.dart';
import 'sync_config.dart';

part 'tracker_keys.g.dart';

/// The trackers a person can sign in to with an API app of their own.
enum Tracker {
  aniList('AniList'),
  myAnimeList('MyAnimeList'),
  trakt('Trakt'),
  simkl('Simkl');

  const Tracker(this.label);
  final String label;

  /// The keys this tracker's sign-in needs, the client id first.
  List<TrackerKey> get keys => [
    for (final key in TrackerKey.values)
      if (key.tracker == this) key,
  ];

  /// Where its API apps are made.
  String get developerPage => switch (this) {
    Tracker.aniList => 'https://anilist.co/settings/developer',
    Tracker.myAnimeList => 'https://myanimelist.net/apiconfig',
    Tracker.trakt => 'https://trakt.tv/oauth/applications',
    Tracker.simkl => 'https://simkl.com/settings/developer/',
  };

  /// The redirect its app has to be registered with.
  String get redirect => switch (this) {
    Tracker.aniList || Tracker.myAnimeList => SyncConfig.signInRedirect,
    Tracker.trakt || Tracker.simkl => 'urn:ietf:wg:oauth:2.0:oob',
  };
}

/// One value of a tracker's API app, with the build's own value - from its
/// `--dart-define`s, often empty in a fork's build - as the fallback.
enum TrackerKey {
  aniListClientId(Tracker.aniList, 'Client ID', SyncConfig.anilistClientId),
  malClientId(Tracker.myAnimeList, 'Client ID', SyncConfig.malClientId),
  malClientSecret(
    Tracker.myAnimeList,
    'Client Secret',
    SyncConfig.malClientSecret,
    required: false,
  ),
  traktClientId(Tracker.trakt, 'Client ID', SyncConfig.traktClientId),
  traktClientSecret(
    Tracker.trakt,
    'Client Secret',
    SyncConfig.traktClientSecret,
  ),
  simklClientId(Tracker.simkl, 'Client ID', SyncConfig.simklV2ClientId);

  const TrackerKey(
    this.tracker,
    this.label,
    this.builtIn, {
    this.required = true,
  });

  final Tracker tracker;
  final String label;

  /// What the build came with.
  final String builtIn;

  /// Whether sign-in can't do without it.
  final bool required;

  String get storageKey => 'tracker_key_$name';
}

/// The trackers' API keys: what the person entered, else the build's own.
///
/// A build made without the trackers' `--dart-define`s (any fork's, until
/// its owner adds the repository secrets) has no client ids, and every
/// sign-in fails; with these the person signs in with an app of their own.
/// Read once from secure storage ([ready]), then synchronously.
///
/// Not a ChangeNotifier itself (Riverpod doesn't hold those): [changes]
/// tells a screen when something was saved.
class TrackerKeys {
  TrackerKeys(SecureTokenStorage storage) : _storage = storage;

  /// The build's own keys and nothing saved: for tests and previews.
  TrackerKeys.builtIn([Map<TrackerKey, String> values = const {}])
    : _storage = null {
    _saved.addAll(values);
    _ready = Future<void>.value();
  }

  final SecureTokenStorage? _storage;
  final Map<TrackerKey, String> _saved = {};

  /// Counts the saves.
  final ValueNotifier<int> changes = ValueNotifier<int>(0);
  Future<void>? _ready;

  /// Completes once what was saved has been read.
  Future<void> get ready => _ready ??= _load();

  Future<void> _load() async {
    final storage = _storage;
    if (storage == null) return;
    for (final key in TrackerKey.values) {
      final value = (await storage.read(key.storageKey))?.trim() ?? '';
      if (value.isNotEmpty) _saved[key] = value;
    }
  }

  /// [key]'s value: the person's, else the build's (possibly empty).
  String operator [](TrackerKey key) => _saved[key] ?? key.builtIn;

  /// The person's own value for [key], empty when they set none.
  String saved(TrackerKey key) => _saved[key] ?? '';

  /// Whether [tracker] has everything its sign-in needs.
  bool isConfigured(Tracker tracker) =>
      // A build with Simkl's old V1 app still signs in with its PIN.
      (tracker == Tracker.simkl && SyncConfig.simklClientId.isNotEmpty) ||
      tracker.keys
          .where((key) => key.required)
          .every((key) => this[key].isNotEmpty);

  /// Whether [tracker] signs in with the person's own app.
  bool usesOwnApp(Tracker tracker) =>
      tracker.keys.any((key) => _saved.containsKey(key));

  /// Saves the person's values for [tracker]; an empty one goes back to the
  /// build's.
  Future<void> save(Tracker tracker, Map<TrackerKey, String> values) async {
    await ready;
    for (final key in tracker.keys) {
      final value = values[key]?.trim() ?? '';
      if (value.isEmpty) {
        _saved.remove(key);
        await _storage?.delete(key.storageKey);
      } else {
        _saved[key] = value;
        await _storage?.write(key.storageKey, value);
      }
    }
    changes.value++;
  }

  void dispose() => changes.dispose();
}

@Riverpod(keepAlive: true)
TrackerKeys trackerKeys(Ref ref) {
  final keys = TrackerKeys(ref.watch(secureTokenStorageProvider));
  ref.onDispose(keys.dispose);
  return keys;
}
