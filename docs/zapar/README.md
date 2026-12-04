---
description: Product overview and index of the Zapar app documentation - the 13-commit stack, the twelve app layers, the backend runbook and the archive.
---

# Zapar app documentation

Zapar Player is the Android-first Flutter client for the Zapar platform. It is a fork of
`koel/player`, published as `ar.zap.app`, and it talks to the backend in `../web` at
`https://zap.ar`. This folder is the operational documentation for the app: the stack, the delivery
backlog of both repos, the backend runbook, the API contract, testing, release and the archive.

## The stack

`main` is a linear stack over `upstream/master` (`f617f2f3`), not a merge trunk:

```text
upstream/master f617f2f3
       |
       +--  0   base/zapar               identity, platform seams, web dev, CI, guards, docs
       +--  1   feat/logging             LogService and log screen
       +--  2   feat/branding            name, palette, icons, splash, PWA, notification channel
       +--  3   feat/legal-consent       terms/privacy acceptance and mutation gate
       +--  4   feat/anonymous-sessions  account-less listening, read-only
       +--  5   feat/google-sso          Android Google Sign-In with consent
       +--  6   feat/roles-visibility    roles, privacy, verification, downloads, no Plus surface
       +--  7   feat/my-songs            own songs for artists and managers
       +--  8   feat/welcome-message     configurable login greeting
       +--  9   feat/radio-direct        radio from the station host
       +-- 10   feat/i18n-coverage       complete ES/EN
       +-- 11   feat/screenshots         CI visual journeys
       +-- 12   feat/serverless-playback raw playback, ICY relay, cleartext radio
       +-- 13   feat/trust-safety        reports, explicit label, moderation state (backlog)
       |
      main   <- tip of the stack: the product tree
```

Each commit is one layer and each tip is a local review anchor. The review diff is the layer's whole
delta: `git diff <anchor>~1..<anchor>`. Anchors are not published; `origin` receives `main` and the
release tags.

Releases are tags `zapar_v2.2.10-Y`, cut from `main` by the agent when the gates are green (if the
remote is unreachable, the validated tag stays local and the block is reported). Play
promotion is human. Layer 11 closes release 1; the planned layer 13 is release 2 and needs the
trust-and-safety backend, so it is backlog and has no anchor yet. `versionName` stays `2.2.10`;
rebuilds increment `Y`.

## Pages

| Page | What it covers |
|---|---|
| [`features/00-base.md`](features/00-base.md) | The base layer: identity, platform, web dev, CI/CD, guards, docs and the seams it declares. |
| [`features/01-logging.md`](features/01-logging.md) | The diagnostic log: redaction, API and audio hooks, log screen and five-tap entry. |
| [`features/02-branding.md`](features/02-branding.md) | The Zapar name, palette, launcher/splash assets, PWA identity and branding provider. |
| [`features/03-legal-consent.md`](features/03-legal-consent.md) | Terms/privacy acceptance, legal links from the API and the 403 mutation gate. |
| [`features/04-anonymous-sessions.md`](features/04-anonymous-sessions.md) | Account-less listening, the consent dialog, global session expiry and the read-only restrictions. |
| [`features/05-google-sso.md`](features/05-google-sso.md) | Android Google Sign-In, the public token exchange, first-time consent and the 2FA branch. |
| [`features/06-roles-visibility.md`](features/06-roles-visibility.md) | Role abilities, per-resource permissions, song visibility, verified badge and download gating. |
| [`features/07-my-songs.md`](features/07-my-songs.md) | The my-songs entry, cursor list, summary header, queue actions and empty/error/denied states. |
| [`features/08-welcome-message.md`](features/08-welcome-message.md) | The server-owned login greeting: fetch, variables, safe links and per-process cache. |
| [`features/09-radio-direct.md`](features/09-radio-direct.md) | Direct radio playback, now-playing polling, publishing permissions and the public label. |
| [`features/10-i18n-coverage.md`](features/10-i18n-coverage.md) | Complete ES/EN strings, the language selector, locale-aware dates and numbers, and the English fallback. |
| [`features/11-screenshots.md`](features/11-screenshots.md) | The CI-only `flutter drive` journeys, the three-form-factor matrix, the defines and the PNG artifacts. |
| [`features/12-serverless-playback.md`](features/12-serverless-playback.md) | Raw playback, the loopback ICY relay, the Android network security config and the transcode-flag removal. |
| [`workflow.md`](workflow.md) | Layer model, anchors, where a change enters, rebuild, upstream sync and release. |
| [`delivery.md`](delivery.md) | The ordered backlog of the app layers and the backend items C1–C7, with dependencies and gates. |
| [`cross-repo.md`](cross-repo.md) | How to work in `../web`: access, rules, backups, gates, push and return. |
| [`backend-gaps.md`](backend-gaps.md) | The backend runbook: C1–C7, exact contracts, tests, gates and human doors. |
| [`feature-modules.md`](feature-modules.md) | Flutter layer layout, the declared seams and the delta rule. |
| [`mapping.md`](mapping.md) | Which layer owns which area, and where upstream conflicts fall. |
| [`testing.md`](testing.md) | Gates, mocks, the CI-only screenshot matrix and what does not run locally. |
| [`local-development.md`](local-development.md) | The Docker web flow, commands, limits and the optional host toolchain. |
| [`agent-environment.md`](agent-environment.md) | The container toolchain, the `gen-l10n` trap, guard parity, document precedence and the skill policy. |
| [`release-playstore.md`](release-playstore.md) | Identity, versionCode, tags, secrets, internal track, promotion and rollback. |
| [`upstream-sync.md`](upstream-sync.md) | Rebase with `--update-refs`, expected conflicts and dependency bumps. |
| [`decisions.md`](decisions.md) | Accepted decisions, including the age debt and trust-and-safety scope. |
| [`api-contract.md`](api-contract.md) | Endpoints, fields and `/api/data` flags as of the recorded `web main` SHA. |
| [`archive.md`](archive.md) | Archive tags, branches and the bundle of the pre-rebuild line. |
| [`layers.json`](layers.json) | Generated ledger of layer 0: paths and conflict surface. |
| [`layers.upstream.json`](layers.upstream.json) | Declared seams and state of layer 0. |

## What the app does

- **Identity.** One app, `ar.zap.app`, with Zapar branding and `https://zap.ar` as the default host.
- **Access.** Terms and privacy only; there is no age document in the current contract. Anonymous
  listening is opt-in and limited. Google Sign-In is Android-only and requires backend item C1.
- **Respect for the server.** Roles, visibility, downloads and moderation come from the API. The app
  never derives a permission the backend did not grant.
- **No commercial surface.** Plus upsells are hidden; `ui.plus_*` flags are read but not sold.
- **A greeting from the server.** Login shows the installation welcome message with safe external
  links; an empty or failed fetch leaves the form untouched.
- **Bilingual.** Spanish and English are complete and selectable; dates and counts follow the active
  language and any other language falls back to English.
- **A layer per capability.** Branding, consent, anonymous sessions, SSO, roles, my songs, welcome,
  radio, i18n, screenshots and serverless playback each have an owning anchor. Trust and safety is
  planned as layer 13 and has no anchor yet.
- **Screenshots in CI.** A `flutter drive` journey signs in and captures login, home, library, radio,
  player and consent on `phone`, `tablet7` and `tablet10`; the PNGs are workflow artifacts and the
  host never runs an emulator. See [`features/11-screenshots.md`](features/11-screenshots.md).

The backend contract is not frozen at the SHA recorded in [`api-contract.md`](api-contract.md); reread
`web main` before implementing a layer that consumes it.
