import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/settings/presentation/widgets/settings_dialogs.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The engine is saved before the dialog closes. The close used the screen's
/// context rather than the dialog's, so a dialog dismissed while the save was
/// running - or a choice tapped twice - popped the Player settings screen
/// as well.
class _SlowSettings extends PlayerSettingsNotifier {
  final Completer<void> saved = Completer<void>();
  final List<PlayerEngine> picks = [];

  @override
  FutureOr<PlayerSettings> build() => const PlayerSettings();

  @override
  Future<void> setEngine(PlayerEngine engine) async {
    picks.add(engine);
    await saved.future;
    state = AsyncData(state.value!.copyWith(engine: engine));
  }
}

void main() {
  late _SlowSettings settings;

  Future<void> pumpSettingsScreen(WidgetTester tester) async {
    settings = _SlowSettings();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playerSettingsProvider.overrideWith(() => settings)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    body: Consumer(
                      builder: (context, ref, _) => TextButton(
                        onPressed: () => showPlayerEngineDialog(
                          context,
                          ref,
                          PlayerEngine.vlc,
                        ),
                        child: const Text('player settings'),
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('root'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('root'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('player settings'));
    await tester.pumpAndSettle();
  }

  testWidgets('a choice tapped twice closes only the dialog', (tester) async {
    await pumpSettingsScreen(tester);

    await tester.tap(find.text('mpv'));
    await tester.pump();
    await tester.tap(find.text('mpv'));
    await tester.pump();
    settings.saved.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('player settings'), findsOneWidget);
    expect(settings.state.value!.engine, PlayerEngine.mpv);
  });

  testWidgets('a dialog closed during the save leaves the screen alone', (
    tester,
  ) async {
    await pumpSettingsScreen(tester);

    await tester.tap(find.text('mpv'));
    await tester.pump();
    await tester.tapAt(const Offset(5, 5)); // the barrier
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    settings.saved.complete();
    await tester.pumpAndSettle();

    expect(find.text('player settings'), findsOneWidget);
    expect(settings.state.value!.engine, PlayerEngine.mpv);
  });

  testWidgets('the current engine closes without saving', (tester) async {
    await pumpSettingsScreen(tester);

    await tester.tap(find.text('VLC'));
    await tester.pumpAndSettle();

    expect(settings.picks, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('player settings'), findsOneWidget);
  });
}
