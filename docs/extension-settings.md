# Extension settings: how each original app does it

How Aniyomi, Vega and Seanime decide that an extension has settings, how
they show and save them, and how SkyStream follows each. Checked against
the upstream sources (`aniyomiorg/aniyomi`, `yuzono/anime-extensions`,
`Zenda-Cross/vega-app`, `5rahim/seanime`), December 2026.

## Aniyomi

**Where the settings come from.** A source implements
`ConfigurableAnimeSource` and builds an Android preference screen in
`setupPreferenceScreen(screen)`. Values live in the SharedPreferences file
`source_<id>`, which the source reads at runtime.

**When the gear shows (upstream).**
- Every installed extension row has a ⚙ that opens *Extension info*:
  source on/off switches, uninstall, incognito and clear cookies.
- On that page, a source gets its own ⚙ only if it
  `is ConfigurableAnimeSource` (`AnimeExtensionDetailsScreen.kt`).

**The screen.** `SourcePreferencesFragment` builds the source's screen on
the main thread. The dialog title falls back to the preference title.
Changes go through each preference's `OnPreferenceChangeListener`; a
listener returning `false` rejects the value.

**What real sources use.** 188 configurable sources in
yuzono/anime-extensions use these preferences:

| Preference | Sources using it |
|---|---|
| ListPreference | 174 |
| EditTextPreference | 30 |
| MultiSelectListPreference | 22 |
| SwitchPreferenceCompat / SwitchPreference | 20 / 16 |
| CheckBoxPreference | 1 |

They also commonly use `dialogMessage`, `dependency`, `isEnabled` and
change listeners that validate and show a Toast. The shared helper
`keiyoushi.utils.addEditTextPreference(restartRequired = true)` toasts
"Restart the app to apply the new setting."

**SkyStream.**
- The engine (`AniyomiEngine.kt`) builds the same screen against the same
  `source_<id>` file and applies each change through
  `callChangeListener`.
- It runs the screen and listeners on the main thread, so Toasts work.
- Hidden preferences are skipped; every `TwoStatePreference` is a switch
  with its `summaryOn` / `summaryOff`.
- It passes `dialogTitle` and `dialogMessage` on.
- The gear shows when a source is configurable **and** its screen has at
  least one non-category preference (`declaresSettings`). An empty screen
  gets no gear.

## Vega

**Where the settings come from.** The manifest marks providers with
`hasSettings: true`. The provider's `settings.js` exports
`getSettingsSchema()`, a list of fields:

| Field type | What it is |
|---|---|
| toggle | on/off switch |
| select | single choice |
| multiselect | several choices |
| text | free text |
| number | number with optional min/max |
| button | runs `onSettingsAction({key})` |

Values are kept per provider in the kvStore (`author:provider:key`).

**When the gear shows (upstream).** `ProviderCardActions` shows the gear
when `hasSettings && onOpenSettings`. The flag comes from the manifest,
merged with the installed copy; for local bundles it also comes from the
presence of a settings module.

**The modal.** `ProviderSettingsModal` loads the schema when it opens.
Save writes the values; an empty value deletes the key. *Reset* (after a
confirmation) clears every setting and what the provider stored
(`clearProviderStorage`).

**SkyStream.**
- The gear shows when the installed settings module defines
  `getSettingsSchema` and its schema has fields. Until the schema is read,
  or if it can't be read, the manifest's `hasSettings` decides.
- A host's 404/HTML page is never installed as a settings module.
- The dialog draws every field type above, runs buttons, saves to the
  provider's kvStore, and has **Reset to Default**: settings and stored
  data are cleared, while site cookies (e.g. a passed bot check) stay.

## Seanime

**Where the settings come from.** The manifest's
`userConfig {version, requiresConfig, fields[{type: text|switch|select,
name, label, default, options}]}`. Saved values replace `{{name}}` in the
payload; a value that isn't saved uses the field's default.

**When the gear shows (upstream).** The extension card shows the button
when `userConfig` is present (`extension-card.tsx`).

**Load rules (`userconfig.go`).**
- Required and never saved: the extension doesn't load ("user config is
  missing").
- Saved for another `version`: the extension doesn't load until saved
  again ("user config is incompatible"). The saved values are kept and
  pre-fill the form.

**Saving.** Each field saves as value, else default, else empty, together
with the form version. Uninstalling deletes the saved config.

**SkyStream.**
- The gear shows when `userConfig` declares at least one named field, so
  an empty form never opens.
- Saving follows Seanime (an empty field takes its default) and records
  the form version.
- An update keeps the saved values. A new form version marks the
  extension "Needs setup" until it is saved once.
- The form shows "Default: …" and Seanime's warning line. Secret-looking
  fields are obscured.
