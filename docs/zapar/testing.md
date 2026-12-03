---
description: The Zapar app gates - format, analyze, unit and widget tests, web build, the five Node guards, generated mocks and the CI-only Android screenshot matrix.
---

# Testing and gates

Gates run on the stack's tree, never on a feature branch. The host has no Flutter, Dart or Node
toolchain: run them in the development container or in CI, and report which one actually ran.

## 1. The gates

| Gate | Command | What it covers |
|---|---|---|
| Format | `git ls-files -z '*.dart' \| xargs -0 dart format --output=none --set-exit-if-changed` | Versioned Dart sources only; generated l10n is not checked. |
| Analyze | `flutter analyze --no-fatal-infos` | Static analysis with the project lints; zero errors and warnings, inherited infos as declared debt. |
| Unit and widget tests | `flutter test` | Providers, models, services and widgets. |
| Web build | `flutter build web --release` | The conditional imports, the web stub and the PWA. |
| Guard tests | `node --test scripts/guards/*.test.mjs` | The guard and tag-validator suites. |
| Guards | `node scripts/guards/<guard>.mjs` | The five tree and git checks (below). |
| Mocks | `dart run build_runner build --delete-conflicting-outputs` | Regenerates `*.mocks.dart`; run before the suite when a mock changed. |
| Android | CI only | `flutter build apk`/`appbundle`, on the workflow runner. |
| Screenshots | CI only | `flutter drive` on an emulator, three form factors. |

```text
FAST  |  dart format --set-exit-if-changed .
      |  flutter analyze --no-fatal-infos
      v
      |  flutter test
      |  node --test scripts/guards/*.test.mjs
      |  node scripts/guards/*.mjs
      v
SLOW  |  flutter build web --release
      |  flutter build appbundle / apk        (CI)
      |  flutter drive                       (CI, screenshots)
```

`make analyze`, `make test`, `make format`, `make mocks` and `make guards` wrap the same commands for
the Docker flow. A red gate is a stop, not a warning to note and continue. The Format job runs
`dart format` over the tracked Dart files, so `lib/l10n/generated/` is never part of the format gate.

## 2. Unit and widget tests

- `flutter_test` for everything; `mockito` for collaborators. Generated `*.mocks.dart` files are not
  edited by hand.
- Mock the API client and the audio handler, not the widget tree. Assert the request shape, the state
  transition and the rendered branch.
- One test per branch or call site of our code. Do not test the framework, a declarative route table
  or a constant. Do not repeat coverage a lower test already proves.
- No comments in tests. Rename the test or split it instead.
- Widget tests cover loading, empty, error, populated and denied/unauthorized states for a screen.
- Provider tests cover cursor pagination without duplicates, token expiry, rollback and the
  permission-denied branch.
- New behavior ships in the same commit as its tests; a layer with red or missing tests is not done.

## 3. The five guards

| Guard | Command | What it proves | Limit |
|---|---|---|---|
| Agentic docs | `node scripts/guards/agentic-docs-guard.mjs` | `AGENTS.md`, `docs/AGENTS.md` and `docs/zapar/` have valid frontmatter and every referenced path exists. | Does not review prose. |
| Package identity | `node scripts/guards/package-identity-guard.mjs` | No `applicationId`/`namespace` other than `ar.zap.app`; no keystore, `.env` or `local.properties` committed. | Reads the tree; a secret pasted into a source file is a review concern. |
| Release version | `node scripts/guards/release-version-guard.mjs` | `release/version.json` shape, `versionName`, the `versionCodeBase` range, the 2.1B ceiling and `ready`. | Validates the version file; it does not talk to Play. |
| Layer manifest | `node scripts/guards/layer-manifest-guard.mjs` | `layers.json` matches a regeneration from the 13 commits; every touched seam is declared. | Needs the commits and `upstream/master`; not in a shallow PR checkout. Run after a rebuild. |
| Workflow | `node scripts/guards/workflow-guard.mjs` | Expected triggers and jobs; no deploy from `main`. | Structural, not a run log. |

The guard tests use temporary repositories and workflows and never touch the real anchors. A guard
failure is fixed in the layer that introduced the condition, not baselined away without a reason in
the layer page.

## 4. CI

| Workflow | Trigger | Jobs |
|---|---|---|
| `pipeline.yml` | PR and push to `main` | Guards, format, analyze, unit tests, web build. |
| `release.yml` | Tag `zapar_v*`; dispatch with `dry_run` | Validate → gates → signed AAB + universal APK → Play internal → GitHub Release. |
| `screenshots.yml` | Dispatch and PRs that touch UI paths | Matrix `phone`, `tablet7`, `tablet10`; emulator API 34; `flutter drive`; artifacts. |

`pipeline.yml` is the mandatory gate for a layer. `release.yml` never deploys on a branch push, only
on a tag whose `ready` is `true`; a tag with `ready: false` is rejected before any build. The agent
creates and pushes the app release tag once the gates are green and the remote is reachable; if
credentials are unavailable, the validated tag stays local and the block is reported. Play promotion
stays human.
`screenshots.yml` is CI-only because there is no Android SDK or emulator on the host.

## 5. Screenshots

- Journeys: `integration_test/screenshot_journey_test.dart` captures `01-login`, `02-home`,
  `03-library`, `04-player`, `05-radio` and `06-consent`.
- Driver: `test_driver/integration_test.dart` writes `integration_test/screenshots/<form-factor>-<name>.png`.
- Matrix: `phone`, `tablet7`, `tablet10`, on emulator API 34.
- Tool: `flutter drive` with `--dart-define-from-file=screenshot_defines.json`. The defines are the
  form factor, `SCREENSHOT_MODE`, `SCREENSHOT_WITH_BACKEND` and the `KOEL_*` secrets.
- Output: workflow artifacts; each job fails when no PNG exists.
- The journey is tolerant: a failed sign-in or an absent consent screen still yields the states the
  app shows. Keys, not literals, drive every step.
- No local emulator is expected. Do not claim a screenshot gate from a static widget test.

## 6. What does not run locally

- The Android build, the AAB/APK and any Play upload.
- The emulator screenshot matrix.
- A real audio pipeline on web; `lib/audio_handler_stub.dart` is a development stub.
- A live Zapar backend in unit tests. Tests use fixtures of the contract, so CI does not depend on a
  running server.
- Flutter/Dart/Node commands on the host. If the container is unavailable, the gate is blocked and the
  block is reported; static reading is not a substitute.

## 7. Reviewing a layer

A layer's purity is its declared delta, not the absence of shared files:

```bash
git diff feat/logging~1..feat/logging
git diff base/zapar~1..base/zapar     # ~1 is upstream/master
```

With `main` at the tip, `git merge-base main <anchor>` returns the anchor itself and the diff is empty.
After a rebuild, check twice:

```bash
git log --oneline --first-parent upstream/master..main   # 13
git diff <old-main> <new-main>                           # only the intended change
```

The gates run on the new tip. Anchors themselves trigger no CI.

## 8. Golden rule

A fix goes to the layer that owns the behavior. A new capability is a new layer at the tip. A shared
seam goes to `base/zapar`. Nothing merges without its tests, and nothing releases without the full
gate set.
