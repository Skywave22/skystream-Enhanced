import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aniyomi/aniyomi_models.dart';
import '../../../core/aniyomi/aniyomi_repository.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/loading_indicator.dart';

/// Opens [plugin]'s own settings screen — the one its
/// `setupPreferenceScreen` declares (a Google Drive path, a preferred
/// quality, a mirror list) — as a dialog of the same fields.
Future<void> showAniyomiSettingsDialog(
  BuildContext context,
  AnInstalledPlugin plugin,
) => showDialog<void>(
  context: context,
  builder: (_) => AniyomiSettingsDialog(plugin: plugin),
);

class AniyomiSettingsDialog extends ConsumerStatefulWidget {
  const AniyomiSettingsDialog({super.key, required this.plugin});

  final AnInstalledPlugin plugin;

  @override
  ConsumerState<AniyomiSettingsDialog> createState() =>
      _AniyomiSettingsDialogState();
}

class _AniyomiSettingsDialogState extends ConsumerState<AniyomiSettingsDialog> {
  List<Map<String, dynamic>> _prefs = const [];
  bool _loading = true;
  String? _error;
  bool _saving = false;

  AniyomiRepository get _repo => ref.read(aniyomiRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await _repo.fetchPreferences(widget.plugin);
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  /// Applies one change and replaces the field list with the engine's
  /// answer, so a `%s` summary or a listener's side effects show up.
  Future<void> _set(String key, Object? value) async {
    if (_saving) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    setState(() => _saving = true);
    try {
      final prefs = await _repo.setPluginPreference(widget.plugin, key, value);
      if (mounted) setState(() => _prefs = prefs);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.cloudStreamFailed('${widget.plugin.info.name}: $error'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editText(Map<String, dynamic> pref) async {
    final key = pref['key'] as String?;
    if (key == null) return;
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: (pref['value'] as String?) ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text((pref['title'] as String?) ?? ''),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(
            hintText: (pref['summary'] as String?)?.isEmpty == true
                ? null
                : (pref['summary'] as String?),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    await _set(key, controller.text);
  }

  Future<void> _pickList(Map<String, dynamic> pref) async {
    final key = pref['key'] as String?;
    if (key == null) return;
    final entries = (pref['entries'] as List?)?.whereType<Map<dynamic, dynamic>>() ?? const [];
    final current = pref['value']?.toString();
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text((pref['title'] as String?) ?? ''),
        content: RadioGroup<String>(
          groupValue: current,
          onChanged: (value) => Navigator.pop(dialogContext, value),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in entries)
                  ListTile(
                    title: Text((entry['title'] ?? '').toString()),
                    leading: Radio<String>(
                      value: (entry['value'] ?? entry['title']).toString(),
                    ),
                    onTap: () => Navigator.pop(
                      dialogContext,
                      (entry['value'] ?? entry['title']).toString(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosen == null || chosen == current || !mounted) return;
    await _set(key, chosen);
  }

  Future<void> _pickMulti(Map<String, dynamic> pref) async {
    final key = pref['key'] as String?;
    if (key == null) return;
    final l10n = AppLocalizations.of(context)!;
    final entries = (pref['entries'] as List?)?.whereType<Map<dynamic, dynamic>>() ?? const [];
    final selected = {
      for (final value in (pref['value'] as List?) ?? const [])
        value.toString(),
    };
    final done = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text((pref['title'] as String?) ?? ''),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in entries)
                    CheckboxListTile(
                      dense: true,
                      value: selected.contains((entry['value'] ?? entry['title']).toString()),
                      title: Text((entry['title'] ?? '').toString()),
                      onChanged: (checked) => setDialogState(() {
                        final value = (entry['value'] ?? entry['title']).toString();
                        if (checked == true) {
                          selected.add(value);
                        } else {
                          selected.remove(value);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (done != true || !mounted) return;
    await _set(key, selected.toList());
  }

  Widget _field(Map<String, dynamic> pref) {
    final type = pref['type'] as String?;
    final title = (pref['title'] as String?) ?? '';
    final summary = (pref['summary'] as String?) ?? '';
    final enabled = pref['enabled'] != false && !_saving;

    switch (type) {
      case 'category':
        return Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      case 'editText':
        final value = (pref['value'] as String?) ?? '';
        return ListTile(
          enabled: enabled,
          title: Text(title),
          subtitle: Text(value.isEmpty ? summary : value, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.edit_rounded, size: 18),
          onTap: enabled ? () => unawaited(_editText(pref)) : null,
        );
      case 'list':
        final entries = (pref['entries'] as List?)?.whereType<Map<dynamic, dynamic>>() ?? const [];
        final value = pref['value']?.toString();
        final currentTitle = entries
            .where((e) => (e['value'] ?? e['title']).toString() == value)
            .map((e) => (e['title'] ?? '').toString())
            .firstOrNull;
        return ListTile(
          enabled: enabled,
          title: Text(title),
          subtitle: Text(currentTitle ?? summary, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.arrow_drop_down_rounded),
          onTap: enabled ? () => unawaited(_pickList(pref)) : null,
        );
      case 'multiSelect':
        final values = ((pref['value'] as List?) ?? const []).length;
        return ListTile(
          enabled: enabled,
          title: Text(title),
          subtitle: Text(summary.isEmpty ? '$values' : summary),
          trailing: const Icon(Icons.arrow_drop_down_rounded),
          onTap: enabled ? () => unawaited(_pickMulti(pref)) : null,
        );
      case 'switch':
        final value = pref['value'] == true;
        return SwitchListTile(
          value: value,
          title: Text(title),
          subtitle: summary.isEmpty ? null : Text(summary),
          onChanged: enabled
              ? (next) {
                  final key = pref['key'];
                  if (key is String) unawaited(_set(key, next));
                }
              : null,
        );
      default:
        return ListTile(
          title: Text(title),
          subtitle: summary.isEmpty ? null : Text(summary),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text(l10n.cloudStreamSettings)),
          if (_saving)
            const SizedBox(
              width: 16,
              height: 16,
              child: AppLoadingIndicator(
                constraints: BoxConstraints(maxWidth: 16, maxHeight: 16),
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: AppLoadingIndicator()),
              )
            : _error != null
            ? SelectableText(
                l10n.errorPrefix(_error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final pref in _prefs) _field(pref)],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}
