# AGENTS.md

Guidelines for AI coding agents working on SkyStream. Claude Code, Codex,
Cursor, Copilot and similar tools read this file.

Part 1 adapts the four principles of
[andrej-karpathy-skills](https://github.com/multica-ai/andrej-karpathy-skills)
(MIT), derived from
[Andrej Karpathy's observations](https://x.com/karpathy/status/2015883857489522876)
on LLM coding pitfalls, to this codebase. Part 2 lists the project facts
those principles depend on.

**Tradeoff:** these rules favour caution over speed. For a trivial change,
use judgment.

---

## Part 1 — How to work

### 1. Think before coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

- State your assumptions. If a request can be read two ways, name both and
  ask; don't pick one silently.
- Say which area a change touches. SkyStream runs several extension
  ecosystems side by side: SkyStream JS plugins, CloudStream, Aniyomi, Vega,
  Seanime, Nuvio and Stremio add-ons. A request about "extensions" or "the
  gear" may mean one of them or all of them.
- For an ecosystem feature, read how the **original app** does it before
  writing code, and copy its behaviour, not a guess:

  | Ecosystem | Original app |
  |---|---|
  | Aniyomi | `aniyomiorg/aniyomi` |
  | Vega | `Zenda-Cross/vega-app` |
  | Seanime | `5rahim/seanime` |
  | CloudStream | `recloudstream/cloudstream` |
  | Nuvio | NuvioTV |

  `docs/extension-settings.md` is an example of that research.
- If a simpler approach exists, say so. Push back when a request would
  break something the owner decided (see Part 2, "Owner decisions").

### 2. Simplicity first

**Minimum code that solves the problem. Nothing speculative.**

- No features, options or settings screens that weren't asked for. Don't
  invent settings an extension doesn't declare, and don't hardcode
  extension names to hide or show things.
- No abstraction for one caller. A shared helper earns its place when a
  second ecosystem really needs it, not before. Ecosystems differ, so
  don't force them through one mechanism.
- No error handling for impossible cases. Do handle the real ones:
  network failures, extensions that throw, and hosts that return an HTML
  page instead of a file.
- If 200 lines could be 50, rewrite them.

### 3. Surgical changes

**Touch only what you must. Clean up only your own mess.**

- Every changed line should trace back to the request.
- Don't reformat files you edit. Never run `dart format` over a whole file
  or directory; the diff would bury the real change.
- Match the surrounding style. Comments say *why*, in plain sentences.
- Don't "improve" nearby code, and don't refactor what isn't broken. If you
  notice unrelated dead code or a bug, mention it instead of fixing it in
  the same change.
- Remove the imports, variables and functions that *your* change made
  unused, and nothing more.
- Keep backward compatibility with data users already have on disk:
  installed extensions, saved settings and stored JSON. A new field must
  read old files that don't have it.

### 4. Goal-driven execution

**Define success criteria. Loop until verified.**

Turn the task into checks you can run:

- "Fix the bug" → write a test that reproduces it, then make it pass.
- "Match the original app" → cite the upstream file and line it follows.
- "Refactor X" → tests pass before and after.

For multi-step work, state a short plan:

```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
```

Done means the checks in Part 2 pass. "It compiles" is not done. Say
plainly what you could not verify (for example, Kotlin that only CI
builds).

---

## Part 2 — Project facts

### Checks (what CI runs, in `.github/workflows/ci.yml`)

```sh
flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
flutter analyze
dart analyze --fatal-infos   # this is the run that reports riverpod_lint findings
flutter test                 # tests tagged live and golden are skipped (dart_test.yaml)
```

- On a slow machine, analyze only the directories you touched
  (`dart analyze --fatal-infos lib/core/vega test/core/vega`), then run
  the related test files.
- The QuickJS extension-engine tests load a native library through
  `LIBQUICKJSC_TEST_PATH`. Build it the way the "Build QuickJS Test
  Bridge" CI step does, or those tests fail with "cannot open shared
  object file".
- The Kotlin engines (for example
  `android/aniyomi-engine/.../AniyomiEngine.kt`) have no host tests.
  CI's *Build Android* job is what checks them, so say so when you change
  one.

### Guard tests that fail on common mistakes

- **Translations** (`test/l10n/`):
  - Every new string goes into `lib/l10n/app_en.arb`, `app_hi.arb` and
    `app_kn.arb` in the same change (`translation_ratchet_test`).
  - Regenerate with `flutter gen-l10n`. The generated files in
    `lib/l10n/generated/` are committed.
  - A duplicate ARB key is silently accepted (the last one wins), so grep
    for a key before adding it (`arb_duplicate_keys_test`).
  - Visible text belongs in the ARB files, not in widgets
    (`hardcoded_strings_test`, which keeps a budget per file).
- **TextEditingController**
  (`test/shared/text_editing_controller_ownership_test.dart`): a State
  field disposed in `dispose()` owns each controller. For a one-off
  prompt, use `TextInputDialog` (`lib/shared/widgets/text_input_dialog.dart`).
- **Native plugins** (`test/platform/native_plugin_surface_test.dart`):
  update it when a platform channel's methods change.

### Code rules learned the hard way

- After an `await`, check `context.mounted` before you use `context`.
- Adding a member to `SkyStreamProvider` (`lib/core/extensions/base_provider.dart`)
  breaks every fake provider in the tests. Update them in the same change.
- `*.g.dart` files are generated and gitignored. Run `build_runner`;
  don't commit them.

### Owner decisions (keep them unless the owner reverses them)

- Both internal players stay: libVLC (the default) and mpv, chosen by the
  user. Don't remove either.
- Aniyomi ships with **no** built-in repository; users add their own.
- No filter system in the search bottom navigation.
- An extension gets a settings gear only when it declares settings, the
  way its original app decides. The gear opens the extension's own
  settings, never a generic screen.
- Seanime browsing requires an AniList login, which the app provides.
