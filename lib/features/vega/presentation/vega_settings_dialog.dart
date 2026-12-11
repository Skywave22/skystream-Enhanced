import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/vega/vega_provider.dart';
import '../../../core/vega/vega_settings.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/loading_indicator.dart';

/// A Vega provider's own settings, as its settings module declares them:
/// switches, choices, text and action buttons (see [VegaSettingField]).
/// Saved where the provider reads them; returns whether anything was saved.
Future<bool> showVegaSettingsDialog(
  BuildContext context,
  VegaProvider provider,
) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _VegaSettingsDialog(provider: provider),
  );
  return saved == true;
}

class _VegaSettingsDialog extends StatefulWidget {
  const _VegaSettingsDialog({required this.provider});

  final VegaProvider provider;

  @override
  State<_VegaSettingsDialog> createState() => _VegaSettingsDialogState();
}

class _VegaSettingsDialogState extends State<_VegaSettingsDialog> {
  List<VegaSettingField>? _fields;
  final Map<String, Object?> _values = {};
  final Map<String, Object?> _changes = {};
  final Map<String, TextEditingController> _text = {};
  String? _error;
  String? _running;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final settings = await widget.provider.settings();
      if (!mounted) return;
      setState(() {
        _error = null;
        _fields = [for (final s in settings) s.field];
        for (final s in settings) {
          // What the viewer changed and hasn't saved stays as they left it.
          if (_changes.containsKey(s.field.key)) continue;
          _values[s.field.key] = s.value;
          if (s.field.type == VegaSettingType.text) {
            (_text[s.field.key] ??= TextEditingController()).text =
                '${s.value ?? ''}';
          }
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  void _set(String key, Object? value) => setState(() {
    _values[key] = value;
    _changes[key] = value;
  });

  Future<void> _action(VegaSettingField field) async {
    setState(() => _running = field.key);
    final messenger = ScaffoldMessenger.of(context);
    try {
      // Save first: an action may read what the viewer just typed.
      await widget.provider.saveSettings(_changes);
      await widget.provider.settingsAction(field.key);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => _running = null);
    }
    _changes.clear();
    await _load();
  }

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    await widget.provider.saveSettings(_changes);
    navigator.pop(_changes.isNotEmpty);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fields = _fields;
    final Widget body;
    if (_error != null) {
      body = Text(l10n.extensionSettingsFailed(_error!));
    } else if (fields == null) {
      body = const Center(
        child: AppLoadingIndicator(
          constraints: BoxConstraints(maxWidth: 32, maxHeight: 32),
        ),
      );
    } else if (fields.isEmpty) {
      body = Text(l10n.extensionSettingsEmpty);
    } else {
      body = ListView(
        shrinkWrap: true,
        children: [for (final field in fields) _field(context, field)],
      );
    }
    return AlertDialog(
      title: Text(l10n.extensionSettingsTitle(widget.provider.name)),
      content: SizedBox(width: 480, child: body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        if (fields != null && fields.isNotEmpty)
          FilledButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }

  Widget _field(BuildContext context, VegaSettingField field) {
    final theme = Theme.of(context);
    final description = field.description.isEmpty
        ? null
        : Text(field.description, style: theme.textTheme.bodySmall);
    final value = _values[field.key];
    switch (field.type) {
      case VegaSettingType.toggle:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(field.label),
          subtitle: description,
          value: value == true,
          onChanged: (on) => _set(field.key, on),
        );
      case VegaSettingType.select:
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(field.label),
          subtitle: description,
          trailing: DropdownButton<String>(
            value: field.options.any((o) => o.value == value)
                ? value as String?
                : null,
            items: [
              for (final option in field.options)
                DropdownMenuItem(value: option.value, child: Text(option.label)),
            ],
            onChanged: (picked) => _set(field.key, picked),
          ),
        );
      case VegaSettingType.multiselect:
        final picked = value is List ? value.cast<String>() : const <String>[];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(field.label, style: theme.textTheme.titleSmall),
              ?description,
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final option in field.options)
                    FilterChip(
                      label: Text(option.label),
                      selected: picked.contains(option.value),
                      onSelected: (on) => _set(field.key, [
                        for (final o in field.options)
                          if (o.value == option.value
                              ? on
                              : picked.contains(o.value))
                            o.value,
                      ]),
                    ),
                ],
              ),
            ],
          ),
        );
      case VegaSettingType.text:
        final controller = _text[field.key] ??= TextEditingController(
          text: '${value ?? ''}',
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: TextField(
            controller: controller,
            decoration: InputDecoration(
              labelText: field.label,
              hintText: field.placeholder.isEmpty ? null : field.placeholder,
              helperText: field.description.isEmpty ? null : field.description,
              helperMaxLines: 3,
            ),
            // Empty forgets the value: the provider's own default again.
            onChanged: (text) =>
                _changes[field.key] = text.trim().isEmpty ? null : text.trim(),
          ),
        );
      case VegaSettingType.button:
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(field.label),
          subtitle: description,
          trailing: _running == field.key
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: AppLoadingIndicator(
                    constraints: BoxConstraints(maxWidth: 24, maxHeight: 24),
                  ),
                )
              : OutlinedButton(
                  onPressed: _running != null ? null : () => _action(field),
                  child: Text(
                    field.buttonLabel.isEmpty ? field.label : field.buttonLabel,
                  ),
                ),
        );
    }
  }
}
