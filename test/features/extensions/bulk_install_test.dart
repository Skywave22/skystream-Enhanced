/// "Install all" on a repository, as every extension ecosystem has it:
/// what it installs, updates and leaves alone, and the run itself.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/extensions/widgets/bulk_install.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  test('installs the missing, updates its own, leaves the rest', () {
    final plan = planBulkInstall<String>(
      ['new', 'old', 'same', 'theirs', 'off', 'new2'],
      (name) => switch (name) {
        'new' || 'new2' => BulkStanding.missing,
        'old' => BulkStanding.outdated,
        'same' => BulkStanding.current,
        'theirs' => BulkStanding.otherRepository,
        _ => BulkStanding.unavailable,
      },
    );
    expect(plan.install, ['new', 'new2']);
    expect(plan.update, ['old']);
    expect(plan.work, ['new', 'new2', 'old']);
    expect(plan.current, 1);
    expect(plan.skipped, 2);
    expect(plan.isEmpty, isFalse);
    expect(planBulkInstall<String>(['a'], (_) => BulkStanding.current).isEmpty, isTrue);
  });

  Future<BuildContext> pump(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    return context;
  }

  testWidgets('nothing to do says so and asks nothing', (tester) async {
    final context = await pump(tester);
    final run = runBulkInstall<String>(
      context: context,
      repositoryName: 'Repo',
      plan: const BulkInstallPlan<String>(current: 3),
      nameOf: (s) => s,
      install: (_) async => fail('nothing to install'),
    );
    await tester.pump();
    expect(await run, isNull);
    expect(find.textContaining('Repo is installed and up to date'), findsOneWidget);
  });

  testWidgets('confirms, installs one at a time, counts failures, sums up', (tester) async {
    final context = await pump(tester);
    final done = <String>[];
    final run = runBulkInstall<String>(
      context: context,
      repositoryName: 'Repo',
      plan: const BulkInstallPlan<String>(install: ['a', 'b'], update: ['c']),
      nameOf: (s) => s.toUpperCase(),
      install: (s) async {
        if (s == 'b') throw StateError('broken');
        done.add(s);
      },
    );
    await tester.pumpAndSettle();
    expect(find.text('Install 3 extensions from Repo?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Install all'));
    await tester.pumpAndSettle();

    final result = (await run)!;
    expect(done, ['a', 'c']);
    expect(result.installed, 1);
    expect(result.updated, 1);
    expect(result.failures.single, startsWith('B: '));
    expect(result.stopped, isFalse);
    expect(find.textContaining('1 installed · 1 updated · 1 failed'), findsOneWidget);
  });

  testWidgets('stop ends the run after the one installing', (tester) async {
    final context = await pump(tester);
    final gate = Completer<void>();
    final done = <String>[];
    final run = runBulkInstall<String>(
      context: context,
      repositoryName: 'Repo',
      plan: const BulkInstallPlan<String>(install: ['a', 'b', 'c']),
      nameOf: (s) => s,
      install: (s) async {
        if (s == 'a') await gate.future;
        done.add(s);
      },
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Install all'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Installing a (1 of 3)'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    final result = (await run)!;
    expect(done, ['a']);
    expect(result.stopped, isTrue);
  });
}
