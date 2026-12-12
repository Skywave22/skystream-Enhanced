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
  String? _error;
  String? _running;
  bool _saving = false;

  /// Bumped on each load, so text fields take the values read back.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final settings = await widget.provider.settings();
      if (!mounted) return;
      setState(() {
        _error = null;
        _generation++;
        _fields = [for (final s in settings) s.field];
        for (final s in settings) {
          // What the viewer changed and hasn't saved stays as they left it.
          if (_changes.containsKey(s.field.key)) continue;
          _values[s.field.key] = s.value;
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
      if (_changes.isNotEmpty) {
        await widget.provider.saveSettings(_changes);
        _saved = true;
        _changes.clear();
      }
      await widget.provider.settingsAction(field.key);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => _running = null);
    }
    if (mounted) await _load();
  }

  /// Something was saved through an action already.
  bool _saved = false;

  /// vega-app's Reset: asks, then forgets every setting and what the
  /// provider stored, and shows the defaults.
  Future<void> _reset() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final name = widget.provider.name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.resetToDefault),
        content: Text(l10n.vegaResetConfirm(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.resetToDefault),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.provider.resetSettings();
      _saved = true;
      _changes.clear();
      _values.clear();
      messenger.showSnackBar(SnackBar(content: Text(l10n.vegaResetDone(name))));
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.extensionSettingsFailed('$error'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (mounted) await _load();
  }

  Future<void> _save() async {
    if (_saving) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    if (_changes.isEmpty) {
      navigator.pop(_saved);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.provider.saveSettings(_changes);
      navigator.pop(true);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.extensionSettingsFailed('$error'))),
      );
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fields = _fields;
    final Widget body;
    if (_error != null) {
      body = Text(
        l10n.extensionSettingsFailed(_error!),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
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
        if (fields != null && fields.isNotEmpty)
          TextButton(
            onPressed: _saving || _running != null
                ? null
                : () => unawaited(_reset()),
            child: Text(l10n.resetToDefault),
          ),
        if (_error != null)
          TextButton(
            onPressed: () => unawaited(_load()),
            child: Text(l10n.retry),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context, _saved),
          child: Text(l10n.cancel),
        ),
        if (fields != null && fields.isNotEmpty)
          FilledButton(
            onPressed: _saving || _running != null ? null : _save,
            child: Text(l10n.save),
          ),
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
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: _VegaTextField(
            key: ValueKey('${field.key}#$_generation'),
            field: field,
            initial: '${value ?? ''}',
            // Empty forgets the value: the provider's own default again.
            onChanged: (text) =>
                _changes[field.key] = text.trim().isEmpty ? null : text.trim(),
          ),
        );
      case VegaSettingType.number:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: _VegaTextField(
            key: ValueKey('${field.key}#$_generation'),
            field: field,
            initial: '${value ?? ''}',
            number: true,
            // Kept in the field's bounds; empty, or no number, forgets it.
            onChanged: (text) => _changes[field.key] = field.numberFrom(text),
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

/// A text setting, owning its controller; rebuilt with a new key when the
/// dialog reads the values back.
class _VegaTextField extends StatefulWidget {
  const _VegaTextField({
    super.key,
    required this.field,
    required this.initial,
    required this.onChanged,
    this.number = false,
  });

  final VegaSettingField field;
  final String initial;
  final ValueChanged<String> onChanged;

  /// A number field: a digit keyboard, and its bounds under it.
  final bool number;

  @override
  State<_VegaTextField> createState() => _VegaTextFieldState();
}

class _VegaTextFieldState extends State<_VegaTextField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    final range = widget.number && (field.min != null || field.max != null)
        ? '${field.min ?? ''} – ${field.max ?? ''}'
        : null;
    final helper = [
      if (field.description.isNotEmpty) field.description,
      ?range,
    ].join('\n');
    return TextField(
      controller: _controller,
      keyboardType: widget.number
          ? const TextInputType.numberWithOptions(signed: true, decimal: true)
          : null,
      decoration: InputDecoration(
        labelText: field.label,
        hintText: field.placeholder.isEmpty ? null : field.placeholder,
        helperText: helper.isEmpty ? null : helper,
        helperMaxLines: 4,
      ),
      onChanged: widget.onChanged,
    );
  }
}
