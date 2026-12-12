/// A Vega provider's own settings, as its `settings` module declares them.
///
/// vega-app's contract: `getSettingsSchema({providerContext})` answers a list
/// of fields, `{key, type, label, description?, placeholder?, defaultValue?,
/// options?: [{label, value}], buttonLabel?, min?, max?}`, with `type` one
/// of `toggle`, `select`, `multiselect`, `text`, `number` or `button`. The
/// provider reads each value
/// back with `providerContext.kvStore.get(key)` - unset is `undefined`, and
/// the provider falls back to its own default - so a value is stored in the
/// provider's kvStore under the field's key, as JSON: a bool, a string, a
/// number, or a list of strings. A button runs the optional
/// `onSettingsAction({key, providerContext})`.
///
/// Pure: parsing and value handling only, so every rule is testable.
library;

import 'package:flutter/foundation.dart';

/// The kinds of field a settings schema declares.
enum VegaSettingType {
  toggle,
  select,
  multiselect,
  text,
  number,
  button;

  static VegaSettingType? parse(Object? raw) => switch (raw) {
    'toggle' || 'switch' || 'boolean' => toggle,
    'select' || 'dropdown' => select,
    'multiselect' || 'multi-select' => multiselect,
    'text' || 'input' || 'string' || 'password' => text,
    'number' || 'integer' || 'int' || 'float' || 'slider' => number,
    'button' || 'action' => button,
    _ => null,
  };
}

/// One choice of a select or multiselect field.
@immutable
class VegaSettingOption {
  const VegaSettingOption(this.label, this.value);

  final String label;
  final String value;
}

/// One field of a provider's settings.
@immutable
class VegaSettingField {
  const VegaSettingField({
    required this.key,
    required this.type,
    required this.label,
    this.description = '',
    this.placeholder = '',
    this.defaultValue,
    this.options = const [],
    this.buttonLabel = '',
    this.min,
    this.max,
  });

  final String key;
  final VegaSettingType type;
  final String label;
  final String description;
  final String placeholder;
  final Object? defaultValue;
  final List<VegaSettingOption> options;
  final String buttonLabel;

  /// A number field's bounds, when it declares them.
  final num? min;
  final num? max;

  /// The fields [raw] declares; entries without a key or of a kind this app
  /// doesn't draw are skipped, not fatal to the rest.
  static List<VegaSettingField> listFrom(Object? raw) {
    final list = raw is Map ? (raw['fields'] ?? raw['settings']) : raw;
    if (list is! List) return const [];
    final out = <VegaSettingField>[];
    final seen = <String>{};
    for (final item in list) {
      if (item is! Map) continue;
      final key = item['key']?.toString().trim() ?? '';
      final type = VegaSettingType.parse(item['type']);
      if (key.isEmpty || type == null || !seen.add(key)) continue;
      String text(String name) => item[name]?.toString().trim() ?? '';
      final options = <VegaSettingOption>[
        if (item['options'] is List)
          for (final option in item['options'] as List)
            if (option is Map && option['value'] != null)
              VegaSettingOption(
                (option['label'] ?? option['value']).toString(),
                option['value'].toString(),
              )
            else if (option is String || option is num)
              VegaSettingOption('$option', '$option'),
      ];
      if ((type == VegaSettingType.select ||
              type == VegaSettingType.multiselect) &&
          options.isEmpty) {
        continue;
      }
      out.add(
        VegaSettingField(
          key: key,
          type: type,
          label: text('label').isEmpty ? key : text('label'),
          description: text('description'),
          placeholder: text('placeholder'),
          defaultValue: item['defaultValue'] ?? item['default'],
          options: options,
          buttonLabel: text('buttonLabel'),
          min: _number(item['min']),
          max: _number(item['max']),
        ),
      );
    }
    return out;
  }

  /// What the field shows for the [saved] kvStore value: the saved one when
  /// it has the field's shape, else the declared default, else empty.
  Object? valueOf(Object? saved) {
    final value = _shaped(saved) ?? _shaped(defaultValue);
    if (value != null) return value;
    return switch (type) {
      VegaSettingType.toggle => false,
      VegaSettingType.multiselect => const <String>[],
      VegaSettingType.select => options.isEmpty ? null : options.first.value,
      VegaSettingType.text => '',
      VegaSettingType.number => null,
      VegaSettingType.button => null,
    };
  }

  /// [raw] read as this number field's value - a number or its text - kept
  /// inside [min] and [max]; whole numbers stay ints, as providers compare
  /// them. Null when it reads as no number at all.
  num? numberFrom(Object? raw) {
    var value = raw is num ? raw : _number(raw);
    if (value == null || !value.isFinite) return null;
    final low = min;
    final high = max;
    if (low != null && value < low) value = low;
    if (high != null && value > high) value = high;
    return value == value.roundToDouble() ? value.round() : value;
  }

  static num? _number(Object? raw) => raw is num
      ? raw
      : raw is String
      ? num.tryParse(raw.trim())
      : null;

  Object? _shaped(Object? value) {
    switch (type) {
      case VegaSettingType.toggle:
        if (value is bool) return value;
        if (value == 'true') return true;
        if (value == 'false') return false;
        return null;
      case VegaSettingType.select:
        if (value == null) return null;
        final text = '$value';
        return options.any((o) => o.value == text) ? text : null;
      case VegaSettingType.multiselect:
        if (value is! List) return null;
        return [
          for (final item in value)
            if (options.any((o) => o.value == '$item')) '$item',
        ];
      case VegaSettingType.text:
        return value is String ? value : (value is num ? '$value' : null);
      case VegaSettingType.number:
        return numberFrom(value);
      case VegaSettingType.button:
        return null;
    }
  }
}

/// [kv] with [changes] applied: a null change removes the key, so the
/// provider sees `undefined` and uses its own default again.
Map<String, dynamic> vegaKvWith(
  Map<String, dynamic> kv,
  Map<String, Object?> changes,
) {
  final next = Map<String, dynamic>.of(kv);
  changes.forEach((key, value) {
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value is List ? List<String>.of(value.map((e) => '$e')) : value;
    }
  });
  return next;
}

/// Whether [text] is a provider module, not what a host answers for a file
/// it does not have: an HTML page (a 404 page, a single-page site's
/// fallback, a bot check), or a bare "404: Not Found".
bool looksLikeVegaModule(String text) {
  final body = text.replaceFirst('\uFEFF', '').trimLeft();
  if (body.isEmpty || body.startsWith('<')) return false;
  return !RegExp(
    r'^(?:40[0-9]\b|not found\b)',
    caseSensitive: false,
  ).hasMatch(body);
}

/// Whether [text] is a settings module as vega-app runs one: a module that
/// defines `getSettingsSchema`, the one function it calls for the screen.
bool isVegaSettingsModule(String text) =>
    looksLikeVegaModule(text) && text.contains('getSettingsSchema');
