import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aniyomi/aniyomi_models.dart';
import '../../../core/aniyomi/aniyomi_repository.dart';
import '../../../core/extensions/extension_manager.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/layout_constants.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/custom_widgets.dart';
import '../../../shared/widgets/loading_indicator.dart';
import '../../../shared/widgets/text_input_dialog.dart';
import '../../home/presentation/home_provider.dart';
import 'aniyomi_settings_dialog.dart';

/// Settings → Aniyomi Extensions: matches CloudStream Extensions layout with
/// Installed / Repositories tabs, global toggle, and Add Repository button.
class AniyomiExtensionPage extends ConsumerStatefulWidget {
  const AniyomiExtensionPage({super.key});

  @override
  ConsumerState<AniyomiExtensionPage> createState() =>
      _AniyomiExtensionPageState();
}

class _AniyomiExtensionPageState extends ConsumerState<AniyomiExtensionPage> {
  /// Lands Home on what was just installed. Matched by the extension itself,
  /// not by a computed id: the registered provider's name carries the source's
  /// own name and language ("AnimeOnsen (en)"), which the extension's display
  /// name never equals — an exact-id match found nothing and Home stayed on
  /// "Select Provider" after every install.
  void _onInstalled(AnPluginInfo plugin) {
    final matches = ref
        .read(extensionManagerProvider)
        .where(
          (p) =>
              p is AniyomiProvider &&
              p.plugin.info.internalName == plugin.internalName,
        )
        .toList();
    if (matches.isEmpty) return;
    ref.read(activeProviderProvider.notifier).set(matches.first);
    ref.invalidate(homeDataProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final repo = ref.watch(aniyomiRepositoryProvider);
    ref.watch(extensionManagerProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () {
              if (Navigator.of(context).canPop()) {
                Navigator.of(context).pop();
              } else {
                const SettingsRoute().go(context);
              }
            },
          ),
          title: Text(l10n.aniyomiExtensions),
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.installed),
              Tab(text: l10n.repositories),
            ],
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            // A D-pad (TV) moves through the screen in reading order.
            child: FocusTraversalGroup(
              policy: ReadingOrderTraversalPolicy(),
              child: Column(
                children: [
                  _Header(
                    onChanged: () {
                      if (mounted) setState(() {});
                    },
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _InstalledTab(
                          repo: repo,
                          onChanged: () {
                            if (mounted) setState(() {});
                          },
                        ),
                        _RepositoriesTab(
                          repo: repo,
                          onChanged: () {
                            if (mounted) setState(() {});
                          },
                          onInstalled: _onInstalled,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerStatefulWidget {
  const _Header({required this.onChanged});

  /// The repository list changed: the page rebuilds the tabs around it.
  final VoidCallback onChanged;

  @override
  ConsumerState<_Header> createState() => _HeaderState();
}

class _HeaderState extends ConsumerState<_Header> {
  bool _enabled = true;
  bool _adding = false;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    // What the last session left the global toggle at; the repository keeps it
    // across launches, and this page is what flips it from then on.
    _enabled = ref.read(aniyomiRepositoryProvider).enabled;
  }

  /// Installed plugins a repository offers a newer version of, across every
  /// repository that lists them.
  int _updateCount(AniyomiRepository repo) {
    var count = 0;
    for (final installed in repo.installed.values) {
      for (final repository in repo.repositories) {
        final newer = repository.plugins.any(
          (p) =>
              p.internalName == installed.info.internalName &&
              p.version > installed.info.version,
        );
        if (newer) {
          count++;
          break;
        }
      }
    }
    return count;
  }

  Future<void> _addRepository() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final url = await TextInputDialog.show(
      context,
      title: l10n.aniyomiAddRepositoryTitle,
      message: l10n.aniyomiAddRepositoryMessage,
      hintText: 'https://raw.githubusercontent.com/.../index.min.json',
      confirmLabel: l10n.cloudStreamAdd,
      keyboardType: TextInputType.url,
      showPasteButton: true,
      width: 480,
    );
    if (url == null || url.trim().isEmpty || !mounted) return;
    setState(() => _adding = true);
    try {
      final added = await ref
          .read(aniyomiRepositoryProvider)
          .addRepository(url.trim());
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              l10n.cloudStreamRepositoryAdded(added.plugins.length, added.name),
            ),
          ),
        );
        widget.onChanged();
        DefaultTabController.of(context).animateTo(1);
      }
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.cloudStreamCouldNotAdd('$error'))),
        );
        widget.onChanged();
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _refresh() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    setState(() => _refreshing = true);
    try {
      final repo = ref.read(aniyomiRepositoryProvider);
      await repo.fetchRepositories();
      final updates = _updateCount(repo);
      final failed = repo.repositories
          .where((r) => r.error != null)
          .map((r) => r.name)
          .join(', ');
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              [
                if (updates == 0)
                  l10n.cloudStreamUpToDate
                else
                  l10n.cloudStreamUpdatesAvailable(updates),
                if (failed.isNotEmpty) l10n.cloudStreamCouldNotCheck(failed),
              ].join(' · '),
            ),
          ),
        );
        widget.onChanged();
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(aniyomiRepositoryProvider);
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final updates = _updateCount(repo);

    return Card(
      margin: const EdgeInsets.fromLTRB(
        LayoutConstants.spacingMd,
        LayoutConstants.spacingMd,
        LayoutConstants.spacingMd,
        LayoutConstants.spacingXs,
      ),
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
                    Icons.extension_rounded,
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
                        l10n.aniyomi,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _enabled ? l10n.cloudStreamOn : l10n.aniyomiOff,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: LayoutConstants.spacingXs),
                // Identifiers for UI tests (Maestro reads Semantics, not keys).
                Semantics(
                  identifier: 'cs3-aniyomi-switch',
                  child: CustomSwitch(
                    key: const ValueKey('cs3_aniyomi_switch'),
                    value: _enabled,
                    onChanged: (value) {
                      ref.read(aniyomiRepositoryProvider).setEnabled(value);
                      setState(() => _enabled = value);
                    },
                  ),
                ),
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
                  if (repo.repositories.isNotEmpty)
                    CustomButton(
                      isOutlined: true,
                      onPressed: _refreshing ? null : () => unawaited(_refresh()),
                      child: _ButtonLabel(
                        busy: _refreshing,
                        icon: Icons.refresh_rounded,
                        text: _refreshing
                            ? l10n.cloudStreamChecking
                            : (updates > 0
                                ? l10n.cloudStreamCheckUpdatesCount(updates)
                                : l10n.cloudStreamCheckUpdates),
                      ),
                    ),
                  CustomButton(
                    isPrimary: true,
                    onPressed: _adding ? null : () => unawaited(_addRepository()),
                    child: _ButtonLabel(
                      busy: _adding,
                      icon: Icons.add_circle_outline,
                      text: l10n.addRepository,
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

class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel({required this.busy, required this.icon, required this.text});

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

class _InstalledTab extends StatelessWidget {
  const _InstalledTab({required this.repo, required this.onChanged});

  final AniyomiRepository repo;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final installed = repo.installed.values.toList();

    if (installed.isEmpty) {
      return _Empty(
        icon: Icons.extension_off_outlined,
        title: l10n.noExtensionsInstalled,
        message: l10n.browseRepositoriesToInstall,
      );
    }
    return ListView.separated(
      padding: EdgeInsets.only(
        bottom: LayoutConstants.shellBottomContentPadding(context),
      ),
      itemCount: installed.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
      itemBuilder: (context, index) {
        final plugin = installed[index];
        return _PluginTile(
          repo: repo,
          info: plugin.info,
          installed: plugin,
          onChanged: onChanged,
        );
      },
    );
  }
}

class _RepositoriesTab extends StatelessWidget {
  const _RepositoriesTab({
    required this.repo,
    required this.onChanged,
    required this.onInstalled,
  });

  final AniyomiRepository repo;
  final VoidCallback onChanged;
  final void Function(AnPluginInfo plugin) onInstalled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final repositories = repo.repositories;

    if (repositories.isEmpty) {
      return _Empty(
        icon: Icons.snippet_folder_outlined,
        title: l10n.cloudStreamNoRepositories,
        message: l10n.aniyomiAddRepoDescription,
      );
    }
    return ListView(
      padding: EdgeInsets.only(
        bottom: LayoutConstants.shellBottomContentPadding(context),
      ),
      children: [
        for (final repository in repositories)
          _RepositoryCard(
            repo: repo,
            repository: repository,
            onChanged: onChanged,
            onInstalled: onInstalled,
          ),
      ],
    );
  }
}

class _RepositoryCard extends StatelessWidget {
  const _RepositoryCard({
    required this.repo,
    required this.repository,
    required this.onChanged,
    required this.onInstalled,
  });

  final AniyomiRepository repo;
  final AnRepository repository;
  final VoidCallback onChanged;
  final void Function(AnPluginInfo plugin) onInstalled;

  Future<void> _confirmRemove(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final remove = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.removeRepoConfirm(repository.name)),
        content: Text(l10n.removeRepoWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.cloudStreamRemove),
          ),
        ],
      ),
    );
    if (remove != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await repo.removeRepository(repository.url);
      onChanged();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.cloudStreamCouldNotRemove(repository.name, '$error'),
          ),
        ),
      );
    }
  }

  Future<void> _refresh(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    await repo.fetchRepositories();
    final fresh = repo.repositories
        .where((r) => r.url == repository.url)
        .firstOrNull;
    final failure = fresh?.error;
    if (failure != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.cloudStreamCouldNotCheckRepository(repository.name, failure),
          ),
        ),
      );
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final installedCount = repository.plugins
        .where((p) => repo.installed.containsKey(p.internalName))
        .length;

    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: LayoutConstants.spacingMd,
        vertical: LayoutConstants.spacingXs,
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('an_repo_${repository.url}'),
        shape: const Border(),
        collapsedShape: const Border(),
        initiallyExpanded: repository.plugins.length <= 12,
        title: Text(
          repository.name,
          style: theme.textTheme.titleMedium?.copyWith(
            color: cs.primary,
            fontWeight: FontWeight.bold,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          [
            l10n.cloudStreamRepositorySummary(
              repository.plugins.length,
              installedCount,
            ),
            if (repository.error != null) l10n.cloudStreamLastCheckFailed,
          ].join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(
            color: repository.error != null ? cs.error : cs.onSurfaceVariant,
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: LayoutConstants.spacingSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    repository.url,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: l10n.cloudStreamRefreshRepository,
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: () => unawaited(_refresh(context)),
                ),
                IconButton(
                  tooltip: l10n.removeRepository,
                  icon: Icon(Icons.delete_outline, color: cs.error),
                  onPressed: () => unawaited(_confirmRemove(context)),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          for (final plugin in repository.plugins)
            _PluginTile(
              repo: repo,
              info: plugin,
              installed: repo.installed[plugin.internalName],
              onChanged: onChanged,
              onInstalled: onInstalled,
            ),
        ],
      ),
    );
  }
}

class _PluginTile extends StatefulWidget {
  const _PluginTile({
    required this.repo,
    required this.info,
    required this.installed,
    required this.onChanged,
    this.onInstalled,
  });

  final AniyomiRepository repo;
  final AnPluginInfo info;
  final AnInstalledPlugin? installed;
  final VoidCallback onChanged;

  /// Fires on a fresh install (not an update): the provider lands on Home.
  final void Function(AnPluginInfo plugin)? onInstalled;

  @override
  State<_PluginTile> createState() => _PluginTileState();
}

class _PluginTileState extends State<_PluginTile> {
  bool _busy = false;

  /// A repository somewhere lists a newer version of this plugin.
  AnPluginInfo? get _newer {
    final installed = widget.installed;
    if (installed == null) return null;
    for (final repository in widget.repo.repositories) {
      for (final plugin in repository.plugins) {
        if (plugin.internalName == installed.info.internalName &&
            plugin.version > installed.info.version) {
          return plugin;
        }
      }
    }
    return null;
  }

  Future<void> _install(AnPluginInfo info, {required bool isUpdate}) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      await widget.repo.installPluginFromUrl(info);
      widget.onChanged();
      if (!isUpdate) widget.onInstalled?.call(info);
      final loadError = widget.repo.installed[info.internalName]?.loadError;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            loadError != null
                ? l10n.cloudStreamInstalledNotLoading(info.name, loadError)
                : (isUpdate
                    ? l10n.cloudStreamUpdated(info.name)
                    : l10n.cloudStreamInstalled(info.name)),
          ),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.cloudStreamFailed('${info.name}: $error'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uninstall() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      await widget.repo.removePlugin(widget.info.internalName);
      widget.onChanged();
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.cloudStreamUninstalled(widget.info.name))),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.cloudStreamFailed('${widget.info.name}: $error')),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final installed = widget.installed;
    final newer = _newer;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final status = switch (info.status) {
      0 => l10n.cloudStreamStatusDown,
      2 => l10n.cloudStreamStatusSlow,
      3 => l10n.cloudStreamStatusBeta,
      _ => null,
    };

    final details = [
      if (info.languages.isNotEmpty)
        info.languages.take(3).join(', ').toUpperCase(),
      if (info.authors.isNotEmpty) info.authors.take(2).join(', '),
      if (info.fileSize case final size? when size > 0) _size(size),
    ].join(' · ');

    final providers = installed?.providers.join(', ');

    return ListTile(
      key: ValueKey('an_plugin_${info.internalName}'),
      leading: _PluginIcon(url: info.iconUrl, name: info.name),
      title: Row(
        children: [
          Flexible(
            child: Text(info.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 6),
          _Chip(
            text: newer != null
                ? 'v${installed?.info.version} → v${newer.version}'
                : 'v${installed?.info.version ?? info.version}',
            color: newer != null ? cs.tertiary : cs.outline,
          ),
          if (status != null) ...[
            const SizedBox(width: 4),
            _Chip(text: status, color: info.isDown ? cs.error : cs.outline),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (details.isNotEmpty)
            Text(details, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (providers != null && providers.isNotEmpty)
            Text(
              l10n.cloudStreamProviders(providers),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          if (installed?.loadError != null)
            Text(
              l10n.cloudStreamCouldNotLoad(installed!.loadError!),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: cs.error),
            ),
        ],
      ),
      trailing: _busy
          ? const SizedBox(
              width: 24,
              height: 24,
              child: AppLoadingIndicator(
                constraints: BoxConstraints(maxWidth: 24, maxHeight: 24),
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (installed == null)
                  IconButton(
                    tooltip: l10n.install,
                    icon: const Icon(Icons.download_rounded),
                    onPressed: () => unawaited(_install(info, isUpdate: false)),
                  )
                else ...[
                  if (installed.hasSettings == true)
                    Semantics(
                      identifier: 'cs3-aniyomi-settings-${info.internalName}',
                      child: IconButton(
                        key: ValueKey('cs3_aniyomi_settings_${info.internalName}'),
                        tooltip: l10n.cloudStreamSettings,
                        icon: const Icon(Icons.tune_rounded),
                        onPressed: () =>
                            unawaited(showAniyomiSettingsDialog(context, installed)),
                      ),
                    ),
                  if (newer != null)
                    IconButton(
                      tooltip: l10n.cloudStreamUpdate,
                      icon: Icon(
                        Icons.system_update_alt_rounded,
                        color: cs.tertiary,
                      ),
                      onPressed: () =>
                          unawaited(_install(newer, isUpdate: true)),
                    ),
                  IconButton(
                    tooltip: l10n.cloudStreamUninstall,
                    icon: Icon(Icons.delete_outline, color: cs.error),
                    onPressed: () => unawaited(_uninstall()),
                  ),
                ],
              ],
            ),
    );
  }

  static String _size(int bytes) => bytes >= 1024 * 1024
      ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(bytes / 1024).ceil()} KB';
}

class _PluginIcon extends StatelessWidget {
  const _PluginIcon({required this.url, required this.name});

  final String? url;
  final String name;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fallback = Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: cs.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    final icon = url;
    if (icon == null || icon.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        icon,
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: color.withValues(alpha: 0.4)),
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: color,
        fontSize: 10,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.message});

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Scrolls when the tab is shorter than the message (a keyboard up, a phone on its side).
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LayoutConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: LayoutConstants.spacingMd),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LayoutConstants.spacingSm),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
