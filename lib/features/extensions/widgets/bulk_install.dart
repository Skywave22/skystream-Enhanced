/// "Install all" for one repository, shared by every extension ecosystem
/// (Vega, Aniyomi, CloudStream, Seanime).
///
/// What a repository offers is sorted against what is installed by
/// [planBulkInstall]: missing ones are installed, ones installed from this
/// repository with a newer version here are updated, and the rest are left
/// alone - including an extension of the same name installed from another
/// repository, which this one must not replace behind the viewer's back.
/// [runBulkInstall] confirms, works through the plan one at a time behind a
/// progress dialog the viewer can stop, and sums up in a snackbar.
library;

import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart';

/// Where one offered extension stands against what is installed.
enum BulkStanding {
  /// Not installed: install it.
  missing,

  /// Installed from this repository, which offers a newer version: update.
  outdated,

  /// Installed and up to date: nothing to do.
  current,

  /// Installed from another repository: left alone.
  otherRepository,

  /// Can't be installed here (unsupported, or no package): left alone.
  unavailable,
}

/// What "Install all" will do with a repository's extensions.
@immutable
class BulkInstallPlan<T> {
  const BulkInstallPlan({
    this.install = const [],
    this.update = const [],
    this.current = 0,
    this.skipped = 0,
  });

  final List<T> install;
  final List<T> update;

  /// Already installed and up to date.
  final int current;

  /// Installed from elsewhere, or not installable here.
  final int skipped;

  /// Everything to download, installs first.
  List<T> get work => [...install, ...update];

  bool get isEmpty => install.isEmpty && update.isEmpty;
}

/// Sorts [offered] by [standingOf]; see [BulkStanding].
BulkInstallPlan<T> planBulkInstall<T>(
  Iterable<T> offered,
  BulkStanding Function(T item) standingOf,
) {
  final install = <T>[];
  final update = <T>[];
  var current = 0;
  var skipped = 0;
  for (final item in offered) {
    switch (standingOf(item)) {
      case BulkStanding.missing:
        install.add(item);
      case BulkStanding.outdated:
        update.add(item);
      case BulkStanding.current:
        current++;
      case BulkStanding.otherRepository:
      case BulkStanding.unavailable:
        skipped++;
    }
  }
  return BulkInstallPlan(
    install: install,
    update: update,
    current: current,
    skipped: skipped,
  );
}

/// What a run did.
@immutable
class BulkInstallResult {
  const BulkInstallResult({
    required this.installed,
    required this.updated,
    required this.failures,
    required this.stopped,
  });

  final int installed;
  final int updated;

  /// Names of the extensions that failed, each with its error.
  final List<String> failures;

  /// The viewer stopped the run before the end.
  final bool stopped;
}

/// Runs [plan] for [repositoryName]: confirms when there's more than one to
/// do, installs each with [install] behind a progress dialog, and shows the
/// summary. Returns null when there was nothing to do or the viewer declined.
///
/// [install] is called for the plan's installs and updates alike; a failure
/// is counted and the run goes on to the next.
Future<BulkInstallResult?> runBulkInstall<T>({
  required BuildContext context,
  required String repositoryName,
  required BulkInstallPlan<T> plan,
  required String Function(T item) nameOf,
  required Future<void> Function(T item) install,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  if (plan.isEmpty) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.extensionsInstallAllNothing(repositoryName))),
    );
    return null;
  }
  final work = plan.work;
  if (work.length > 1) {
    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          l10n.extensionsInstallAllConfirm(work.length, repositoryName),
        ),
        content: Text(l10n.extensionsInstallAllConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.extensionsInstallAll),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return null;
  }
  final updates = plan.update.toSet();
  final result = await showDialog<BulkInstallResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BulkInstallDialog<T>(
      work: work,
      isUpdate: updates.contains,
      nameOf: nameOf,
      install: install,
    ),
  );
  if (result == null) return null;
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 6),
      content: Text(
        [
          l10n.extensionsInstallAllDone(
            result.installed,
            result.updated,
            result.failures.length,
          ),
          if (result.failures.isNotEmpty) result.failures.take(3).join('\n'),
        ].join('\n'),
      ),
    ),
  );
  return result;
}

class _BulkInstallDialog<T> extends StatefulWidget {
  const _BulkInstallDialog({
    required this.work,
    required this.isUpdate,
    required this.nameOf,
    required this.install,
  });

  final List<T> work;
  final bool Function(T item) isUpdate;
  final String Function(T item) nameOf;
  final Future<void> Function(T item) install;

  @override
  State<_BulkInstallDialog<T>> createState() => _BulkInstallDialogState<T>();
}

class _BulkInstallDialogState<T> extends State<_BulkInstallDialog<T>> {
  int _done = 0;
  String _current = '';
  bool _stopping = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    var installed = 0;
    var updated = 0;
    final failures = <String>[];
    for (final item in widget.work) {
      if (_stopping || !mounted) break;
      final name = widget.nameOf(item);
      setState(() => _current = name);
      try {
        await widget.install(item);
        if (widget.isUpdate(item)) {
          updated++;
        } else {
          installed++;
        }
      } catch (error) {
        failures.add('$name: $error');
      }
      if (!mounted) return;
      setState(() => _done++);
    }
    if (!mounted) return;
    Navigator.of(context).pop(
      BulkInstallResult(
        installed: installed,
        updated: updated,
        failures: failures,
        stopped: _done < widget.work.length,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final total = widget.work.length;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(l10n.extensionsInstallAll),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.extensionsInstallAllProgress(
                _current,
                (_done + 1).clamp(1, total),
                total,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: total == 0 ? null : _done / total),
          ],
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: _stopping
                ? null
                : () => setState(() => _stopping = true),
            child: Text(l10n.extensionsInstallAllStop),
          ),
        ],
      ),
    );
  }
}
