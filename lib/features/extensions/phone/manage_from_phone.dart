import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/aniyomi/aniyomi_repository.dart';
import '../../../core/cloudstream/cloudstream_repository.dart';
import '../../../core/seanime/seanime_repository.dart';
import '../../../core/vega/vega_repository.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'phone_repo_server.dart';

/// The "Manage from phone" button of an extension screen: opens the QR
/// dialog for [target] (see [showManageFromPhone]).
class ManageFromPhoneButton extends StatelessWidget {
  const ManageFromPhoneButton({required this.target, this.onApplied, super.key});

  final PhoneRepoTarget Function() target;

  /// After the TV applied a change from the phone.
  final VoidCallback? onApplied;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: AppLocalizations.of(context)!.manageFromPhone,
    icon: const Icon(Icons.qr_code_2_rounded),
    onPressed: () => unawaited(
      showManageFromPhone(context, target(), onApplied: onApplied),
    ),
  );
}

/// Shows a QR code for a page on this device the phone edits [target]'s
/// repositories from, and confirms each change it sends. The page is served
/// only while the dialog is open.
Future<void> showManageFromPhone(
  BuildContext context,
  PhoneRepoTarget target, {
  VoidCallback? onApplied,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ManageFromPhoneDialog(target: target, onApplied: onApplied),
);

class _ManageFromPhoneDialog extends StatefulWidget {
  const _ManageFromPhoneDialog({required this.target, this.onApplied});

  final PhoneRepoTarget target;
  final VoidCallback? onApplied;

  @override
  State<_ManageFromPhoneDialog> createState() => _ManageFromPhoneDialogState();
}

class _ManageFromPhoneDialogState extends State<_ManageFromPhoneDialog> {
  PhoneRepoServer? _server;
  StreamSubscription<PhoneRepoChange>? _proposals;
  String? _error;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final server = await PhoneRepoServer.start(widget.target);
      if (_closed) {
        await server.close();
        return;
      }
      _proposals = server.proposals.listen(_confirm);
      setState(() => _server = server);
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      setState(
        () => _error = '$error'.contains('No local network address')
            ? l10n.manageFromPhoneNoNetwork
            : l10n.manageFromPhoneFailed('$error'),
      );
    }
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_proposals?.cancel());
    unawaited(_server?.close());
    super.dispose();
  }

  Future<void> _confirm(PhoneRepoChange change) async {
    final server = _server;
    if (server == null || !mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final names = {for (final r in widget.target.list()) r.url: r.name};
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.phoneChangesTitle),
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (change.add.isNotEmpty) ...[
                _Section(text: l10n.phoneChangesAdd),
                for (final url in change.add)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.add_circle_outline_rounded),
                    title: Text(url),
                  ),
              ],
              if (change.remove.isNotEmpty) ...[
                _Section(text: l10n.phoneChangesRemove),
                for (final url in change.remove)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.remove_circle_outline_rounded),
                    title: Text(names[url]?.isNotEmpty == true ? names[url]! : url),
                    subtitle: names[url]?.isNotEmpty == true ? Text(url) : null,
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.phoneChangesReject),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.phoneChangesApply),
          ),
        ],
      ),
    );
    if (accepted != true) {
      server.resolve(change, accepted: false);
      return;
    }
    List<String> failures;
    try {
      failures = await widget.target.apply(add: change.add, remove: change.remove);
    } catch (error) {
      failures = ['$error'];
    }
    server.resolve(change, accepted: true);
    widget.onApplied?.call();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          [
            l10n.phoneChangesApplied,
            if (failures.isNotEmpty) l10n.phoneChangesFailed(failures.length),
            ...failures.take(3),
          ].join('\n'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final server = _server;
    final Widget body;
    if (_error != null) {
      body = Text(_error!);
    } else if (server == null) {
      body = const SizedBox(
        height: 120,
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: QrImageView(
              data: server.url,
              version: QrVersions.auto,
              size: 220,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          SelectableText(
            server.url,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Text(l10n.manageFromPhoneHint, textAlign: TextAlign.center),
        ],
      );
    }
    return AlertDialog(
      title: Text(l10n.manageFromPhone),
      content: SizedBox(width: 360, child: SingleChildScrollView(child: body)),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 2),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

// ------------------------------------------------------------------ targets

Future<List<String>> _applyEach({
  required List<String> add,
  required List<String> remove,
  required Future<void> Function(String input) adder,
  required Future<void> Function(String url) remover,
}) async {
  final failures = <String>[];
  for (final url in remove) {
    try {
      await remover(url);
    } catch (error) {
      failures.add('$url: $error');
    }
  }
  for (final input in add) {
    try {
      await adder(input);
    } catch (error) {
      failures.add('$input: $error');
    }
  }
  return failures;
}

/// Vega sources: listed by manifest link, added by shortcode or link.
class VegaPhoneTarget implements PhoneRepoTarget {
  VegaPhoneTarget(this._repo, {required this.inputHint});

  final VegaRepository _repo;

  @override
  final String inputHint;

  @override
  String get title => 'Vega';

  @override
  List<PhoneRepo> list() => [
    for (final source in _repo.sources)
      PhoneRepo(url: source.manifest, name: source.key),
  ];

  @override
  Future<List<String>> apply({
    required List<String> add,
    required List<String> remove,
  }) => _applyEach(
    add: add,
    remove: remove,
    adder: _repo.addSource,
    remover: (url) async {
      for (final source in [..._repo.sources]) {
        if (source.manifest == url) await _repo.removeSource(source.key);
      }
    },
  );
}

/// Aniyomi repositories, by index link.
class AniyomiPhoneTarget implements PhoneRepoTarget {
  AniyomiPhoneTarget(this._repo, {required this.inputHint});

  final AniyomiRepository _repo;

  @override
  final String inputHint;

  @override
  String get title => 'Aniyomi';

  @override
  List<PhoneRepo> list() => [
    for (final r in _repo.repositories) PhoneRepo(url: r.url, name: r.name),
  ];

  @override
  Future<List<String>> apply({
    required List<String> add,
    required List<String> remove,
  }) => _applyEach(
    add: add,
    remove: remove,
    adder: _repo.addRepository,
    remover: _repo.removeRepository,
  );
}

/// CloudStream repositories, by link or shortcode.
class CloudStreamPhoneTarget implements PhoneRepoTarget {
  CloudStreamPhoneTarget(this._ref, {required this.inputHint});

  final WidgetRef _ref;

  @override
  final String inputHint;

  @override
  String get title => 'CloudStream';

  @override
  List<PhoneRepo> list() => [
    for (final r in _ref.read(cloudStreamRepositoryProvider).repositories)
      PhoneRepo(url: r.url, name: r.name),
  ];

  @override
  Future<List<String>> apply({
    required List<String> add,
    required List<String> remove,
  }) {
    final notifier = _ref.read(cloudStreamRepositoryProvider.notifier);
    return _applyEach(
      add: add,
      remove: remove,
      adder: notifier.addRepository,
      remover: notifier.removeRepository,
    );
  }
}

/// Seanime sources: marketplaces or single manifests, by link.
class SeanimePhoneTarget implements PhoneRepoTarget {
  SeanimePhoneTarget(this._repo, {required this.inputHint});

  final SeanimeRepository _repo;

  @override
  final String inputHint;

  @override
  String get title => 'Seanime';

  @override
  List<PhoneRepo> list() => [
    for (final s in _repo.sources) PhoneRepo(url: s.url, name: s.displayName),
  ];

  @override
  Future<List<String>> apply({
    required List<String> add,
    required List<String> remove,
  }) => _applyEach(
    add: add,
    remove: remove,
    adder: _repo.addSource,
    remover: (url) async {
      for (final source in [..._repo.sources]) {
        if (source.url == url) await _repo.removeSource(source.key);
      }
    },
  );
}
