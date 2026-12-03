---
description: Layer 0 of the app stack - the Zapar foundation, its identity, platform seams, web development build, CI/CD, guards, docs and acceptance criteria.
---

# Layer 0 — Zapar foundation (`base/zapar`)

`base/zapar` is the first commit over `upstream/master` and the only declared exception to the layer
dependency rule. It is not a complete product: it creates the identity, the seams and the delivery
machinery every later layer uses. The tip of the stack is the product.

**Commit:** `chore: lay the zapar platform foundation`
**Anchor:** `base/zapar`
**Parent:** `upstream/master` `f617f2f3`

## 1. Need

The fork must be a publishable app, not an upstream checkout with a local patch series. It needs a
stable Play identity, a host that is not a build secret, a provider tree and API client that layers can
extend, a web build for development, CI that can build Android and release to Play, guards that keep the
identity and version honest, and one documentation corpus for both repos.

## 2. Scope by area

### 2.1 Identity and platform

- `applicationId`, `namespace` and the iOS bundle id are `ar.zap.app`.
- `MainActivity.kt` moves to `android/app/src/main/kotlin/ar/zap/app/`.
- `versionCode` and `versionName` come from `-P` in CI; the signing config stays in the keystore.
- `lib/constants/strings.dart`: the default host is `https://zap.ar`; `KOEL_HOST` is a development
  override only. `AppStrings.appName` is the branding seam.
- `lib/app_providers.dart`: the provider tree is extracted from `main.dart` so a layer registers a
  provider instead of rewriting bootstrap.
- `lib/utils/platform_compat.dart`: replaces direct `dart:io` platform checks for the web build.
- `lib/utils/api_request.dart`: keeps upstream's injectable client and adds the logging seam; the log
  screen is layer 1.
- `lib/l10n/` + `l10n.yaml`: the localization seam, seeded with `tabHome`, `tabSearch` and
  `tabLibrary`; full coverage is layer 10.
- `analysis_options.yaml`: upstream lints plus the fork's rules. The analyze gate blocks errors and
  warnings; infos are not fatal and the inherited ones stay as declared debt, because upstream never
  ran under `flutter_lints`. Three rules that are new in `flutter_lints` 6 —
  `use_super_parameters`, `unnecessary_underscores` and `strict_top_level_inference` — are disabled
  here: they would rewrite ~130 upstream sites and make every upstream rebase conflict. A dedicated
  layer adopts them once the stack settles.

### 2.2 Web development

- `web/index.html`, `web/manifest.json`, icons and the PWA shell (fine branding is layer 2).
- `lib/audio_handler_stub.dart` against the 3.41.6 audio handler; no-op methods, volume/repeat state,
  no real `AudioService.init` in the browser.
- `lib/utils/default_art_uri_web.dart` and conditional imports in `main.dart`.
- `kIsWeb` guards in downloads, initial screen, API and platform compatibility.
- `Dockerfile` with Flutter 3.41.6 web-only and a `Makefile` with `build`, `dev`, `test`, `analyze`,
  `format`, `mocks`, `guards`, `shell`, `clean` and `doctor`.
- The docs state that web is development-only and that audio is a stub.

### 2.3 CI/CD

| Workflow | Trigger | Jobs |
|---|---|---|
| `pipeline.yml` | PR and push to `main` | Guards, format, analyze, unit tests, web build. |
| `release.yml` | Tag `zapar_v*`; dispatch (dry run) | Validate → gates → signed AAB + universal APK → Play internal → GitHub Release. |
| `screenshots.yml` | Dispatch and UI-path PRs | `phone`, `tablet7`, `tablet10` on emulator API 34; `flutter drive`; artifacts. |

`release/version.json` starts as:

```json
{
  "versionName": "2.2.10",
  "versionCodeBase": 2020600001,
  "ready": false
}
```

The `validate` job is a minimal filter: it checks the tag format, `versionName`, `ready` and the
computed versionCode. It does not inspect the tag object, ancestry, the remote tag list or the `-Y`
sequence. The Format job runs `pub get` then formats every tracked Dart file with
`git ls-files -z '*.dart' | xargs -0 dart format --output=none --set-exit-if-changed`. The gate covers
versioned sources only: `lib/l10n/generated/` is generated after it and never checked.

`pubspec.yaml` declares `sdk: ">=3.9.0 <4.0.0"`, so `pub get` writes `languageVersion: 3.9` in the
package config and `dart format` uses the tall style. The Analyze job runs
`flutter analyze --no-fatal-infos`: errors and warnings fail the job, inherited infos do not. The
base normalizes the upstream tree once in tall style (201 of the 277 tracked Dart files fit the base
commit changed) so the format gate is green from the first commit; the change is layout only and does
not alter behavior.

The release contract, the versionCode arithmetic and the secrets are in
[`release-playstore.md`](../release-playstore.md).

### 2.4 Guards and worktrees

- `scripts/guards/agentic-docs-guard.mjs`: frontmatter and `docs/zapar/` references.
- `scripts/guards/package-identity-guard.mjs`: only `ar.zap.app`; no keystore, `.env` or
  `local.properties` in the tree.
- `scripts/guards/release-version-guard.mjs`: `release/version.json` shape, the `versionCodeBase`
  range, the 2.1B ceiling and `ready`.
- `scripts/guards/layer-manifest-guard.mjs`: `layers.json` is regenerable from the anchors.
- `scripts/guards/workflow-guard.mjs`: expected triggers and jobs; no deploy from `main`.
- Node tests for the guards and the tag validator.
- `scripts/worktree.sh` with `list`, `path`, `ensure`, `remove`, `doctor` and `env`; worktrees live in
  `/proyectos/zapar/worktrees/app/<slug>`; `ensure` does not create branches.

### 2.5 Documentation

- `AGENTS.md` at the repo root, in English, with the rules that are not layer-specific.
- `docs/AGENTS.md` with the frontmatter rule and the guard check.
- The full `docs/zapar/` corpus: workflow, delivery, cross-repo, backend runbook, module map,
  mapping, testing, local development, agent environment, release, upstream sync, decisions, API
  contract, archive and this page.
- `layers.json` and `layers.upstream.json` for layer 0.

## 3. Declared seams

| Seam | Contract | Consumers |
|---|---|---|
| API client | `lib/utils/api_request.dart` | Every layer that calls the API. |
| Logging | the hook in the client, `lib/services/log_service.dart` by layer 1 | Layer 1, then all layers. |
| Providers | `lib/app_providers.dart` | Layers 1–12. |
| Platform | `lib/utils/platform_compat.dart` | Every shared screen and utility. |
| Localization | `lib/l10n/`, `l10n.yaml` | Layers 3, 4, 5, 6, 7, 8, 9, 10, 12. |
| Audio | `lib/audio_handler.dart`, `lib/audio_handler_stub.dart` | Playback and radio layers. |
| Theme tokens | `lib/constants/colors.dart`, `lib/ui/theme_data.dart` | Layer 2 and every new screen. |
| Router | `lib/router.dart` | Every screen layer. |
| Feature flags | `lib/utils/features.dart` | Layers 2, 4, 6, 9, 12. |
| Release | `release/version.json` | Layer 11 and every release. |

## 4. Declared centrals

The layer touches these shared or upstream files; the list is also in `layers.json`:

- `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `.gitignore`
- `lib/main.dart`, `lib/router.dart`, `lib/audio_handler.dart`
- `lib/constants/strings.dart`, `lib/constants/colors.dart`
- `lib/ui/app.dart`, `lib/ui/theme_data.dart`
- `lib/l10n/`, `l10n.yaml`
- `AGENTS.md`, `docs/AGENTS.md`, `docs/zapar/`, `.agents/skills/`

The base also normalizes the upstream tree once with the tall style of the declared SDK (language
version 3.9), so `dart format --set-exit-if-changed` over the tracked Dart files is green from the
first commit. The change is whitespace only and does not alter behavior.

## 5. Acceptance criteria

- `main` is one commit over `upstream/master`:
  `git log --first-parent upstream/master..main | wc -l` prints `1`.
- `dart format` reports `0 changed` on an export of the commit with a `languageVersion` 3.9 package
  config; `flutter analyze --no-fatal-infos` passes with zero errors and zero warnings; `flutter test`
  is green; `flutter build web --release` is green.
- The guards and their tests are green.
- `pipeline.yml` is green on a PR and on `main`.
- `release.yml` on a dispatch builds the AAB and APK without uploading; a tag with `ready: false`,
  a different `versionName` or a versionCode above the ceiling is rejected.
- The archive is pushed and the external bundle exists; `dev-web` is still at `d151cbbf`.
- No `zapar_v*` tag exists and Play has not been touched.
- `delivery.md`, `cross-repo.md` and `backend-gaps.md` are complete.
- The agent documents the GitHub default-branch change; the human performs it.

## 6. Out of scope

Branding, complete i18n, SSO, anonymous, consent UI, roles, welcome, radio, logging, screenshots and
trust and safety are later layers. The base does not create a release tag, does not publish to Play and
does not rewrite a `web` layer.

## 7. Related pages

- [`../workflow.md`](../workflow.md): how the base sits in the stack.
- [`../delivery.md`](../delivery.md): the order after the base.
- [`../testing.md`](../testing.md): the gates named here.
- [`../release-playstore.md`](../release-playstore.md): the release contract.
