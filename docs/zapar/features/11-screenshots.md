---
description: Layer 11 of the app stack - CI-only screenshot journeys across three form factors, with a flutter drive runner, tolerant UI states, stable widget keys, PNG artifacts and a release-ready version file.
---

# Layer 11 — Screenshot journeys (`feat/screenshots`)

`feat/screenshots` turns the screenshot workflow wired by layer 0 into a real product check. A
`flutter drive` journey boots the app on an Android emulator, signs in with the CI account, accepts
consent when the server requires it and captures the six screens release 1 must show. The workflow
publishes one PNG set per form factor and fails when no PNG was produced.

**Commit:** `ci: capture the main journeys on CI screenshots`
**Anchor:** `feat/screenshots`
**Parent:** `feat/i18n-coverage`

## 1. Need

Branding, layout and copy changed in every layer, but nothing exercised the assembled app on a
device. Widget tests prove branches, not a login screen that fits, a library that scrolls, a player
that opens or a consent gate that blocks. The host has no Android SDK, no emulator and no Flutter, so
the only place where the full app can be rendered is GitHub Actions.

The workflow already existed (`.github/workflows/screenshots.yml`); its preflight job skipped while
`integration_test/` and `test_driver/` did not exist. This layer adds both directories, the journey,
the driver and the keys the journey needs. It does not modify the workflow.

## 2. CI-only contract

| Piece | Value |
|---|---|
| Trigger | `workflow_dispatch` and pull requests that touch `lib/**`, `integration_test/**`, `test_driver/**`, `pubspec.yaml` or the workflow. |
| Runner | `ubuntu-latest`, Flutter 3.41.6, Java 17, Android emulator API 34 `x86_64`, KVM enabled. |
| Command | `flutter drive --driver=test_driver/integration_test.dart --target=integration_test/screenshot_journey_test.dart --dart-define-from-file=screenshot_defines.json` |
| Matrix | `phone`/`pixel_6`, `tablet7`/`Nexus 7 2013`, `tablet10`/`Nexus 6`; `max-parallel: 1` because each job owns an emulator. The `tablet10` profile is the large phone the base workflow pins, not a 10-inch tablet; changing it is a layer 0 workflow change. |
| Artifact | `screenshots-<form_factor>` from `integration_test/screenshots/**/*.png`; `if-no-files-found: error`. |

The job reads `KOEL_HOST`, `KOEL_EMAIL` and `KOEL_PASSWORD` from the `Test` environment secrets and
fails the preflight when any is empty. The values are written to `screenshot_defines.json` and never
printed; the journey and the driver never log them and never put them in a file name.

Defines, as produced by the workflow:

| Define | Default | Use |
|---|---|---|
| `INTEGRATION_TEST` | `true` | Marks the run as an integration test; informational. |
| `SCREENSHOT_MODE` | `true` | Without it the journey registers a skipped test and captures nothing. |
| `FORM_FACTOR` | matrix value | Prefixes every PNG file name. The driver resolves it from the define, then the process environment, then `screenshot_defines.json`, and falls back to `phone`. |
| `SCREENSHOT_WITH_BACKEND` | `true` (`vars` override) | Signing in is optional; `false` captures the login state without credentials. |
| `KOEL_HOST` | secret | Host typed into the login form. |
| `KOEL_EMAIL` | secret | Email typed into the login form. |
| `KOEL_PASSWORD` | secret | Password typed into the login form. |
| `SCREENSHOT_SEARCH_TERM` | `zamba` | Reserved for a search capture; the current journey does not search. |

## 3. Runner and driver

`test_driver/integration_test.dart` calls `integrationDriver` from
`package:integration_test/integration_test_driver_extended.dart` with an `onScreenshot` callback.
The callback receives the PNG bytes, creates `integration_test/screenshots/` recursively, writes
`<form-factor>-<name>.png` relative to the project root and returns `true`. Names are sanitized to
`[A-Za-z0-9_.-]` before touching the filesystem, and returning `false` would fail the run.

`flutter drive` does not reliably forward defines to the host driver, so the form factor is resolved
from `FORM_FACTOR` in the define, then in the process environment, then in the generated
`screenshot_defines.json`, and only then falls back to `phone`. On the CI runner the file exists, so
each matrix job names its PNGs with its own form factor.

`pubspec.yaml` adds `integration_test` and `flutter_driver` from the Flutter SDK as dev
dependencies. They are test-only; the release build does not include them.

## 4. Journey

`integration_test/screenshot_journey_test.dart` calls
`IntegrationTestWidgetsFlutterBinding.ensureInitialized()`, then `app.main()`, and polls frames with
a real timeout instead of assuming the network settled. On Android it calls
`convertFlutterSurfaceToImage()` before the first capture, as the integration test API requires.

| Capture | When | Tolerance |
|---|---|---|
| `01-login` | Login form is visible. | Captured before signing in. With `SCREENSHOT_WITH_BACKEND=false` or no credentials the journey ends here; otherwise it continues with the state the app reaches. |
| `02-home` | Bottom tab `tab-home` is visible. | Waits up to 90 seconds after sign-in or consent; skipped when home never opens. |
| `03-library` | Library menu is visible after tapping `tab-library`. | Captured when the songs or radio entries exist. |
| `04-player` | After tapping the first `PlayableRow` and opening the mini player. | If the queue never populates, the visible songs state is captured instead. |
| `05-radio` | After tapping `library-radio` and the radio screen renders. | Skipped when radio is not supported by the backend; empty and error states are still captured. |
| `06-consent` | A `ConsentScreen` is on screen. | Captured at startup or after sign-in. The journey ticks the two checkboxes and taps the accept button only when both `onChanged` callbacks and the button are enabled; it never fabricates acceptance. |

Every step is guarded by `finder.evaluate().isNotEmpty`, so a backend outage degrades the journey
into the states the app can actually show instead of aborting before any artifact exists. Sign-in and
consent may resolve directly to home; consent may be absent. No step depends on a Spanish or English
literal: the journey uses keys.

## 5. Keys

The journey needs stable handles; the layer adds keys only, with no copy, layout or behavior change.

| Surface | Key | File |
|---|---|---|
| Login host, email, password, submit | `login-host`, `login-email`, `login-password`, `login-submit` | `lib/ui/screens/login.dart` |
| Bottom tabs | `tab-home`, `tab-search`, `tab-library` | `lib/ui/screens/main.dart` |
| Library entries | `library-songs`, `library-radio` | `lib/ui/screens/library.dart` |
| Song row | `playable-<id>` | `lib/ui/widgets/simple_playable_list.dart`, `lib/ui/widgets/sliver_playable_list.dart` |
| Radio row | `radio-<id>` | `lib/ui/screens/radio_stations.dart` |
| Mini player | `mini-player` | `lib/ui/widgets/mini_player.dart` |
| Consent | `consentTermsCheckbox`, `consentPrivacyCheckbox` (existing), `consent-accept` | `lib/ui/screens/consent_screen.dart` |
| Language button | `languageButton` (existing) | `lib/ui/widgets/language_button.dart` |

## 6. Release

`release/version.json` flips `ready` to `true` with `versionName: "2.2.10"` and
`versionCodeBase: 2020600001`. Layer 11 is the release 1 cap: the tag is created only after the
screenshot matrix, the pipeline gates and the release dry run are green. A published tag never moves.

## 7. Acceptance

- `integration_test/` and `test_driver/` exist, so the workflow preflight stops skipping.
- `flutter drive` produces `phone-01-login.png`, `tablet7-02-home.png`, `tablet10-03-library.png`
  and the remaining captures per form factor, and the artifact upload finds them.
- A failing sign-in still yields PNGs for the states the app shows; the job fails only when no PNG
  exists or the journey throws.
- `dart format --set-exit-if-changed lib test integration_test test_driver` is clean;
  `flutter analyze`, `flutter test` and `flutter build web --release` stay green.
- `release/version.json` passes `release-version-guard` with `ready: true` and no tags yet.

## 8. Centrals

| Shared file | Change |
|---|---|
| `pubspec.yaml` | `integration_test` and `flutter_driver` in `dev_dependencies`. |
| `lib/ui/screens/login.dart`, `main.dart`, `library.dart`, `consent_screen.dart` | Stable `ValueKey`s only. |
| `lib/ui/widgets/playable_row` call sites, `mini_player.dart` | Stable `ValueKey`s only. |
| `release/version.json` | `ready: true`. |
| `.gitignore` | Ignores `integration_test/screenshots/`, the PNGs the driver writes on a device. |
| `.github/workflows/screenshots.yml` | Unchanged; the layer consumes its command, matrix and artifact path. |

## 9. Local limits

There is no Flutter, Android SDK, `adb` or emulator on the host or in the development container.
The journey is not run locally and no local screenshot run is claimed. CI is the only executor; a
missing emulator or secret is a reported block, not a reason to replace the gate with static reading.
