import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aniyomi/aniyomi_models.dart';
import '../../../core/aniyomi/aniyomi_repository.dart';
import '../../../core/extensions/extension_manager.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/text_input_dialog.dart';
import '../../home/presentation/home_provider.dart';

/// Settings → Aniyomi Extensions: matches CloudStream Extensions layout with
/// Installed / Repositories tabs, global toggle, and Add Repository button.
class AniyomiExtensionPage extends ConsumerStatefulWidget {
  const AniyomiExtensionPage({super.key});

  @override
  ConsumerState<AniyomiExtensionPage> createState() =>
      _AniyomiExtensionPageState();
}

class _AniyomiExtensionPageState extends ConsumerState<AniyomiExtensionPage> {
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

  Future<void> _addRepository() async {
    final messenger = ScaffoldMessenger.of(context);
    final url = await TextInputDialog.show(
      context,
      title: 'Add Aniyomi Repository',
      message: 'Enter an Aniyomi repository index URL (index.min.json).',
      hintText: 'https://raw.githubusercontent.com/.../index.min.json',
      confirmLabel: 'Add',
      keyboardType: TextInputType.url,
    );
    if (url == null || url.trim().isEmpty || !mounted) return;
    setState(() => _adding = true);
    try {
      await ref.read(aniyomiRepositoryProvider).addRepository(url.trim());
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Failed to add: $e')));
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _refreshAll() async {
    setState(() => _refreshing = true);
    try {
      await ref.read(aniyomiRepositoryProvider).fetchRepositories();
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  /// Lands Home on what was just installed. Without this the provider picker
  /// keeps the person on whatever they had — which may show nothing — and a
  /// successful install looks like it did not take.
  void _onInstalled(AnPluginInfo plugin) {
    final id = AniyomiProvider.idFor(plugin.internalName, plugin.name);
    final matches = ref
        .read(extensionManagerProvider)
        .where((p) => p.packageName == id)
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
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: const Text('Aniyomi Extensions'),
          actions: [
            if (_refreshing)
              const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh repositories',
                onPressed: _refreshAll,
              ),
          ],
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
            child: Column(
              children: [
                _Header(
                  enabled: _enabled,
                  adding: _adding,
                  onToggle: (v) {
                    ref.read(aniyomiRepositoryProvider).setEnabled(v);
                    setState(() => _enabled = v);
                  },
                  onAddRepository: _addRepository,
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
                        onChanged: () => setState(() {}),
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
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.enabled,
    required this.adding,
    required this.onToggle,
    required this.onAddRepository,
  });

  final bool enabled;
  final bool adding;
  final ValueChanged<bool> onToggle;
  final VoidCallback onAddRepository;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.extension_rounded,
                  color: colors.primary,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aniyomi',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Providers from installed extensions appear on Home, in search and in the provider list.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Switch(value: enabled, onChanged: onToggle),
            ],
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: adding ? null : onAddRepository,
              icon: adding
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_circle_outline_rounded),
              label: const Text('Add Repository'),
            ),
          ),
        ],
      ),
    );
  }
}

class _InstalledTab extends StatelessWidget {
  const _InstalledTab({required this.repo, required this.onChanged});

  final AniyomiRepository repo;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final installed = repo.installed.values.toList();

    if (installed.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.extension_off_rounded,
                size: 56,
                color: colors.primary.withValues(alpha: 0.75),
              ),
              const SizedBox(height: 16),
              Text(
                'No Extensions Installed',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Browse the Repositories tab to discover and install extensions.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: installed.length,
      itemBuilder: (context, index) {
        final plugin = installed[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: const Icon(Icons.extension_rounded),
            title: Text(plugin.info.name),
            subtitle: Text(
              plugin.info.languages.isNotEmpty
                  ? '${plugin.info.languages.join(', ')} • v${plugin.info.version}'
                  : 'v${plugin.info.version}',
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: l10n.cloudStreamRemove,
              onPressed: () async {
                await repo.removePlugin(plugin.info.internalName);
                onChanged();
              },
            ),
          ),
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final repos = repo.repositories;

    if (repos.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.source_outlined,
                size: 56,
                color: colors.primary.withValues(alpha: 0.75),
              ),
              const SizedBox(height: 16),
              Text(
                'No Repositories Added',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Tap Add Repository above to add an Aniyomi index.min.json URL.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: repos.length,
      itemBuilder: (context, index) {
        final item = repos[index];
        return _RepositoryCard(
          repository: item,
          installedIds: repo.installed.keys.toSet(),
          onInstall: (plugin) async {
            final messenger = ScaffoldMessenger.of(context);
            try {
              await repo.installPluginFromUrl(plugin);
              onChanged();
              onInstalled(plugin);
              messenger.showSnackBar(
                SnackBar(content: Text('Installed ${plugin.name}')),
              );
            } catch (e) {
              messenger.showSnackBar(
                SnackBar(content: Text('Failed to install ${plugin.name}: $e')),
              );
            }
          },
          onRemove: () {
            repo.repositories.removeAt(index);
            onChanged();
          },
        );
      },
    );
  }
}

class _RepositoryCard extends StatefulWidget {
  const _RepositoryCard({
    required this.repository,
    required this.installedIds,
    required this.onInstall,
    required this.onRemove,
  });

  final AnRepository repository;
  final Set<String> installedIds;
  final Future<void> Function(AnPluginInfo plugin) onInstall;
  final VoidCallback onRemove;

  @override
  State<_RepositoryCard> createState() => _RepositoryCardState();
}

class _RepositoryCardState extends State<_RepositoryCard> {
  final Set<String> _installing = {};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final repository = widget.repository;
    final hasError = repository.error != null;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        leading: Icon(
          hasError ? Icons.error_outline_rounded : Icons.folder_open_rounded,
          color: hasError ? colors.error : colors.primary,
        ),
        title: Text(
          repository.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          hasError
              ? repository.error!
              : '${repository.plugins.length} plugins • ${repository.url}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: hasError ? colors.error : colors.onSurfaceVariant,
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline_rounded),
          tooltip: 'Remove repository',
          onPressed: widget.onRemove,
        ),
        children: [
          if (repository.plugins.isEmpty && !hasError)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No plugins found in this repository.'),
            )
          else
            for (final plugin in repository.plugins)
              ListTile(
                dense: true,
                title: Text(plugin.name),
                subtitle: Text(
                  [
                    if (plugin.languages.isNotEmpty)
                      plugin.languages.join(', '),
                    'v${plugin.version}',
                    if (plugin.description != null) plugin.description!,
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: widget.installedIds.contains(plugin.internalName)
                    ? Icon(Icons.check_circle_rounded, color: colors.primary)
                    : _installing.contains(plugin.internalName)
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : IconButton(
                            icon: const Icon(Icons.download_outlined),
                            tooltip: l10n.install,
                            onPressed: () async {
                              setState(() => _installing.add(plugin.internalName));
                              try {
                                await widget.onInstall(plugin);
                              } finally {
                                if (mounted) {
                                  setState(
                                    () => _installing.remove(plugin.internalName),
                                  );
                                }
                              }
                            },
                          ),
              ),
        ],
      ),
    );
  }
}
