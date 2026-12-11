import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/layout_constants.dart';
import '../../../core/vega/vega_provider.dart';
import '../../../core/vega/vega_repository.dart';
import '../../../core/vega/vega_source.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/custom_widgets.dart';
import '../../../shared/widgets/loading_indicator.dart';
import '../../../shared/widgets/text_input_dialog.dart';
import '../../extensions/phone/manage_from_phone.dart';
import '../../extensions/widgets/bulk_install.dart';
import 'vega_settings_dialog.dart';

/// Vega provider sources and the providers they offer: add a source by
/// shortcode or link, then install, update or remove its providers. What is
/// installed shows on Home and in search like every other provider.
class VegaProvidersScreen extends ConsumerStatefulWidget {
  const VegaProvidersScreen({super.key});

  @override
  ConsumerState<VegaProvidersScreen> createState() =>
      _VegaProvidersScreenState();
}

class _VegaProvidersScreenState extends ConsumerState<VegaProvidersScreen> {
  bool _adding = false;
  bool _refreshing = false;

  VegaRepository get _repo => ref.read(vegaRepositoryProvider);

  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  @override
  void initState() {
    super.initState();
    // The manifests aren't kept between launches: load them on open.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _repo.loaded;
      if (mounted && _repo.sources.isNotEmpty) {
        unawaited(_refresh(quiet: true));
      }
      // Which settings modules declare fields, for the gears.
      if (mounted) unawaited(_repo.learnSettings());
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
              ? _l10n.vegaUpToDate
              : _l10n.vegaUpdatesAvailable(updates),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _addSource() async {
    final input = await TextInputDialog.show(
      context,
      title: _l10n.vegaAddSourceTitle,
      message: _l10n.vegaAddSourceMessage,
      hintText: _l10n.vegaAddSourceHint,
      confirmLabel: _l10n.vegaAdd,
      keyboardType: TextInputType.url,
      showPasteButton: true,
      width: 480,
    );
    if (input == null || input.trim().isEmpty || !mounted) return;
    setState(() => _adding = true);
    try {
      final source = await _repo.addSource(input);
      final count = _repo.manifests[source.key]?.length ?? 0;
      _say(_l10n.vegaSourceAdded(source.key, count));
    } on VegaSourceException catch (error) {
      _say(error.message);
    } catch (error) {
      _say(_l10n.vegaAddSourceFailed('$error'));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _removeSource(VegaSource source) async {
    final count = _repo.installed.values
        .where((p) => p.source.key == source.key)
        .length;
    final l10n = _l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.vegaRemoveSourceTitle(source.key)),
        content: Text(l10n.vegaRemoveSourceBody(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.vegaRemove),
          ),
        ],
      ),
    );
    if (confirmed == true) await _repo.removeSource(source.key);
  }

  Future<void> _install(VegaSource source, VegaManifestEntry entry) async {
    try {
      await _repo.install(source, entry);
      _say(_l10n.vegaProviderInstalled(entry.displayName));
      unawaited(_repo.learnSettings());
    } catch (error) {
      _say(error.toString());
    }
  }

  /// Installs what [source] offers that isn't here (and isn't turned off by
  /// its author), and updates what was installed from it; see
  /// [planBulkInstall].
  Future<void> _installAll(VegaSource source) async {
    final updates = _repo.updates();
    final plan = planBulkInstall<VegaManifestEntry>(
      _repo.manifests[source.key] ?? const [],
      (entry) {
        final id = VegaProvider.idFor(source.key, entry.value);
        if (_repo.installed.containsKey(id)) {
          return updates.containsKey(id)
              ? BulkStanding.outdated
              : BulkStanding.current;
        }
        // Adult ones are installed one by one, never by a sweep.
        return entry.disabled || entry.adult
            ? BulkStanding.unavailable
            : BulkStanding.missing;
      },
    );
    await runBulkInstall<VegaManifestEntry>(
      context: context,
      repositoryName: source.key,
      plan: plan,
      nameOf: (entry) => entry.displayName,
      install: (entry) => _repo.install(source, entry),
    );
    unawaited(_repo.learnSettings());
  }

  Future<void> _configure(VegaInstalled plugin) async {
    final provider = _repo.providerFor(plugin.id);
    if (provider == null) return;
    final saved = await showVegaSettingsDialog(context, provider);
    if (saved) _say(_l10n.extensionSettingsSaved);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(vegaRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(_l10n.vegaProviders),
        actions: [
          ManageFromPhoneButton(
            target: () =>
                VegaPhoneTarget(_repo, inputHint: _l10n.vegaAddSourceHint),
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
                hasSources: repo.sources.isNotEmpty,
                adding: _adding,
                refreshing: _refreshing,
                updates: updates.length,
                onAdd: () => unawaited(_addSource()),
                onRefresh: () => unawaited(_refresh()),
              ),
              if (repo.sources.isEmpty) const _EmptyHint(),
              for (final source in repo.sources)
                _SourceCard(
                  source: source,
                  entries: repo.manifests[source.key],
                  error: repo.manifestErrors[source.key],
                  loading: _refreshing,
                  installed: {
                    for (final p in repo.installed.values)
                      if (p.source.key == source.key) p.entry.value: p,
                  },
                  updates: updates,
                  working: repo.working,
                  onRemove: () => unawaited(_removeSource(source)),
                  onInstallAll: () => unawaited(_installAll(source)),
                  onConfigure: (plugin) => unawaited(_configure(plugin)),
                  offersSettings: repo.offersSettings,
                  onRetry: () => unawaited(_refresh(quiet: true)),
                  onInstall: (entry) => unawaited(_install(source, entry)),
                  onUpdate: (id) => unawaited(
                    repo.update(id).then(
                      (_) => repo.learnSettings(),
                      onError: (Object e) => _say('$e'),
                    ),
                  ),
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
    required this.hasSources,
    required this.adding,
    required this.refreshing,
    required this.updates,
    required this.onAdd,
    required this.onRefresh,
  });

  final bool enabled;
  final ValueChanged<bool> onEnabled;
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
                    color: cs.tertiaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.bolt_rounded,
                    color: cs.onTertiaryContainer,
                    size: 22,
                  ),
                ),
                const SizedBox(width: LayoutConstants.spacingSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Vega',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        enabled ? l10n.vegaSwitchOn : l10n.vegaSwitchOff,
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
                            ? l10n.vegaChecking
                            : updates > 0
                            ? l10n.vegaCheckForUpdatesCount(updates)
                            : l10n.vegaCheckForUpdates,
                      ),
                    ),
                  CustomButton(
                    isPrimary: true,
                    onPressed: adding ? null : onAdd,
                    child: _Label(
                      busy: adding,
                      icon: Icons.add_circle_outline,
                      text: l10n.vegaAddSource,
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
        AppLocalizations.of(context)!.vegaEmpty,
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
    required this.entries,
    required this.error,
    required this.loading,
    required this.installed,
    required this.updates,
    required this.working,
    required this.onRemove,
    required this.onInstallAll,
    required this.onConfigure,
    required this.offersSettings,
    required this.onRetry,
    required this.onInstall,
    required this.onUpdate,
    required this.onUninstall,
  });

  final VegaSource source;
  final List<VegaManifestEntry>? entries;
  final String? error;
  final bool loading;

  /// This source's installed providers, by manifest value.
  final Map<String, VegaInstalled> installed;
  final Map<String, VegaManifestEntry> updates;
  final Set<String> working;
  final VoidCallback onRemove;
  final VoidCallback onInstallAll;
  final ValueChanged<VegaInstalled> onConfigure;
  final bool Function(VegaInstalled plugin) offersSettings;
  final VoidCallback onRetry;
  final ValueChanged<VegaManifestEntry> onInstall;
  final ValueChanged<String> onUpdate;
  final ValueChanged<String> onUninstall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final listed = entries;
    // Installed providers the manifest no longer lists still show, to remove.
    final orphans = [
      for (final plugin in installed.values)
        if (listed != null && !listed.any((e) => e.value == plugin.entry.value))
          plugin.entry,
    ];
    final rows = [...?listed, ...orphans];
    if (listed == null) rows.addAll(installed.values.map((p) => p.entry));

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
            leading: const Icon(Icons.source_rounded),
            title: Text(
              source.key,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              source.manifest,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (listed != null && listed.isNotEmpty)
                  IconButton(
                    tooltip: l10n.extensionsInstallAll,
                    icon: const Icon(Icons.download_for_offline_outlined),
                    onPressed: onInstallAll,
                  ),
                IconButton(
                  tooltip: l10n.vegaRemoveSource,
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
          for (final entry in rows)
            _ProviderRow(
              entry: entry,
              installed: installed[entry.value],
              update: installed[entry.value] == null
                  ? null
                  : updates[installed[entry.value]!.id],
              busy: working.contains(VegaProvider.idFor(source.key, entry.value)),
              onInstall: () => onInstall(entry),
              onConfigure: onConfigure,
              offersSettings: offersSettings,
              onUpdate: () => onUpdate(VegaProvider.idFor(source.key, entry.value)),
              onUninstall: () =>
                  onUninstall(VegaProvider.idFor(source.key, entry.value)),
            ),
        ],
      ),
    );
  }
}

class _ProviderRow extends StatelessWidget {
  const _ProviderRow({
    required this.entry,
    required this.installed,
    required this.update,
    required this.busy,
    required this.onInstall,
    required this.onConfigure,
    required this.offersSettings,
    required this.onUpdate,
    required this.onUninstall,
  });

  final VegaManifestEntry entry;
  final VegaInstalled? installed;
  final VegaManifestEntry? update;
  final bool busy;
  final VoidCallback onInstall;
  final ValueChanged<VegaInstalled> onConfigure;
  final bool Function(VegaInstalled plugin) offersSettings;
  final VoidCallback onUpdate;
  final VoidCallback onUninstall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final plugin = installed;
    final details = [
      plugin == null
          ? 'v${entry.version}'
          : l10n.vegaInstalledVersion(plugin.entry.version),
      if (update != null) l10n.vegaVersionAvailable(update!.version),
      // The manifest's region or category: Global, India, English, Anime...
      if (entry.type.trim() case final type when type.isNotEmpty)
        type[0].toUpperCase() + type.substring(1),
      if (entry.adult) '18+',
      // Said for an installed one too: it is why it stopped answering.
      if (entry.disabled) l10n.vegaTurnedOffByAuthor,
    ].join(' · ');

    final Widget trailing;
    if (busy) {
      trailing = const SizedBox(
        width: 24,
        height: 24,
        child: AppLoadingIndicator(
          constraints: BoxConstraints(maxWidth: 24, maxHeight: 24),
        ),
      );
    } else if (plugin == null) {
      trailing = IconButton(
        tooltip: l10n.install,
        icon: const Icon(Icons.download_rounded),
        onPressed: entry.disabled ? null : onInstall,
      );
    } else {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (update != null)
            IconButton(
              tooltip: l10n.vegaUpdate,
              icon: Icon(Icons.system_update_alt_rounded, color: cs.primary),
              onPressed: onUpdate,
            ),
          // Only providers whose settings module declares fields get the
          // gear (see VegaRepository.offersSettings).
          if (offersSettings(plugin))
            IconButton(
              tooltip: l10n.settings,
              icon: const Icon(Icons.settings_rounded),
              onPressed: () => onConfigure(plugin),
            ),
          IconButton(
            tooltip: l10n.vegaRemove,
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: onUninstall,
          ),
        ],
      );
    }

    return ListTile(
      enabled: plugin != null || !entry.disabled,
      leading: _Icon(url: entry.icon),
      title: Text(entry.displayName),
      subtitle: Text(details),
      trailing: trailing,
    );
  }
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
