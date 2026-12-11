import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../core/config/tracker_keys.dart';
import '../../../../core/logger/app_logger.dart';
import '../../../../core/providers/device_info_provider.dart';
import '../../../../core/services/notification_service.dart';
import '../../../tracking/data/anilist_service.dart';
import '../../../tracking/data/mal_service.dart';
import '../../../tracking/data/simkl_service.dart';
import '../../../tracking/data/trakt_service.dart';
import '../../../tracking/data/tracking_service.dart';
import '../../../tracking/presentation/tracking_auth_provider.dart';
import '../../../tracking/sign_in/sign_in_runner.dart';
import '../../../tracking/sign_in/tracker_sign_in.dart';
import 'settings_widgets.dart';
import 'tracking_auth_dialog.dart';

/// The tracker accounts in Settings → Accounts: sign in, sign out, and the
/// API app each one signs in with.
///
/// A build made without the trackers' API apps (a fork's, until its owner
/// adds the repository secrets) can't sign in to them at all. Such a tile
/// says so and opens [TrackerApiAppDialog] instead of a sign-in that would
/// only fail; the key button on every tile opens it as well.
class TrackerAccountTiles extends ConsumerStatefulWidget {
  const TrackerAccountTiles({super.key, this.isLast = true});

  /// Whether the last tile ends its group.
  final bool isLast;

  @override
  ConsumerState<TrackerAccountTiles> createState() =>
      _TrackerAccountTilesState();
}

class _TrackerAccountTilesState extends ConsumerState<TrackerAccountTiles> {
  static const _order = [
    Tracker.simkl,
    Tracker.trakt,
    Tracker.myAnimeList,
    Tracker.aniList,
  ];

  late final Map<Tracker, FocusNode> _focus;

  /// The tracker whose sign-in is running, so a second tap doesn't start
  /// another one alongside it.
  Tracker? _busy;

  @override
  void initState() {
    super.initState();
    _focus = {for (final tracker in _order) tracker: FocusNode()};
  }

  @override
  void dispose() {
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// [tracker]'s entry in [trackingAuthProvider].
  static String _authKey(Tracker tracker) => switch (tracker) {
    Tracker.simkl => 'simkl',
    Tracker.trakt => 'trakt',
    Tracker.myAnimeList => 'mal',
    Tracker.aniList => 'anilist',
  };

  TrackingService _service(Tracker tracker) => switch (tracker) {
    Tracker.simkl => ref.read(simklServiceProvider),
    Tracker.trakt => ref.read(traktServiceProvider),
    Tracker.myAnimeList => ref.read(malServiceProvider),
    Tracker.aniList => ref.read(aniListServiceProvider),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = ref.watch(trackingAuthProvider);
    final keys = ref.watch(trackerKeysProvider);
    return FutureBuilder<void>(
      future: keys.ready,
      builder: (context, loaded) => ListenableBuilder(
        listenable: keys.changes,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final tracker in _order)
              SettingsTile(
                focusNode: _focus[tracker],
                icon: Icons.sync_rounded,
                title: tracker.label,
                subtitle: loaded.connectionState != ConnectionState.done
                    ? l10n.loading
                    : auth.when(
                        data: (state) => _subtitle(
                          l10n,
                          keys,
                          tracker,
                          signedIn: state[_authKey(tracker)] == true,
                        ),
                        loading: () => l10n.loading,
                        error: (_, _) => l10n.unknown,
                      ),
                trailing: IconButton(
                  icon: const Icon(Icons.key_rounded),
                  tooltip: l10n.trackerOwnApp,
                  onPressed: () => _editApp(tracker),
                ),
                isLast: widget.isLast && tracker == _order.last,
                onTap: () => _onTap(tracker),
              ),
          ],
        ),
      ),
    );
  }

  String _subtitle(
    AppLocalizations l10n,
    TrackerKeys keys,
    Tracker tracker, {
    required bool signedIn,
  }) {
    if (signedIn) return l10n.trackerConnected;
    if (!keys.isConfigured(tracker)) return l10n.trackerNotSetUp;
    if (keys.usesOwnApp(tracker)) return l10n.trackerOwnAppInUse;
    return l10n.notLoggedIn;
  }

  Future<void> _onTap(Tracker tracker) async {
    if (_busy != null) return;
    final l10n = AppLocalizations.of(context)!;
    final keys = ref.read(trackerKeysProvider);
    await keys.ready;
    final service = _service(tracker);
    final signedIn = await service.isLoggedIn;
    if (!mounted) return;

    if (signedIn) {
      if (await _confirmDisconnect(l10n, tracker)) {
        await service.logout();
        ref.invalidate(trackingAuthProvider);
      }
      _refocus(tracker);
      return;
    }

    if (!keys.isConfigured(tracker)) {
      // Signing in with no API app only reaches the tracker's error page.
      await _editApp(tracker);
      return;
    }

    setState(() => _busy = tracker);
    final SignInResult result;
    try {
      result = await _signIn(tracker, service);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
    if (!mounted) return;
    ref.invalidate(trackingAuthProvider);
    final notifications = ref.read(notificationServiceProvider);
    switch (result) {
      case SignInResult.signedIn:
        notifications.showSuccess(
          l10n.trackerConnectedTo(tracker.label),
          title: tracker.label,
          icon: Icons.sync_rounded,
        );
      case SignInResult.failed:
        notifications.showError(
          l10n.trackerSignInFailed(tracker.label),
          title: tracker.label,
          icon: Icons.sync_problem_rounded,
        );
      case SignInResult.cancelled:
        break;
    }
    _refocus(tracker);
  }

  Future<SignInResult> _signIn(Tracker tracker, TrackingService service) async {
    try {
      switch (tracker) {
        case Tracker.simkl:
        case Tracker.trakt:
          return await _deviceCode(tracker, service);
        case Tracker.myAnimeList:
        case Tracker.aniList:
          final keys = ref.read(trackerKeysProvider);
          final signIn = TrackerSignIn(
            run: SignInRunner(
              context,
              provider: tracker.label,
              tv: ref.read(deviceProfileProvider).value?.isTv ?? false,
            ).call,
            malClientId: keys[TrackerKey.malClientId],
            anilistClientId: keys[TrackerKey.aniListClientId],
          );
          return tracker == Tracker.myAnimeList
              ? await signIn.myAnimeList(service as MalService)
              : await signIn.aniList(service as AniListService);
      }
    } catch (error, stack) {
      talker.error(
        'TrackerAccountTiles: ${tracker.label} sign-in threw',
        error,
        stack,
      );
      return SignInResult.failed;
    }
  }

  /// A device-code sign-in (Simkl, Trakt): the code is shown in a dialog
  /// while the service polls for the token. Closing the dialog cancels it.
  Future<SignInResult> _deviceCode(
    Tracker tracker,
    TrackingService service,
  ) async {
    var cancelled = false;
    BuildContext? dialogContext;
    final success = await service.login(
      isCancelled: () => cancelled,
      onDeviceCodeGenerated: (url, code) async {
        if (!mounted) return;
        unawaited(
          showDialog<void>(
            context: context,
            builder: (ctx) {
              dialogContext = ctx;
              return TrackingAuthDialog(
                providerName: tracker.label,
                verificationUrl: url,
                userCode: code,
              );
            },
          ).then((_) {
            // Closed by the person, or below once the poll is over.
            cancelled = true;
            dialogContext = null;
          }),
        );
      },
    );
    final open = dialogContext;
    if (open != null && open.mounted) Navigator.of(open).pop();
    if (success) return SignInResult.signedIn;
    // A dialog closed before the poll ended is the person's choice, not a
    // failure; one still open when it ended means it timed out or was
    // refused. No dialog at all means the device code was never issued.
    return cancelled && open == null
        ? SignInResult.cancelled
        : SignInResult.failed;
  }

  Future<bool> _confirmDisconnect(
    AppLocalizations l10n,
    Tracker tracker,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.trackerDisconnectTitle(tracker.label)),
        content: Text(l10n.trackerDisconnectBody(tracker.label)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              l10n.trackerDisconnect,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _editApp(Tracker tracker) async {
    final l10n = AppLocalizations.of(context)!;
    final keys = ref.read(trackerKeysProvider);
    await keys.ready;
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => TrackerApiAppDialog(tracker: tracker, keys: keys),
    );
    if (!mounted) return;
    if (saved == true && keys.isConfigured(tracker)) {
      ref
          .read(notificationServiceProvider)
          .showSuccess(
            l10n.trackerOwnAppSaved(tracker.label),
            title: tracker.label,
            icon: Icons.key_rounded,
          );
    }
    _refocus(tracker);
  }

  void _refocus(Tracker tracker) {
    if (mounted) _focus[tracker]?.requestFocus();
  }
}

/// How to make an API app on [tracker]'s site, and the fields for its values.
class TrackerApiAppDialog extends StatefulWidget {
  const TrackerApiAppDialog({
    super.key,
    required this.tracker,
    required this.keys,
  });

  final Tracker tracker;
  final TrackerKeys keys;

  @override
  State<TrackerApiAppDialog> createState() => _TrackerApiAppDialogState();
}

class _TrackerApiAppDialogState extends State<TrackerApiAppDialog> {
  final Map<TrackerKey, TextEditingController> _fields = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final key in widget.tracker.keys) {
      _fields[key] = TextEditingController(text: widget.keys.saved(key));
    }
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  bool get _complete => _fields.entries
      .where((field) => field.key.required)
      .every((field) => field.value.text.trim().isNotEmpty);

  Future<void> _save(Map<TrackerKey, String> values) async {
    setState(() => _saving = true);
    try {
      await widget.keys.save(widget.tracker, values);
      if (mounted) Navigator.pop(context, true);
    } catch (error, stack) {
      talker.error('TrackerApiAppDialog: save failed', error, stack);
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final tracker = widget.tracker;
    return AlertDialog(
      title: Text(l10n.trackerOwnApp),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.trackerOwnAppIntro(tracker.label)),
              const SizedBox(height: 16),
              Text(l10n.trackerOwnAppStepCreate),
              _CopyableValue(value: tracker.developerPage, openable: true),
              const SizedBox(height: 12),
              Text(l10n.trackerOwnAppStepRedirect),
              _CopyableValue(value: tracker.redirect),
              const SizedBox(height: 12),
              Text(l10n.trackerOwnAppStepPaste),
              const SizedBox(height: 8),
              for (final entry in _fields.entries)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextField(
                    controller: entry.value,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: entry.key.required
                          ? entry.key.label
                          : l10n.trackerOptional(entry.key.label),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.keys.usesOwnApp(tracker))
          TextButton(
            onPressed: _saving ? null : () => _save(const {}),
            child: Text(l10n.trackerUseBuiltIn),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _saving || !_complete
              ? null
              : () => _save({
                  for (final entry in _fields.entries)
                    entry.key: entry.value.text,
                }),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// A value to type elsewhere: selectable, with a copy button, and an open
/// button when it's a page.
class _CopyableValue extends StatelessWidget {
  const _CopyableValue({required this.value, this.openable = false});

  final String value;
  final bool openable;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy_rounded, size: 18),
            tooltip: l10n.trackerCopy,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (context.mounted) {
                ScaffoldMessenger.maybeOf(context)
                    ?.showSnackBar(SnackBar(content: Text(l10n.trackerCopied)));
              }
            },
          ),
          if (openable)
            IconButton(
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              tooltip: l10n.openLink,
              onPressed: () => launchUrl(
                Uri.parse(value),
                mode: LaunchMode.externalApplication,
              ),
            ),
        ],
      ),
    );
  }
}
