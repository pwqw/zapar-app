# AGENTS.md — Zapar Player

Zapar Player is the Flutter client for the Zapar music platform: a fork of
[`koel/player`](https://github.com/koel/player) published on Google Play as `ar.zap.app`. It talks to
the Zapar backend in `../web` and defaults to `https://zap.ar`. The product tree is a linear stack
over `upstream/master`; read `docs/zapar/` before changing a layer.

## 1. Identity and platform

| Item | Value |
|---|---|
| Product | Zapar Player |
| Fork of | `koel/player` |
| Upstream base | `upstream/master` at `f617f2f3e9478ec0a90a00adbfe420565386c440` (2026-08-22) |
| Flutter / Dart | Flutter 3.41.6, Dart bundled with that SDK |
| Android | `applicationId` and `namespace` are `ar.zap.app`; `targetSdk` 36 |
| iOS | bundle id `ar.zap.app` in every configuration; Android-first, no App Store pipeline |
| Backend host | `https://zap.ar`; `KOEL_HOST` is a development override only |
| versionName | `2.2.10` |
| versionCode base | `2020600001` in `release/version.json` |

`ar.zap.app` is frozen. `com.zapar.app` is a different Play listing and `dev.koel.player` does not
exist; changing the package creates a new app and loses installations. The display name comes from
branding, never from the package id.

The app is a client. ACL, roles, consent state, moderation, branding settings, share metadata,
seeders and every server-side policy live in `../web`; never vendor them into Dart.

## 2. Architecture

- **Provider tree.** `lib/app_providers.dart` is the composition root. Layers add providers there or
  in the owning provider file; a widget does not build its own tree.
- **API client.** `lib/utils/api_request.dart` is the injectable HTTP client inherited from upstream.
  It carries the logging seam and a single place for host, headers and error decoding. Do not invent
  endpoints or call `http` directly from a screen.
- **Models.** Models are hand-written and immutable-ish, as upstream does. There is no code
  generator for API models; do not introduce one for a single feature.
- **Router.** Navigation lives in `lib/router.dart`. Route state follows upstream; a layer registers
  its screens there or behind the existing route-state mechanism.
- **Audio.** Native playback uses `audio_service` + `just_audio` through `lib/audio_handler.dart`.
  Web uses `lib/audio_handler_stub.dart`: no-op methods and volume/repeat state, never a real
  `AudioService.init` in the browser. Web audio is a development stub, not a product promise.
- **Localization.** `lib/l10n/` with `l10n.yaml`; ARB is the source of user-visible strings. The base
  layer seeds `tabHome`, `tabSearch` and `tabLibrary`; layer 10 completes ES/EN.
- **Feature flags.** Read `/api/data` from `lib/utils/features.dart` and the data provider. The
  `X-Api-Version` header is informational: it never enables a feature.
- **Platform.** `lib/utils/platform_compat.dart` replaces direct `dart:io` checks in shared code.
  Conditional imports and `kIsWeb` guards keep the web build green.

Upstream already owns the library screens, downloads, favorites, playback resilience, 2FA, quick
actions, action sheets and route state. Extend them; do not reimplement them.

## 3. Dart and Flutter rules

- Explicit types on public APIs and non-obvious locals. `const` wherever the analyzer allows it.
- State through `provider` / `ChangeNotifier`; a widget renders, a provider decides. No business
  logic in `build()` and no API calls from a widget.
- Colors come from tokens in `lib/constants/colors.dart` and the theme; never hardcode a hex value in
  a widget. Spacing uses the existing dimensions.
- Every user-visible string goes through ARB. No literal copy in a widget, a snackbar or a dialog.
- Use `LogService` for diagnostics. Never log a token, password, `id_token` or cookie. Redact before
  buffering.
- Guard every `BuildContext` use after an `await` with `mounted`; prefer `context.mounted` in
  callbacks.
- Use `platform_compat` instead of `Platform.isAndroid` / `Platform.isIOS` in shared code. A new
  platform check that cannot be expressed there is a platform seam change, not a local `dart:io`
  import.
- Prefer small widgets and named helpers over comments. A comment explains a hidden invariant or an
  external workaround, never the next line.
- Do not add a dependency for one screen. Check whether upstream or the SDK already solves it.

## 4. Testing

- `flutter_test` for unit and widget tests; `mockito` for collaborator mocks.
- Generated `*.mocks.dart` files are not edited by hand. Regenerate with
  `dart run build_runner build --delete-conflicting-outputs`.
- One test per branch or call site of our code, not one per framework path. Do not test the
  framework or repeat coverage a lower test already proves.
- No comments in tests. The test name and the assertions are the documentation.
- Widget tests cover the states a screen can render: empty, loading, error, populated and the denied
  branch. Provider tests cover request shape, cursor handling and rollback.
- New behavior ships in the same commit as its tests. A layer with red tests is not finished.

## 5. Local and CI

The host has no Flutter, Dart or Node toolchain. Do not pretend a local `flutter` or `node` run
happened.

| Environment | What runs there |
|---|---|
| Development container | Flutter 3.41.6 web-only: `dart format`, `flutter analyze`, `flutter test`, `flutter build web`, guards |
| GitHub Actions `pipeline.yml` | The same gates plus artifact build on every PR and push to `main` |
| GitHub Actions `release.yml` | Tag validation, gates, signed AAB + universal APK, Play internal, GitHub Release |
| GitHub Actions `screenshots.yml` | Android emulator, `flutter drive`, phone/tablet7/tablet10 artifacts |

Android builds and screenshots are CI-only: there is no Android SDK on the host and no local
emulator. Secret material (`KEYSTORE_*`, `GOOGLE_PLAY_SERVICE_ACCOUNT`, `GOOGLE_SERVER_CLIENT_ID`,
`KOEL_*`) stays in Actions. `.env`, `android/local.properties` and any keystore are ignored and never
committed.

Gates before declaring work done:

```bash
dart format --set-exit-if-changed .
flutter analyze
flutter test
flutter build web --release
node --test scripts/guards/*.test.mjs
node scripts/guards/agentic-docs-guard.mjs
node scripts/guards/package-identity-guard.mjs
node scripts/guards/release-version-guard.mjs
```

`make` wraps the same commands for the Docker flow (`make analyze`, `make test`, `make guards`,
`make doctor`). If the container is unavailable, report the block; do not substitute static reading
for a gate. The CI Format job runs `dart format` over the tracked Dart files, so the format gate
covers versioned sources only and never `lib/l10n/generated/`.

## 6. Cross-repo work in `../web`

`/proyectos/zapar/web` is the Laravel backend. It is readable always and editable for:

1. an item listed in `docs/zapar/backend-gaps.md`, or
2. a new backend need discovered by an app layer, documented in `backend-gaps.md` **before** editing.

Rules while inside `web`:

- `web/AGENTS.md` and `web/docs/zapar/` govern; its gates and skills win.
- Keep the session rooted in `app`; use absolute paths or `git -C /proyectos/zapar/web`. Never open a
  second work session in `web`.
- One layer is one commit at the top of the `web` stack. Rewriting an existing layer needs human
  approval and a verified bundle/replay.
- Push `web main` only with green gates. Never create a `web` tag or deploy; the human does that.
- No opportunistic refactor and no product change that was not declared in `backend-gaps.md`.
- On return, update `docs/zapar/api-contract.md` with the new `web main` SHA, endpoints and fields,
  then unlock the app layer that consumes it.

The full procedure is in [`docs/zapar/cross-repo.md`](docs/zapar/cross-repo.md).

## 7. Linear stack

`main` is a linear history: `base/zapar` plus one commit per `feat/*` layer, 13 commits total over
`upstream/master`. The tip tree is the product. There are no merges, no per-feature branches and no
fix branches.

| # | Anchor | Capability |
|---|---|---|
| 0 | `base/zapar` | Identity, platform seams, web dev, CI, guards and docs. |
| 1 | `feat/logging` | `LogService` and the in-app log screen. |
| 2 | `feat/branding` | Zapar name, palette, icons, splash, PWA and notification channel. |
| 3 | `feat/legal-consent` | Terms/privacy acceptance and the mutation gate. |
| 4 | `feat/anonymous-sessions` | Account-less listening with restrictions. |
| 5 | `feat/google-sso` | Android Google Sign-In with consent. |
| 6 | `feat/roles-visibility` | Roles, visibility, verification, downloads and no Plus surface. |
| 7 | `feat/my-songs` | Own songs for artists and managers. |
| 8 | `feat/welcome-message` | Configurable login greeting. |
| 9 | `feat/radio-direct` | Radio straight from the station host. |
| 10 | `feat/i18n-coverage` | Full ES/EN coverage. |
| 11 | `feat/screenshots` | CI screenshot journeys. |
| 12 | `feat/serverless-playback` | Raw playback, ICY relay and cleartext radio on Android. |
| 13 | `feat/trust-safety` | Reports, explicit label and moderation state. Backlog, not built. |

Rules:

- A change enters the layer that owns it. A fix rewrites that layer; it never gets a layer of its own.
- Anchors are local review refs. Read a layer with `git diff <anchor>~1..<anchor>`; never
  `merge-base main <anchor>`, which returns the anchor itself at the tip.
- One layer is one commit. An anchor takes no second commit.
- To change a layer, rewrite it and replay the later layers in order; the new tip is the old tip plus
  the intended change.
- Upstream is absorbed with `git fetch upstream && git rebase --update-refs upstream/master`, never
  with a merge or a merge commit.
- Anchors are not pushed, not merged and not checked out across a sync.
- `docs/zapar/layers.json` and `docs/zapar/layers.upstream.json` record the declared delta.

Details: [`docs/zapar/workflow.md`](docs/zapar/workflow.md) and
[`docs/zapar/upstream-sync.md`](docs/zapar/upstream-sync.md).

## 8. Release on Play

A release is a tag `zapar_v2.2.10-Y` on `main`. The agent creates and pushes the tag when the gates
are green and the remote is reachable; if credentials are unavailable, it leaves the validated tag
local and reports the block. Promotion in Play remains human.

- `Y` starts at `1`; a rebuild increments it. A published tag never moves.
- `release/version.json` carries `versionName`, `versionCodeBase` and `ready`.
- The effective versionCode is `versionCodeBase + (Y - 1)`. It must be an integer in
  `[1, 2100000000]`. Never lower or reuse a code; Play rejects downgrades.
- `release.yml` filters the tag format, `versionName`, `ready` and the computed versionCode, builds a
  signed AAB and a universal APK with the same versionCode, uploads to the **internal** track and
  attaches both artifacts to a GitHub Release. Tag type, ancestry, the remote tag list and `-Y`
  order are not checked.
- Promotion to production is manual. If a build fails after internal, promote the previous build or
  ship a higher code; never delete the tag.
- The agent creates the app release tag and does not promote in Play or touch Play Console. `web`
  tags, `web` deploys and Play promotion are human actions.

Details: [`docs/zapar/release-playstore.md`](docs/zapar/release-playstore.md).

## 9. Commits and reviews

- [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `chore:`, `docs:`,
  `test:`, `ci:`.
- Focus on the capability, not the implementation detail: `feat: sign in with Google`, not
  `feat: add id_token parser`.
- No AI attribution anywhere: no “Generated with …”, no `Co-Authored-By` for a model, no tool mention
  in a commit, PR title, PR body, issue or code comment. The author is the human running the tool.
- Keep PR descriptions short: what it is for and, when not obvious, why. No testing section, no
  scope section, no walkthrough of the diff.
- Address CodeRabbit findings across its three layers: inline review comments, issue-level
  conversation comments and the PR summary/nitpicks. Evaluate the finding; do not apply it blindly.
- Do not commit generated build output, `.env`, `local.properties` or a keystore.

## 10. Lint and formatting

`dart format` and `flutter analyze` must be clean in every commit. The formatter runs in the tall
style of the declared SDK (`>=3.9.0`); `base/zapar` reformats the upstream tree once, so the gate is
green from the first commit.

The analyze gate blocks errors and warnings. Infos are not fatal: upstream was never analyzed under
`flutter_lints`, so the tree carries a bounded set of inherited infos, declared as debt in
[`docs/zapar/features/00-base.md`](docs/zapar/features/00-base.md). New code must not add infos, and
the debt shrinks instead of growing. Fix the cause, not the warning: no `// ignore:` for a real
defect, no mute on an entire file, no widening a type to silence the analyzer. If a lint is genuinely
wrong, the rule change belongs in `analysis_options.yaml` in the layer that motivates it, with the
reason in the layer page.

Do not run formatters or analyzers over the whole repo from a host that lacks the toolchain. Use the
development container or CI, and report the gate that actually ran.
