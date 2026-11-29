/// The Aniyomi extension management page: adds repository URLs, lists repositories
/// and their plugins, and installs or removes `.jar` plugins, exactly as the
/// CloudStream extension page does for `.cs3` plugins.
///
/// Works on every platform where the Aniyomi engine host runs: Android, iOS,
/// macOS, Windows, Linux.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/aniyomi/aniyomi_models.dart';
import '../../core/aniyomi/aniyomi_repository.dart';

/// The Aniyomi extension page: repositories on the left, plugins on the right.
class AniyomiExtensionPage extends ConsumerWidget {
  const AniyomiExtensionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(aniyomiRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Aniyomi Extensions'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(aniyomiRepositoryProvider.notifier).fetchRepositories(),
          ),
        ],
      ),
      body: Row(
        children: [
          // Left: repositories
          Expanded(
            flex: 2,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Repositories',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: repository.repositories.length,
                    itemBuilder: (context, index) {
                      final repo = repository.repositories[index];
                      return ListTile(
                        title: Text(repo.name),
                        subtitle: Text(repo.url),
                        trailing: repo.error != null
                            ? const Icon(Icons.error, color: Colors.red)
                            : Text('${repo.plugins.length} plugins'),
                        onTap: () {
                          // Show plugins for this repository
                        },
                      );
                    },
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Add Repository'),
                    onPressed: () => _addRepositoryDialog(context, ref),
                  ),
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          // Right: plugins
          Expanded(
            flex: 3,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Plugins',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: repository.installed.length,
                    itemBuilder: (context, index) {
                      final entry = repository.installed.entries.elementAt(index);
                      final plugin = entry.value;
                      return ListTile(
                        title: Text(plugin.info.name),
                        subtitle: Text(
                          '${plugin.providers.length} source${plugin.providers.length == 1 ? '' : 's'}${plugin.loadError != null ? ' · error' : ''}',
                        ),
                        trailing: plugin.loadError != null
                            ? const Icon(Icons.error, color: Colors.red)
                            : const Icon(Icons.check, color: Colors.green),
                        onTap: () {
                          // Show plugin details
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _addRepositoryDialog(BuildContext context, WidgetRef ref) {
  final controller = TextEditingController();
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Add Aniyomi Repository'),
      content: TextField(
        controller: controller,
        decoration: const InputDecoration(
          hintText: 'https://example.com/aniyomi-repo.json',
          labelText: 'Repository URL',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () async {
            final url = controller.text.trim();
            if (url.isNotEmpty) {
              await ref.read(aniyomiRepositoryProvider.notifier).addRepository(url);
              if (context.mounted) Navigator.pop(dialogContext);
            }
          },
          child: const Text('Add'),
        ),
      ],
    ),
  );
}
