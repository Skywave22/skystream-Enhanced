/// A Vega provider's own settings: the schema its settings module answers
/// (vega-app's getSettingsSchema), the values it reads back from its kvStore,
/// and the gear that only providers with a settings module get.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/vega/vega_provider.dart';
import 'package:skystream/core/vega/vega_runtime.dart';
import 'package:skystream/core/vega/vega_settings.dart';
import 'package:skystream/core/vega/vega_source.dart';

/// hdhub4u's schema, as its settings.js answers it.
const _schema = [
  {
    'key': 'hdhub4u_preferredQualities',
    'type': 'multiselect',
    'label': 'Preferred qualities',
    'defaultValue': ['1080'],
    'options': [
      {'label': '480p', 'value': '480'},
      {'label': '720p', 'value': '720'},
      {'label': '1080p', 'value': '1080'},
    ],
  },
  {'key': 'hdhub4u_quickDownload', 'type': 'toggle', 'label': 'Quick'},
  {
    'key': 'hdhub4u_preferredDownloadServer',
    'type': 'select',
    'label': 'Server',
    'options': [
      {'label': 'HubCloud', 'value': 'hubcloud'},
      {'label': 'GDFlix', 'value': 'gdflix'},
    ],
  },
  {'key': 'febboxCookie', 'type': 'text', 'label': 'Cookie', 'placeholder': 'ui=…'},
  {'key': 'connect', 'type': 'button', 'label': 'Connect', 'buttonLabel': 'Open'},
  {'key': 'odd', 'type': 'colour', 'label': 'Not drawn'},
  {'type': 'toggle', 'label': 'No key'},
  {'key': 'empty', 'type': 'select', 'label': 'No options'},
];

class _Runtime implements VegaRuntime {
  final calls = <({String? exportName, Map<String, dynamic> args})>[];

  @override
  Future<VegaRunResult> run({
    required String code,
    required String providerId,
    required String source,
    String? exportName,
    List<String> resolve = const [],
    Map<String, dynamic> args = const {},
    VegaProviderState state = const VegaProviderState(),
    Map<String, dynamic> baseUrls = const {},
    Duration timeout = VegaRuntime.defaultTimeout,
    bool personWaiting = false,
  }) async {
    calls.add((exportName: exportName, args: args));
    if (exportName == 'onSettingsAction') {
      return VegaRunResult(
        state: VegaProviderState(kv: {...state.kv, 'linked': true}),
      );
    }
    return VegaRunResult(value: _schema, state: state);
  }

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Host implements VegaHost {
  _Host(this.runtime);

  @override
  final VegaRuntime runtime;
  final states = <String, VegaProviderState>{};

  @override
  Future<String?> code(VegaInstalled installed, String module) async =>
      installed.modules.contains(module) ? '/* $module */' : null;

  @override
  Future<VegaProviderState> stateOf(String providerId) async =>
      states[providerId] ?? const VegaProviderState();

  @override
  void saveState(String providerId, VegaProviderState state) =>
      states[providerId] = state;

  @override
  Future<Map<String, dynamic>> baseUrls(VegaSource source) async => const {};
}

void main() {
  group('the schema', () {
    final fields = VegaSettingField.listFrom(_schema);

    test('keeps the kinds it draws, in order, and skips what it cannot', () {
      expect(fields.map((f) => f.key), [
        'hdhub4u_preferredQualities',
        'hdhub4u_quickDownload',
        'hdhub4u_preferredDownloadServer',
        'febboxCookie',
        'connect',
      ]);
      expect(fields.map((f) => f.type), [
        VegaSettingType.multiselect,
        VegaSettingType.toggle,
        VegaSettingType.select,
        VegaSettingType.text,
        VegaSettingType.button,
      ]);
      expect(fields[0].options.map((o) => o.label), ['480p', '720p', '1080p']);
      expect(fields[3].placeholder, 'ui=…');
      expect(fields[4].buttonLabel, 'Open');
    });

    test('anything but a list is no fields', () {
      expect(VegaSettingField.listFrom(null), isEmpty);
      expect(VegaSettingField.listFrom('x'), isEmpty);
      expect(VegaSettingField.listFrom({'fields': _schema}), hasLength(5));
    });

    test('values: saved when well-formed, else the default, else empty', () {
      final [multi, toggle, select, text, button] = fields;
      expect(multi.valueOf(null), ['1080']);
      expect(multi.valueOf(['720', 'nope']), ['720']);
      expect(toggle.valueOf(null), isFalse);
      expect(toggle.valueOf(true), isTrue);
      expect(select.valueOf(null), 'hubcloud');
      expect(select.valueOf('gdflix'), 'gdflix');
      expect(select.valueOf('gone'), 'hubcloud');
      expect(text.valueOf(null), '');
      expect(text.valueOf('ui=1'), 'ui=1');
      expect(button.valueOf('x'), isNull);
    });

    test('a number field (animesalt requestTimeout) keeps to its bounds', () {
      final [field] = VegaSettingField.listFrom([
        {
          'key': 'animesalt_requestTimeout',
          'type': 'number',
          'label': 'Request timeout (ms)',
          'defaultValue': 30000,
          'min': 5000,
          'max': 120000,
        },
      ]);
      expect(field.type, VegaSettingType.number);
      expect((field.min, field.max), (5000, 120000));
      expect(field.valueOf(null), 30000, reason: 'the default');
      expect(field.valueOf(45000), 45000);
      expect(field.valueOf('60000'), 60000, reason: 'typed text reads too');
      expect(field.valueOf(1), 5000, reason: 'below min: min');
      expect(field.valueOf(999999), 120000, reason: 'above max: max');
      expect(field.numberFrom('12.0'), isA<int>(), reason: 'whole stays int');
      expect(field.numberFrom('abc'), isNull, reason: 'no number: forget it');
      expect(field.numberFrom(''), isNull);
    });

    test('a null change forgets the key, so the provider uses its default', () {
      expect(
        vegaKvWith({'a': 1, 'b': 2}, {'a': null, 'c': ['1', '2'], 'd': true}),
        {'b': 2, 'c': ['1', '2'], 'd': true},
      );
    });
  });

  group('a provider', () {
    const source = VegaSource(key: 'Zenda-Cross', url: 'https://example/repo');
    const entry = VegaManifestEntry(
      value: 'hdhub4u',
      displayName: 'HdHub4u',
      version: '2.30',
    );
    const modules = {'catalog', 'posts', 'meta', 'stream'};

    test('says whether its settings module is installed', () {
      final host = _Host(_Runtime());
      final without = VegaProvider(
        installed: const VegaInstalled(source: source, entry: entry, modules: modules),
        host: host,
      );
      final with_ = VegaProvider(
        installed: const VegaInstalled(
          source: source,
          entry: entry,
          modules: {...modules, 'settings'},
        ),
        host: host,
      );
      expect(without.hasSettings, isFalse);
      expect(with_.hasSettings, isTrue);
    });

    test('reads its fields, saves to its kvStore and runs a button', () async {
      final runtime = _Runtime();
      final host = _Host(runtime);
      final provider = VegaProvider(
        installed: const VegaInstalled(
          source: source,
          entry: entry,
          modules: {...modules, 'settings'},
        ),
        host: host,
      );
      final id = provider.packageName;
      host.states[id] = const VegaProviderState(
        kv: {'hdhub4u_quickDownload': true, 'other': 'kept'},
      );

      final settings = await provider.settings();
      expect(runtime.calls.single.exportName, 'getSettingsSchema');
      expect(settings.map((s) => s.value).take(3), [['1080'], true, 'hubcloud']);

      await provider.saveSettings({
        'hdhub4u_preferredQualities': ['720', '1080'],
        'hdhub4u_quickDownload': null,
      });
      expect(host.states[id]!.kv, {
        'other': 'kept',
        'hdhub4u_preferredQualities': ['720', '1080'],
      });

      await provider.settingsAction('connect');
      expect(runtime.calls.last.exportName, 'onSettingsAction');
      expect(runtime.calls.last.args, {'key': 'connect'});
      expect(host.states[id]!.kv['linked'], isTrue);
    });

    test("reset forgets its settings and stored data, as vega-app's does", () async {
      final host = _Host(_Runtime());
      final provider = VegaProvider(
        installed: const VegaInstalled(
          source: source,
          entry: entry,
          modules: {...modules, 'settings'},
        ),
        host: host,
      );
      final id = provider.packageName;
      host.states[id] = const VegaProviderState(
        state: {'token': 'abc'},
        kv: {'hdhub4u_quickDownload': true},
        cookies: {
          'site.test': {'cf_clearance': 'ok'},
        },
      );

      await provider.resetSettings();
      final after = host.states[id]!;
      expect(after.kv, isEmpty);
      expect(after.state, isEmpty);
      expect(after.cookies, {
        'site.test': {'cf_clearance': 'ok'},
      }, reason: "a passed bot check is the browser's, not a setting");
      final settings = await provider.settings();
      expect(settings[1].value, isFalse, reason: 'each field reads its default again');
    });
  });
}
