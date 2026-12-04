---
description: The ordered delivery backlog of the Zapar app and backend - the app layers, backend items C1-C7, dependencies, gates and current status.
---

# Delivery backlog

This is the single ordered backlog for both repos. It says what this agent does, in which repo, and
which gate closes it. The app stack is a prerequisite chain: a layer starts only when the layers below
it are merged and its backend item (if any) is available.

## 1. Status

Status as of 2026-12-04, in this checkout (`main` = the serverless-playback layer, anchored at
`feat/serverless-playback`):

| Item | Repo | Status |
|---|---|---|
| Phase 0 archive | `app` | Done: three archive tags, the bundle and the refs list exist. |
| `base/zapar` (layer 0) | `app` | Done: `chore: lay the zapar platform foundation` at `3ca081fc`. |
| Layer 1 `feat/logging` | `app` | Done: `LogService`, redaction, API/audio hooks and the log screen. |
| Layer 2 `feat/branding` | `app` | Done: Zapar name, palette, icons, splash, PWA and the branding provider. |
| Layer 3 `feat/legal-consent` | `app` | Done: consent provider, blocking screen, boot gate and 403 mutation gate. |
| Layer 4 `feat/anonymous-sessions` | `app` | Done: anonymous provider path, session expiry handler and read-only restrictions. |
| Layer 5 `feat/google-sso` | `app` | Done: Android Google Sign-In, public token exchange, first-time consent and 2FA branch. |
| Layer 6 `feat/roles-visibility` | `app` | Done: role abilities, resource permissions, song visibility, verified badge and download gating. |
| Layer 7 `feat/my-songs` | `app` | Done: my-songs entry, cursor list, summary header, queue and empty/error/denied states. |
| Layer 8 `feat/welcome-message` | `app` | Done: login greeting, variables, safe links and per-process cache. |
| Layer 9 `feat/radio-direct` | `app` | Done: direct stream URL, now-playing polling and publish permissions. |
| Layer 10 `feat/i18n-coverage` | `app` | Done: complete ES/EN, locale provider, language selector, regional dates and English fallback. |
| Layer 11 `feat/screenshots` | `app` | Done: CI-only screenshot journeys, driver, stable keys and `ready: true`. |
| Layer 12 `feat/serverless-playback` | `app` | Done: raw playback and downloads, ICY relay, Android network security config and no transcode flag. |
| Layer 13 `feat/trust-safety` | `app` | Pending; backlog, release 2. |
| Release 1 `zapar_v2.2.10-1` | `app` | Ready to tag: `release/version.json` has `ready: true`; the agent creates the tag when the remote is reachable. |
| C1 Google mobile SSO | `web` | Done: `POST /api/me/google` and `/consent` in `web main` @ `88e0cf300`. |
| C2 Age 13+ | `web` | **Discarded.** No age verification, no `web` rewrite; the app uses `{terms, privacy}` only. |
| C3 Reports | `web` | Release 2 / post-release. |
| C4 Explicit content | `web` | Release 2 / post-release. |
| C5 Moderation | `web` | Release 2 / post-release. |
| C6 Legal/account | `web` | Optional, web-only; does not block the app. |
| C7 Raw playback, public http radio | `web` | After release 1; closes the server path for layer 12. |

Release 1 closes at layer 11 and ships without trust and safety. Layer 12 consumes C7 and sits above
the layer 11 tip without moving the release 1 tag. Release 2 covers C3–C5 and the planned layer 13
after release 1; it never blocks release 1 or the layer 11 tag. C2 is discarded, not pending: there is
no age verification, no `web` rewrite, and the app carries two consent documents.

## 2. Execution order

| # | Step | Repo | Depends on | Gate of exit |
|---|---|---|---|---|
| 0 | Archive the old line | `app` | — | Tags, bundle and refs list exist; `dev-web` intact. |
| 1 | Base layer `base/zapar` | `app` | 0 | 1 commit over upstream; analyze, tests, web build and guards green; `release.yml` dry run; docs complete. |
| 2 | Layer 1 `feat/logging` | `app` | 1 | Layer gates; redaction tests pass. |
| 3 | Layer 2 `feat/branding` | `app` | 1 | Layer gates; no visible “Koel”; theme test. |
| 4 | Decision record: age 13+ | — | 3 | **Discarded:** no age verification, no C2, no `web` rewrite. |
| 5 | Layer 3 `feat/legal-consent` | `app` | 3 | Layer gates; 403 gate and accept tests. |
| 6 | Layer 4 `feat/anonymous-sessions` | `app` | 5 | Layer gates; expiry and restriction tests. |
| 7 | C1 Google mobile SSO | `web` | — | C1 merged in `web main`; contract in `api-contract.md`. |
| 8 | Layer 5 `feat/google-sso` | `app` | 7 | Layer gates against the merged C1 contract. |
| 9 | Layers 8–11 | `app` | 8 | Each layer's gates; stack complete through 11. |
| 10 | Release 1 `zapar_v2.2.10-1` | `app` | 9 | Agent tag when gates are green (or local validated tag and reported block); Play internal and GitHub Release green. |
| 11 | C7 + layer 12 `feat/serverless-playback` | `web` + `app` | 10 | Raw playback and public `http` radio merged in `web main`; layer gates; no transcode segment in the app. |
| 12 | C3–C5 + layer 13 | `web` + `app` | 11 | Release 2 after release 1; never blocks layer 11, layer 12 or release 1. |
| 13 | C6 (optional) | `web` | — | Web-only; planned in `web`, never blocks the app. |

If C1 blocks, the stack stops at layer 4. Do not write layer 5 with an invented endpoint and do not
skip ahead to layer 6. If C1 is merged but the `web` tag that deploys it is not in production, layer 5
stays out of the release; the human decides the deployment.

## 3. App layers

| # | Anchor | Need | Requires | Backend | Status |
|---|---|---|---|---|---|
| 0 | `base/zapar` | Identity, platform seams, web dev, CI, guards and docs | — | None | Done |
| 1 | `feat/logging` | Capture API/audio errors and diagnose in the app | Base | None | Done |
| 2 | `feat/branding` | Complete Zapar identity on every surface | Base | Branding endpoint | Done |
| 3 | `feat/legal-consent` | Accept terms/privacy and block mutations until accepted | Base, l10n seam | Consent endpoints | Done |
| 4 | `feat/anonymous-sessions` | Listen without an account, with limits | 3 | Anonymous endpoint | Done |
| 5 | `feat/google-sso` | Google Sign-In on Android with consent | 3, C1 | **C1** | Done |
| 6 | `feat/roles-visibility` | Respect roles, privacy, verification and downloads | 3, 4 | Existing fields | Done |
| 7 | `feat/my-songs` | Artists and managers find their own songs | 6 | Existing endpoints | Done |
| 8 | `feat/welcome-message` | Configurable greeting on login | 2, 3 | Existing endpoint | Done |
| 9 | `feat/radio-direct` | Play radio directly from its host | Base | Existing fields | Done |
| 10 | `feat/i18n-coverage` | Full ES/EN coverage | 1–9 | None | Done |
| 11 | `feat/screenshots` | Repeatable visual verification in CI | 1–10 | None | Done |
| 12 | `feat/serverless-playback` | Play the stored file and http radio without a server proxy | 9, 11 | **C7** | Done |
| 13 | `feat/trust-safety` | Report, label explicit content, show moderation | 1–12, C3–C5 | **C3–C5** | Release 2 (backlog) |

### Layer gates

Every app layer closes with all of these, not a subset:

```bash
dart format --set-exit-if-changed .
flutter analyze --no-fatal-infos
flutter test
flutter build web --release
node --test scripts/guards/*.test.mjs
node scripts/guards/agentic-docs-guard.mjs
node scripts/guards/package-identity-guard.mjs
node scripts/guards/release-version-guard.mjs
node scripts/guards/android-network-guard.mjs
```

Plus, where the layer has one: the Android build and the screenshot workflow in CI. The layer page in
`docs/zapar/features/` declares the need, the API, the UX, the copy, the acceptance criteria and every
shared file it touches. `layers.json` and `layers.upstream.json` are updated in the same commit.

## 4. Backend items

| Item | Capability | `web` layer | Priority | Status |
|---|---|---|---|---|
| C1 | Google mobile SSO (`POST /api/me/google`, `/consent`) | New `feat/google-mobile-sso` at the tip | Critical for layer 5 | Done: `web main` @ `88e0cf300` |
| C2 | Age 13+ in consent | None: no `web` rewrite | Discarded | **Discarded** |
| C3 | Content reports | New layer at the tip | Release 2 | Deferred |
| C4 | Explicit content flag and filter | New layer at the tip | Release 2 | Deferred |
| C5 | Moderation status and queue | New layer at the tip | Release 2 | Deferred |
| C6 | Account deletion, contact, creator dashboard | New layer at the tip | Optional | Not planned |
| C7 | Raw playback and public `http` radio | New layer at the tip | Critical for layer 12 | In progress |

Each item is implemented completely — layer, page, tests, gates, push — before the app layer that
consumes it is written. The runbook is [`backend-gaps.md`](backend-gaps.md); the cross-repo procedure
is [`cross-repo.md`](cross-repo.md).

## 5. Release gates

| Release | Scope | Preconditions | Tag |
|---|---|---|---|
| 1 | Layers 0–11 | All layer gates; `release/version.json` with `versionName: 2.2.10`, `ready: true`, `versionCodeBase: 2020600001`; C1 deployed if layer 5 is included | `zapar_v2.2.10-1` |
| 2 | Layer 13 `feat/trust-safety` | Release 1 shipped; C3–C5 merged and deployed; layer 13 gates | Next `zapar_v2.2.10-Y` with a raised base |

The agent creates and pushes the app release tag when the gates are green and the remote is reachable;
if credentials are unavailable, it leaves the validated tag local and reports the block. The human
promotes in Play and owns `web` tags/deploys.

## 6. What is explicitly out of scope

- Age verification in any form. C2 is discarded; the app uses only terms and privacy.
- Trust and safety in release 1. C3–C5 and the planned layer 13 are release 2.
- Copying code from `dev-web`, the `patches` branch or `feat/google-sso-app-android`.
- Server logic in Dart: ACL, moderation, consent, branding settings and share metadata stay in `web`.
- A web product target. The web build is a development surface with a stub audio handler.
- iOS App Store delivery. iOS compiles and is branded, but there is no macOS CI.
