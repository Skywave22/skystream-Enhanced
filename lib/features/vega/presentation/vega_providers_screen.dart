import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/layout_constants.dart';
import '../../../core/vega/vega_provider.dart';
import '../../../core/vega/vega_repository.dart';
import '../../../core/vega/vega_source.dart';
import '../../../shared/widgets/custom_widgets.dart';
import '../../../shared/widgets/loading_indicator.dart';
import '../../../shared/widgets/text_input_dialog.dart';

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

  @override
  void initState() {
    super.initState();
    // The manifests aren't kept between launches: load them on open.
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
              ? 'Everything is up to date'
              : '$updates update${updates == 1 ? '' : 's'} available',
        );
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _addSource() async {
    final input = await TextInputDialog.show(
      context,
      title: 'Add a Vega source',
      message:
          'A shortcode — Zenda-Cross, vega-org, or author@cb / author@gl / '
          'author@bb for Codeberg, GitLab or Bitbucket — or a link to a '
          'repository or its manifest.json.',
      hintText: 'Zenda-Cross',
      confirmLabel: 'Add',
      keyboardType: TextInputType.url,
      showPasteButton: true,
      width: 480,
    );
    if (input == null || input.trim().isEmpty || !mounted) return;
    setState(() => _adding = true);
    try {
      final source = await _repo.addSource(input);
      final count = _repo.manifests[source.key]?.length ?? 0;
      _say('Added ${source.key}: $count provider${count == 1 ? '' : 's'}');
    } on VegaSourceException catch (error) {
      _say(error.message);
    } catch (error) {
      _say('Could not add the source: $error');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _removeSource(VegaSource source) async {
    final count = _repo.installed.values
        .where((p) => p.source.key == source.key)
        .length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${source.key}?'),
        content: Text(
          count == 0
              ? 'The source is removed from this device.'
              : 'Its $count installed provider${count == 1 ? '' : 's'} '
                    '${count == 1 ? 'is' : 'are'} removed too.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _repo.removeSource(source.key);
  }

  Future<void> _install(VegaSource source, VegaManifestEntry entry) async {
    try {
      await _repo.install(source, entry);
      _say('${entry.displayName} installed');
    } catch (error) {
      _say(error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(vegaRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Vega Providers')),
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
                  onRetry: () => unawaited(_refresh(quiet: true)),
                  onInstall: (entry) => unawaited(_install(source, entry)),
                  onUpdate: (id) => unawaited(
                    repo.update(id).catchError((Object e) => _say('$e')),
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
                        enabled
                            ? 'Installed providers show on Home and in search'
                            : 'Off: installed providers are hidden',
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
                            ? 'Checking…'
                            : updates > 0
                            ? 'Check for updates ($updates)'
                            : 'Check for updates',
                      ),
                    ),
                  CustomButton(
                    isPrimary: true,
                    onPressed: adding ? null : onAdd,
                    child: _Label(
                      busy: adding,
                      icon: Icons.add_circle_outline,
                      text: 'Add source',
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
        'No sources yet. Add one with a shortcode such as Zenda-Cross or '
        'vega-org, or paste a GitHub or raw link to a providers repository.',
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
  final VoidCallback onRetry;
  final ValueChanged<VegaManifestEntry> onInstall;
  final ValueChanged<String> onUpdate;
  final ValueChanged<String> onUninstall;

  @override
  Widget build(BuildContext context) {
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
            trailing: IconButton(
              tooltip: 'Remove source',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: onRemove,
            ),
          ),
          if (error != null)
            ListTile(
              leading: Icon(Icons.error_outline_rounded, color: cs.error),
              title: Text(error!, style: TextStyle(color: cs.error)),
              trailing: TextButton(
                onPressed: loading ? null : onRetry,
                child: const Text('Retry'),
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
    required this.onUpdate,
    required this.onUninstall,
  });

  final VegaManifestEntry entry;
  final VegaInstalled? installed;
  final VegaManifestEntry? update;
  final bool busy;
  final VoidCallback onInstall;
  final VoidCallback onUpdate;
  final VoidCallback onUninstall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final plugin = installed;
    final details = [
      plugin == null ? 'v${entry.version}' : 'Installed v${plugin.entry.version}',
      if (update != null) 'v${update!.version} available',
      if (entry.adult) '18+',
      if (entry.disabled && plugin == null) 'Turned off by its author',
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
        tooltip: 'Install',
        icon: const Icon(Icons.download_rounded),
        onPressed: entry.disabled ? null : onInstall,
      );
    } else {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (update != null)
            IconButton(
              tooltip: 'Update',
              icon: Icon(Icons.system_update_alt_rounded, color: cs.primary),
              onPressed: onUpdate,
            ),
          IconButton(
            tooltip: 'Remove',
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
