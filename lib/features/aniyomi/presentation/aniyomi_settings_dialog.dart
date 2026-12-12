import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aniyomi/aniyomi_models.dart';
import '../../../core/aniyomi/aniyomi_repository.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/loading_indicator.dart';
import '../../../shared/widgets/text_input_dialog.dart';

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

  /// The sources with a settings screen of their own. A multi-language
  /// extension registers one source per language, each with its own
  /// settings (Aniyomi keeps a prefs file per source), so the dialog asks
  /// which one - the way a SkyStream plugin lists its sub-providers.
  late final List<AnProviderInfo> _sources = [
    for (final p in widget.plugin.providers)
      if (p.hasSettings) p,
  ];
  int _source = 0;

  AnProviderInfo? get _current =>
      _sources.isEmpty ? null : _sources[_source.clamp(0, _sources.length - 1)];

  AniyomiRepository get _repo => ref.read(aniyomiRepositoryProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final source = _current;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await _repo.fetchPreferences(widget.plugin, source: source);
      // The person picked another source meanwhile.
      if (!mounted || source != _current) return;
      setState(() {
        _prefs = prefs;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || source != _current) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  static String _sourceLabel(AnProviderInfo source, List<AnProviderInfo> all) {
    final lang = source.lang;
    final sameName = all.where((s) => s.name == source.name).length > 1;
    if (lang == null || lang.isEmpty || lang == 'all') return source.name;
    return sameName ? lang.toUpperCase() : '${source.name} (${lang.toUpperCase()})';
  }

  /// Applies one change and replaces the field list with the engine's
  /// answer, so a `%s` summary or a listener's side effects show up.
  Future<void> _set(String key, Object? value) async {
    if (_saving) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    setState(() => _saving = true);
    try {
      final (:accepted, preferences: prefs) = await _repo.setPluginPreference(
        widget.plugin,
        key,
        value,
        source: _current,
      );
      if (mounted) setState(() => _prefs = prefs);
      if (!accepted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.aniyomiSettingRejected(widget.plugin.info.name)),
          ),
        );
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.cloudStreamFailed('${widget.plugin.info.name}: $error'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The title a preference's dialog has in Aniyomi: the source's dialog
  /// title, else the preference's own.
  static String _dialogTitle(Map<String, dynamic> pref) {
    final dialogTitle = (pref['dialogTitle'] as String?) ?? '';
    return dialogTitle.isNotEmpty ? dialogTitle : (pref['title'] as String?) ?? '';
  }

  Future<void> _editText(Map<String, dynamic> pref) async {
    final key = pref['key'] as String?;
    if (key == null) return;
    final l10n = AppLocalizations.of(context)!;
    // The shared one-off prompt owns its controller in its own State: a
    // controller created here would outlive this await while the route's exit
    // transition still rebuilds the field.
    final message = (pref['dialogMessage'] as String?) ?? '';
    final value = await TextInputDialog.show(
      context,
      title: _dialogTitle(pref),
      // The source's own help: what to type, what happens after.
      message: message.isEmpty ? null : message,
      initialText: (pref['value'] as String?) ?? '',
      hintText: (pref['summary'] as String?)?.isEmpty == true
          ? null
          : (pref['summary'] as String?),
      confirmLabel: l10n.save,
      allowEmpty: true,
      trim: false, // a plugin's setting is stored exactly as typed
    );
    if (value == null || !mounted) return;
    await _set(key, value);
  }

  Future<void> _pickList(Map<String, dynamic> pref) async {
    final key = pref['key'] as String?;
    if (key == null) return;
    final entries = (pref['entries'] as List?)?.whereType<Map<dynamic, dynamic>>() ?? const [];
    final current = pref['value']?.toString();
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_dialogTitle(pref)),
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
          title: Text(_dialogTitle(pref)),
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
        final chosen = {for (final v in (pref['value'] as List?) ?? const []) '$v'};
        final names = [
          for (final e in (pref['entries'] as List?)?.whereType<Map<dynamic, dynamic>>() ?? const <Map<dynamic, dynamic>>[])
            if (chosen.contains((e['value'] ?? e['title']).toString())) (e['title'] ?? '').toString(),
        ];
        // The extension's own summary when it has one; else what is chosen.
        final shown = summary.isNotEmpty && !summary.contains('%s') ? summary : names.join(', ');
        return ListTile(
          enabled: enabled,
          title: Text(title),
          subtitle: shown.isEmpty ? null : Text(shown, maxLines: 2, overflow: TextOverflow.ellipsis),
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

  Widget _body(AppLocalizations l10n) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: AppLoadingIndicator()),
      );
    }
    if (_error != null) {
      return SelectableText(
        l10n.extensionSettingsFailed(_error!),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
    }
    if (!_prefs.any((p) => p['type'] != 'category')) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(l10n.extensionSettingsEmpty),
      );
    }
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final pref in _prefs) _field(pref)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text(l10n.extensionSettingsTitle(widget.plugin.info.name))),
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_sources.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < _sources.length; i++)
                      ChoiceChip(
                        label: Text(_sourceLabel(_sources[i], _sources)),
                        selected: i == _source,
                        onSelected: _saving || i == _source
                            ? null
                            : (_) {
                                setState(() => _source = i);
                                unawaited(_load());
                              },
                      ),
                  ],
                ),
              ),
            Flexible(child: _body(l10n)),
          ],
        ),
      ),
      actions: [
        if (_error != null)
          TextButton(
            onPressed: () => unawaited(_load()),
            child: Text(l10n.retry),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}
