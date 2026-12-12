import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';
import '../../../core/seanime/seanime_extension.dart';
import '../../../core/seanime/seanime_provider.dart';
import '../../../core/seanime/seanime_repository.dart';
import '../../../core/utils/layout_constants.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/custom_widgets.dart';
import '../../../shared/widgets/loading_indicator.dart';
import '../../../shared/widgets/text_input_dialog.dart';
import '../../extensions/phone/manage_from_phone.dart';
import '../../extensions/widgets/bulk_install.dart';
import '../../tracking/presentation/tracking_auth_provider.dart';

/// Seanime marketplaces and the extensions they list: add a marketplace or a
/// manifest by link, then install, update, configure or remove its streaming
/// and torrent extensions. What is installed shows on Home and in search;
/// titles come from AniList, so the person logs in to it first.
class SeanimeExtensionsScreen extends ConsumerStatefulWidget {
  const SeanimeExtensionsScreen({super.key});

  @override
  ConsumerState<SeanimeExtensionsScreen> createState() =>
      _SeanimeExtensionsScreenState();
}

class _SeanimeExtensionsScreenState
    extends ConsumerState<SeanimeExtensionsScreen> {
  bool _adding = false;
  bool _refreshing = false;

  SeanimeRepository get _repo => ref.read(seanimeRepositoryProvider);

  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  @override
  void initState() {
    super.initState();
    // The marketplaces aren't kept between launches: load them on open.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _repo.loaded;
      if (mounted && _repo.sources.isNotEmpty) {
        unawaited(_refresh(quiet: true));
      }
    });
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refresh({bool quiet = false}) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      final updates = await _repo.refresh();
      if (!quiet) {
        _say(
          updates == 0
              ? _l10n.seanimeUpToDate
              : _l10n.seanimeUpdatesAvailable(updates),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  /// The suggested marketplaces not yet added, then any link.
  Future<void> _addSource() async {
    final added = {for (final s in _repo.sources) s.url};
    final suggested = [
      for (final s in seanimeSuggestedSources)
        if (!added.contains(s.url)) s,
    ];
    String? input;
    if (suggested.isEmpty) {
      input = await _askForLink();
    } else {
      final picked = await showDialog<String>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: Text(_l10n.seanimeAddSourceTitle),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                _l10n.seanimeSuggestedSources,
                style: Theme.of(dialogContext).textTheme.labelLarge,
              ),
            ),
            for (final source in suggested)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, source.url),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.storefront_rounded),
                  title: Text(source.displayName),
                ),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, ''),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.link_rounded),
                title: Text(_l10n.seanimeOtherLink),
              ),
            ),
          ],
        ),
      );
      if (picked == null || !mounted) return;
      input = picked.isEmpty ? await _askForLink() : picked;
    }
    if (input == null || input.trim().isEmpty || !mounted) return;
    setState(() => _adding = true);
    try {
      final source = await _repo.addSource(input);
      final count = _repo.manifests[source.key]?.length ?? 0;
      _say(_l10n.seanimeSourceAdded(source.displayName, count));
    } on SeanimeSourceException catch (error) {
      _say(error.message);
    } catch (error) {
      _say(_l10n.seanimeAddSourceFailed('$error'));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<String?> _askForLink() => TextInputDialog.show(
    context,
    title: _l10n.seanimeAddSourceTitle,
    message: _l10n.seanimeAddSourceMessage,
    hintText: _l10n.seanimeAddSourceHint,
    confirmLabel: _l10n.seanimeAdd,
    keyboardType: TextInputType.url,
    showPasteButton: true,
    width: 480,
  );

  Future<void> _removeSource(SeanimeSource source) async {
    final count = _repo.installed.values
        .where((e) => e.source.key == source.key)
        .length;
    final l10n = _l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.seanimeRemoveSourceTitle(source.displayName)),
        content: Text(l10n.seanimeRemoveSourceBody(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.seanimeRemove),
          ),
        ],
      ),
    );
    if (confirmed == true) await _repo.removeSource(source.key);
  }

  Future<void> _install(SeanimeSource source, SeanimeManifest manifest) async {
    try {
      await _repo.install(source, manifest);
      _say(_l10n.seanimeExtensionInstalled(manifest.name));
      // One that will not run before its settings are saved asks for them
      // now, while the person is here (Seanime opens its form the same way).
      final ext = _repo.installed[SeanimeProvider.idFor(manifest.id)];
      if (ext != null && ext.needsSetup && mounted) await _configure(ext);
    } catch (error) {
      _say(error.toString());
    }
  }

  /// Installs what [source] lists that runs here and isn't installed, and
  /// updates what was installed from it; see [planBulkInstall].
  Future<void> _installAll(SeanimeSource source) async {
    final updates = _repo.updates();
    final runnable = [
      ...?_repo.manifests[source.key]?.where((m) => m.isSupported),
    ];
    final plan = planBulkInstall<SeanimeManifest>(runnable, (manifest) {
      final id = SeanimeProvider.idFor(manifest.id);
      final ext = _repo.installed[id];
      if (ext == null) return BulkStanding.missing;
      if (ext.source.key != source.key) return BulkStanding.otherRepository;
      return updates.containsKey(id)
          ? BulkStanding.outdated
          : BulkStanding.current;
    });
    await runBulkInstall<SeanimeManifest>(
      context: context,
      repositoryName: source.displayName,
      plan: plan,
      nameOf: (manifest) => manifest.name,
      install: (manifest) => _repo.install(source, manifest),
    );
  }

  Future<void> _configure(SeanimeInstalled ext) async {
    // No screen is made up for an extension that declares no settings.
    if (!ext.manifest.hasSettings) return;
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _SettingsDialog(installed: ext),
    );
    if (values == null || !mounted) return;
    await _repo.setPreferences(ext.id, values);
    _say(_l10n.seanimeSettingsSaved);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(seanimeRepositoryProvider);
    final loggedIn =
        ref.watch(trackingAuthProvider).value?['anilist'] ?? true;
    return Scaffold(
      appBar: AppBar(
        title: Text(_l10n.seanimeExtensions),
        actions: [
          ManageFromPhoneButton(
            target: () => SeanimePhoneTarget(
              _repo,
              inputHint: _l10n.seanimeAddSourceHint,
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final updates = repo.updates();
          return ListView(
            padding: const EdgeInsets.only(bottom: LayoutConstants.spacingLg),
            children: [
              _Header(
                enabled: repo.enabled,
                onEnabled: repo.setEnabled,
                includeDub: repo.includeDub,
                onIncludeDub: repo.setIncludeDub,
                hasSources: repo.sources.isNotEmpty,
                adding: _adding,
                refreshing: _refreshing,
                updates: updates.length,
                onAdd: () => unawaited(_addSource()),
                onRefresh: () => unawaited(_refresh()),
              ),
              if (!loggedIn)
                _LoginCard(
                  onLogIn: () =>
                      unawaited(const AccountSettingsRoute().push<void>(context)),
                ),
              if (repo.sources.isEmpty) const _EmptyHint(),
              for (final source in repo.sources)
                _SourceCard(
                  source: source,
                  manifests: repo.manifests[source.key],
                  error: repo.manifestErrors[source.key],
                  loading: _refreshing,
                  installed: {
                    for (final e in repo.installed.values)
                      if (e.source.key == source.key) e.manifest.id: e,
                  },
                  updates: updates,
                  working: repo.working,
                  onRemove: () => unawaited(_removeSource(source)),
                  onInstallAll: () => unawaited(_installAll(source)),
                  onRetry: () => unawaited(_refresh(quiet: true)),
                  onInstall: (m) => unawaited(_install(source, m)),
                  onUpdate: (id) => unawaited(
                    repo.update(id).catchError((Object e) => _say('$e')),
                  ),
                  onConfigure: (ext) => unawaited(_configure(ext)),
                  onUninstall: (id) => unawaited(repo.uninstall(id)),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.enabled,
    required this.onEnabled,
    required this.includeDub,
    required this.onIncludeDub,
    required this.hasSources,
    required this.adding,
    required this.refreshing,
    required this.updates,
    required this.onAdd,
    required this.onRefresh,
  });

  final bool enabled;
  final ValueChanged<bool> onEnabled;
  final bool includeDub;
  final ValueChanged<bool> onIncludeDub;
  final bool hasSources;
  final bool adding;
  final bool refreshing;
  final int updates;
  final VoidCallback onAdd;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.all(LayoutConstants.spacingMd),
      child: Padding(
        padding: const EdgeInsets.all(LayoutConstants.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: cs.onSecondaryContainer,
                    size: 22,
                  ),
                ),
                const SizedBox(width: LayoutConstants.spacingSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.seanimeExtensions,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        enabled ? l10n.seanimeSwitchOn : l10n.seanimeSwitchOff,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: LayoutConstants.spacingXs),
                CustomSwitch(value: enabled, onChanged: onEnabled),
              ],
            ),
            const SizedBox(height: LayoutConstants.spacingSm),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.seanimeIncludeDub,
                        style: theme.textTheme.bodyLarge,
                      ),
                      Text(
                        l10n.seanimeIncludeDubSubtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: LayoutConstants.spacingXs),
                CustomSwitch(value: includeDub, onChanged: onIncludeDub),
              ],
            ),
            const SizedBox(height: LayoutConstants.spacingMd),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: LayoutConstants.spacingSm,
                runSpacing: LayoutConstants.spacingXs,
                children: [
                  if (hasSources)
                    CustomButton(
                      isOutlined: true,
                      onPressed: refreshing ? null : onRefresh,
                      child: _Label(
                        busy: refreshing,
                        icon: Icons.refresh_rounded,
                        text: refreshing
                            ? l10n.seanimeChecking
                            : updates > 0
                            ? l10n.seanimeCheckForUpdatesCount(updates)
                            : l10n.seanimeCheckForUpdates,
                      ),
                    ),
                  CustomButton(
                    isPrimary: true,
                    onPressed: adding ? null : onAdd,
                    child: _Label(
                      busy: adding,
                      icon: Icons.add_circle_outline,
                      text: l10n.seanimeAddSource,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoginCard extends StatelessWidget {
  const _LoginCard({required this.onLogIn});

  final VoidCallback onLogIn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(
        LayoutConstants.spacingMd,
        0,
        LayoutConstants.spacingMd,
        LayoutConstants.spacingMd,
      ),
      color: cs.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(LayoutConstants.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_person_rounded, color: cs.onErrorContainer),
                const SizedBox(width: LayoutConstants.spacingSm),
                Expanded(
                  child: Text(
                    l10n.seanimeLoginNeeded,
                    style: TextStyle(color: cs.onErrorContainer),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onLogIn,
                child: Text(l10n.seanimeLogIn),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: LayoutConstants.spacingLg,
        vertical: LayoutConstants.spacingMd,
      ),
      child: Text(
        AppLocalizations.of(context)!.seanimeEmpty,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.source,
    required this.manifests,
    required this.error,
    required this.loading,
    required this.installed,
    required this.updates,
    required this.working,
    required this.onRemove,
    required this.onInstallAll,
    required this.onRetry,
    required this.onInstall,
    required this.onUpdate,
    required this.onConfigure,
    required this.onUninstall,
  });

  final SeanimeSource source;
  final List<SeanimeManifest>? manifests;
  final String? error;
  final bool loading;

  /// This source's installed extensions, by manifest id.
  final Map<String, SeanimeInstalled> installed;
  final Map<String, SeanimeManifest> updates;
  final Set<String> working;
  final VoidCallback onRemove;
  final VoidCallback onInstallAll;
  final VoidCallback onRetry;
  final ValueChanged<SeanimeManifest> onInstall;
  final ValueChanged<String> onUpdate;
  final ValueChanged<SeanimeInstalled> onConfigure;
  final ValueChanged<String> onUninstall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final listed = manifests;
    final runnable = [...?listed?.where((m) => m.isSupported)];
    final hidden = (listed?.length ?? 0) - runnable.length;
    // Installed extensions the source no longer lists still show, to remove.
    final rows = [
      ...runnable,
      for (final ext in installed.values)
        if (!runnable.any((m) => m.id == ext.manifest.id)) ext.manifest,
    ];

    return Card(
      margin: const EdgeInsets.fromLTRB(
        LayoutConstants.spacingMd,
        0,
        LayoutConstants.spacingMd,
        LayoutConstants.spacingMd,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(Icons.storefront_rounded),
            title: Text(
              source.displayName,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              source.url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (runnable.isNotEmpty)
                  IconButton(
                    tooltip: l10n.extensionsInstallAll,
                    icon: const Icon(Icons.download_for_offline_outlined),
                    onPressed: onInstallAll,
                  ),
                IconButton(
                  tooltip: l10n.seanimeRemoveSource,
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: onRemove,
                ),
              ],
            ),
          ),
          if (error != null)
            ListTile(
              leading: Icon(Icons.error_outline_rounded, color: cs.error),
              title: Text(error!, style: TextStyle(color: cs.error)),
              trailing: TextButton(
                onPressed: loading ? null : onRetry,
                child: Text(l10n.retry),
              ),
            ),
          if (listed == null && error == null && loading)
            const Padding(
              padding: EdgeInsets.all(LayoutConstants.spacingMd),
              child: Center(
                child: AppLoadingIndicator(
                  constraints: BoxConstraints(maxWidth: 28, maxHeight: 28),
                ),
              ),
            ),
          for (final manifest in rows)
            _ExtensionRow(
              manifest: manifest,
              installed: installed[manifest.id],
              update: updates[SeanimeProvider.idFor(manifest.id)],
              busy: working.contains(SeanimeProvider.idFor(manifest.id)),
              onInstall: () => onInstall(manifest),
              onUpdate: () => onUpdate(SeanimeProvider.idFor(manifest.id)),
              onConfigure: onConfigure,
              onUninstall: () => onUninstall(SeanimeProvider.idFor(manifest.id)),
            ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                LayoutConstants.spacingMd,
                LayoutConstants.spacingXs,
                LayoutConstants.spacingMd,
                LayoutConstants.spacingMd,
              ),
              child: Text(
                l10n.seanimeHidden(hidden),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExtensionRow extends StatelessWidget {
  const _ExtensionRow({
    required this.manifest,
    required this.installed,
    required this.update,
    required this.busy,
    required this.onInstall,
    required this.onUpdate,
    required this.onConfigure,
    required this.onUninstall,
  });

  final SeanimeManifest manifest;
  final SeanimeInstalled? installed;
  final SeanimeManifest? update;
  final bool busy;
  final VoidCallback onInstall;
  final VoidCallback onUpdate;
  final ValueChanged<SeanimeInstalled> onConfigure;
  final VoidCallback onUninstall;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final ext = installed;
    final details = [
      if (ext != null)
        l10n.seanimeInstalledVersion(ext.manifest.version)
      else if (manifest.hasVersion)
        'v${manifest.version}',
      if (update != null) l10n.seanimeVersionAvailable(update!.version),
      manifest.type == SeanimeExtensionType.animeTorrent
          ? l10n.seanimeKindTorrent
          : l10n.seanimeKindStreaming,
      if (manifest.lang.isNotEmpty) manifest.lang.toUpperCase(),
      if (manifest.author.isNotEmpty) manifest.author,
      if (manifest.stars > 0) '★ ${manifest.stars}',
    ].join(' · ');
    final needsSetup = ext?.needsSetup ?? false;
    // The marketplace's verdict, worst first: what a person most needs to
    // know before installing.
    final badges = <(String, Color)>[
      if (manifest.broken) (l10n.extensionStatusBroken, cs.error),
      if (manifest.deprecated) (l10n.extensionStatusDeprecated, cs.error),
      if (manifest.inDevelopment) (l10n.extensionInDevelopment, cs.tertiary),
      if (manifest.working && !manifest.broken)
        (l10n.extensionStatusWorking, cs.primary),
    ];
    final about = [
      if (manifest.description.isNotEmpty) manifest.description,
      if (manifest.notes.isNotEmpty) manifest.notes,
    ].join('\n');

    final Widget trailing;
    if (busy) {
      trailing = const SizedBox(
        width: 24,
        height: 24,
        child: AppLoadingIndicator(
          constraints: BoxConstraints(maxWidth: 24, maxHeight: 24),
        ),
      );
    } else if (ext == null) {
      trailing = IconButton(
        tooltip: l10n.install,
        icon: const Icon(Icons.download_rounded),
        onPressed: onInstall,
      );
    } else {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (update != null)
            IconButton(
              tooltip: l10n.seanimeUpdate,
              icon: Icon(Icons.system_update_alt_rounded, color: cs.primary),
              onPressed: onUpdate,
            ),
          // Only an extension whose manifest declares userConfig fields
          // gets the gear (see SeanimeManifest.hasSettings).
          if (ext.manifest.hasSettings)
            IconButton(
              tooltip: l10n.seanimeExtensionSettings,
              icon: Icon(
                Icons.settings_rounded,
                color: needsSetup ? cs.error : null,
              ),
              onPressed: () => onConfigure(ext),
            ),
          IconButton(
            tooltip: l10n.seanimeRemove,
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: onUninstall,
          ),
        ],
      );
    }

    return ListTile(
      leading: _Icon(url: manifest.icon),
      title: Text(manifest.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(details, maxLines: 2, overflow: TextOverflow.ellipsis),
          if (badges.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Wrap(
                spacing: 4,
                runSpacing: 2,
                children: [
                  for (final (text, color) in badges)
                    _Badge(text: text, color: color),
                ],
              ),
            ),
          if (needsSetup)
            Text(l10n.seanimeNeedsSetup, style: TextStyle(color: cs.error)),
          if (about.isNotEmpty)
            Text(about, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
      isThreeLine: badges.isNotEmpty || needsSetup || about.isNotEmpty,
      trailing: trailing,
    );
  }
}

/// An extension's `userConfig` fields, filled with what the person set or
/// their defaults; pops with every field's value on save.
class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog({required this.installed});

  final SeanimeInstalled installed;

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late final Map<String, String> _values = {
    ...widget.installed.effectivePrefs,
  };

  /// The text fields' controllers, by setting name.
  final Map<String, TextEditingController> _text = {};

  /// Secret fields (a key, a token, a cookie) the person chose to show.
  final Set<String> _revealed = {};

  static final RegExp _secret = RegExp(
    r'(api[-_]?key|token|secret|password|passwd|cookie|userkey|auth)',
    caseSensitive: false,
  );

  @override
  void initState() {
    super.initState();
    for (final field in widget.installed.manifest.configFields) {
      if (field.type == 'switch' || _picksFromList(field)) continue;
      _text[field.name] = TextEditingController(
        text: _values[field.name] ?? '',
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// A select with options to pick from; one without any is typed instead
  /// of drawn as an empty list.
  static bool _picksFromList(SeanimeConfigField field) =>
      field.type == 'select' && field.options.isNotEmpty;

  /// What Seanime writes under a field - "Default: …" - after the
  /// manifest's own description, when there is either.
  String? _help(SeanimeConfigField field, AppLocalizations l10n) {
    final shown = _picksFromList(field)
        ? field.options
              .where((o) => o.value == field.defaultValue)
              .map((o) => o.label)
              .firstOrNull
        : field.defaultValue;
    final lines = [
      if (field.description.isNotEmpty) field.description,
      // A secret's default is not shown, as its value is not.
      if (shown != null &&
          shown.isNotEmpty &&
          field.type != 'switch' &&
          !_secret.hasMatch(field.name))
        l10n.seanimeSettingDefault(shown),
    ];
    return lines.isEmpty ? null : lines.join('\n');
  }

  Widget _field(SeanimeConfigField field) {
    final l10n = AppLocalizations.of(context)!;
    switch (field.type) {
      case 'switch':
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(field.label),
          subtitle: field.description.isEmpty ? null : Text(field.description),
          value: _values[field.name] == 'true',
          onChanged: (on) => setState(() => _values[field.name] = '$on'),
        );
      case 'select' when _picksFromList(field):
        final current = _values[field.name];
        return DropdownButtonFormField<String>(
          initialValue: field.options.any((o) => o.value == current)
              ? current
              : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: field.label,
            helperText: _help(field, l10n),
            helperMaxLines: 4,
          ),
          items: [
            for (final option in field.options)
              DropdownMenuItem(value: option.value, child: Text(option.label)),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _values[field.name] = value);
          },
        );
      default:
        final secret = _secret.hasMatch(field.name);
        final hidden = secret && !_revealed.contains(field.name);
        return TextField(
          controller: _text[field.name],
          obscureText: hidden,
          autocorrect: !secret,
          enableSuggestions: !secret,
          decoration: InputDecoration(
            labelText: field.label,
            helperText: _help(field, l10n),
            helperMaxLines: 4,
            suffixIcon: secret
                ? IconButton(
                    icon: Icon(
                      hidden
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                    ),
                    onPressed: () => setState(() {
                      if (!_revealed.remove(field.name)) {
                        _revealed.add(field.name);
                      }
                    }),
                  )
                : null,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fields = widget.installed.manifest.configFields;
    final installed = widget.installed;
    // Seanime's warning above the form when the extension will not run
    // before it is saved.
    final warning = !installed.needsSetup
        ? null
        : installed.configOutdated
        ? l10n.seanimeSettingsOutdated
        : l10n.seanimeSettingsRequired;
    return AlertDialog(
      title: Text(l10n.seanimeSettingsTitle(widget.installed.manifest.name)),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (warning != null)
                Padding(
                  padding: const EdgeInsets.only(
                    bottom: LayoutConstants.spacingMd,
                  ),
                  child: Text(
                    warning,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              for (final field in fields)
                Padding(
                  padding: const EdgeInsets.only(
                    bottom: LayoutConstants.spacingSm,
                  ),
                  child: _field(field),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, {
            ..._values,
            for (final entry in _text.entries) entry.key: entry.value.text,
          }),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: color.withValues(alpha: 0.4)),
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: color,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _Icon extends StatelessWidget {
  const _Icon({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fallback = Icon(Icons.movie_filter_rounded, color: cs.onSurfaceVariant);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 36,
        height: 36,
        child: url.startsWith('http')
            ? Image.network(
                url,
                fit: BoxFit.cover,
                cacheWidth: 96,
                errorBuilder: (_, _, _) => fallback,
              )
            : fallback,
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.busy, required this.icon, required this.text});

  final bool busy;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (busy)
        const SizedBox(
          width: 16,
          height: 16,
          child: AppLoadingIndicator(
            constraints: BoxConstraints(maxWidth: 16, maxHeight: 16),
          ),
        )
      else
        Icon(icon, size: 18),
      const SizedBox(width: 8),
      Text(text),
    ],
  );
}
