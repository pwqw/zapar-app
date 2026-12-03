---
description: Layer 10 of the app stack - complete ES/EN coverage, a persisted language selector, locale-aware dates and numbers, and an English fallback for every unsupported language.
---

# Layer 10 — Full ES/EN coverage (`feat/i18n-coverage`)

`feat/i18n-coverage` turns the localization seam from layer 0 into a complete product surface. Every
user-visible string lives in the ARB files, the app exposes a language selector that works before and
after sign-in, and dates, durations and counts follow the active locale. Any language other than
Spanish resolves to English.

**Commit:** `feat: cover the app in Spanish and English`
**Anchor:** `feat/i18n-coverage`
**Parent:** `feat/radio-direct`

## 1. Need

The base layer seeded three tab labels and the generated `AppLocalizations` accessor, and each feature
layer added keys as it built its screens. The remaining tree still had English literals in navigation,
empty states, action sheets, edit forms, overlays, dialogs and accessibility labels. A Spanish user
saw a half-translated app, and there was no way to change language inside the app.

The product also needs the language to survive a relaunch, to apply without a restart and to control
regional formatting: `DateFormat.yMMMd()` used the process default, so a Spanish app rendered English
month names.

## 2. Locale architecture

| Piece | Contract |
|---|---|
| `lib/utils/preferences.dart` | `String? get locale` / `set locale(String?)` under the `locale` key. `null` means system; `en` and `es` persist an explicit choice. |
| `lib/providers/locale_provider.dart` | `LocaleProvider extends ChangeNotifier`: `Locale? locale`, `String get storedValue` (`system`, `en`, `es`), `Future<void> load()`, `Future<void> setLocale(Locale?)`, `String get languageTag` (`en` or `es`, resolving the system locale). |
| `lib/app_providers.dart` | Registers `LocaleProvider` with `lazy: false`; `buildKoelSingleChildProviders` accepts an already-loaded instance. |
| `lib/main.dart` | Builds `LocaleProvider`, awaits `load()` and passes it to the provider tree before `runApp`. |
| `lib/ui/app.dart` | `MaterialApp` gets `locale: localeProvider.locale`, `supportedLocales` from the ARB and a `localeResolutionCallback` (`resolveAppLocale`) that maps `es` to Spanish and everything else to English. Also updates `Intl.defaultLocale` from `languageTag`. |

`load()` reads the stored value, ignores anything that is not `en` or `es`, applies
`Intl.defaultLocale` and the `timeago` locale, then notifies. Changing the language is a normal
`notifyListeners`, so the whole tree rebuilds in the new language without a restart.

The provider is injectable with a `systemLocale` for tests; production resolves
`PlatformDispatcher.instance.locale`.

## 3. Language selector

`lib/ui/widgets/language_button.dart` owns the only dialog and the toolbar button:

- Three options: **System**, **English**, **Español**. The active option carries a check mark.
- Choosing an option pops the dialog immediately and calls `LocaleProvider.setLocale`, so the change
  applies at once and is persisted.
- Every string comes from the ARB (`languageTitle`, `languageSystem`, `languageEnglish`,
  `languageSpanish`). Language names stay in their own language in both locales.

Entry points:

| Surface | Placement |
|---|---|
| Login | `LanguageButton` pinned to the top-right of the scaffold, visible without a session. |
| Signed-in / anonymous profile | `ProfileAvatar` menu entry **Language**; the menu already exists for both session kinds. |

The same dialog is reused; there is no second copy.

## 4. String audit

Every literal that reaches a person was moved to `app_en.arb` / `app_es.arb` and read through
`AppLocalizations.of(context)`. The audit covered `lib/ui/`, `lib/providers/`, `lib/utils/` and
`lib/constants/` and these surfaces:

- Navigation: tabs, library menu, search sections, screen headings.
- Empty, loading and error states, including the offline banner and the slow-load message.
- Action sheets: album, artist, playable, podcast, radio, quick actions, swipe gestures.
- Forms: create/edit playlist, folder, album, artist and radio; add podcast; login; 2FA.
- Overlays: queued, added, removed, deleted, refreshed, failure copies.
- Dialogs: logout, delete playlist, delete station, unsubscribe, errors, language.
- Accessibility: verified badge, welcome message, playback-error icon, language button tooltip.
- Sort menus and the empty-state hints that interleave an icon inside a sentence.

Not translated, by rule: artist, album, playlist, station and podcast names; hosts and URLs from the
server; API values and enum keys; log messages and exceptions; server-owned branding and welcome copy.

`AppLocalizations` keys are semantic (`playlistsDeleteTitle`, `commonQueuedNext`), reused when the text
is identical (`commonCancel`, `commonPlayAll`, `libraryAlbums`) and documented with a description in
both ARB files. Counts use ICU plurals (`genresSongCount`, `playlistsFolderCount`, existing
`mySongsSummary`); interpolations are declared as placeholders.

## 5. Copy rules

- Spanish is neutral Rioplatense: “Ingresá”, “Tocá”, “Revisá”, “Deslizá” — second person, no regional
  slang and no formal “usted”.
- Labels are short and verb-first; errors say what failed and what to do next.
- Punctuation follows the language: `¿…?` and `¡…!` in Spanish, `…` for ellipses in both.
- A sentence that embeds a user value uses a placeholder (`Delete "{name}"?`), never concatenation.
- Language names are never translated: **English** and **Español** appear unchanged in both ARB files.

## 6. Dates and numbers

- `lib/ui/widgets/playable_row.dart` formats podcast dates with
  `DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())` and passes the same tag to
  `timeago.format`, so “15 ene 2020” and relative times follow the interface language.
- `Intl.defaultLocale` and the `timeago` default locale are updated by `LocaleProvider` on load and on
  every change.
- Counts that used manual plural suffixes (`song${s}`, `playlist${s}`) now use ARB plurals, so both the
  word and the number stay correct.
- No number format was changed for its own sake; durations keep their existing `h`/`min` shape.

## 7. Fallback

`resolveAppLocale` returns `Locale('es')` only when the requested language code is `es`; every other
language, including unsupported system languages and malformed tags, resolves to `Locale('en')`.
The same rule backs `LocaleProvider.languageTag` and the API `locale` field, so the interface, the date
formatter and the anonymous-session locale never disagree.

## 8. Acceptance

| Check | Where |
|---|---|
| EN and ES expose the same message keys, all non-empty, with matching placeholders and a description each. | `test/l10n/arb_parity_test.dart` |
| Every plural message declares the placeholders it interpolates. | `test/l10n/arb_parity_test.dart` |
| Locale defaults to system, persists `en`/`es`, reloads, clears and falls back to English. | `test/providers/locale_provider_test.dart` |
| The selector opens, applies English and Spanish, persists and offers the system option. | `test/ui/widgets/language_button_test.dart` |
| A Spanish `MaterialApp` renders Spanish; an unsupported locale renders English. | `test/ui/app_test.dart` |
| `DateFormat.yMMMd('es')` produces a Spanish month for a fixed date. | `test/l10n/date_format_test.dart` |
| No user-visible literal remains outside the ARB. | Audit in this page plus the existing widget tests, which now resolve their copy through `AppLocalizations`. |

## 9. Centrals

Shared files this layer touches:

| File | Change |
|---|---|
| `lib/l10n/app_en.arb`, `lib/l10n/app_es.arb` | 200 new keys with descriptions, placeholders and plurals. |
| `lib/providers/providers.dart`, `lib/app_providers.dart`, `lib/main.dart` | Register and preload `LocaleProvider`. |
| `lib/ui/app.dart` | Locale, resolution callback and `Intl.defaultLocale`. |
| `lib/ui/widgets/widgets.dart` | Export `LanguageButton`. |
| `lib/utils/preferences.dart` | `locale` key. |
| `lib/ui/widgets/language_button.dart` | New selector and dialog. |
| `test/extensions/widget_tester_extension.dart` | Unchanged; tests already mount the ARB delegates with `locale: en`. |
| Tests without delegates | `genres_screen_test`, `create_playlist_*`, `podcast_action_sheet_test`, `form_sheet_test`, `swipe_to_queue_dismissible_test` now mount `AppLocalizations.localizationsDelegates`. |

The layer does not touch `android/`, `ios/`, `web/`, `.github/`, `scripts/`, `release/` or
`docs/zapar/layers*.json`.
