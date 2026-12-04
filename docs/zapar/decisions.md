---
description: Short architecture decision records for the Zapar app - upstream base, linear stack, single-execution cross-repo work, frozen identity, versionCode, age debt, trust-and-safety scope and the host toolchain.
---

# Decisions (short ADRs)

Each entry records a decision and its consequence. A superseded entry stays for history and names
what replaced it. The date is the decision date unless the entry says otherwise.

```text
ADR  decision
---  ---------------------------------------------------------------
 1   upstream/master f617f2f3, Flutter 3.41.6, targetSdk 36
 2   main is a linear 13-commit stack; dev-web is archived
 3   one execution from app; web editable for declared items
 4   ar.zap.app is frozen
 5   versionCodeBase 2020600001; tags zapar_v2.2.10-Y
 6   web dev lives in main, dev-only
 7   Android-first; iOS compiles, no App Store pipeline
 8   Play internal from CI; production promotion is manual
 9   age 13+ is discarded; two consent documents only
10   trust and safety is release 2
11   no host toolchain; gates in CI or the dev container
12   no server logic and no code copying into the app
13   app tag is agent-owned; web tags/deploy and Play promotion are human
14   docs live in the app tree
15   tall-style format and a warnings-fatal, infos-tolerant analyze gate
```

## ADR 1 — Base is upstream, not the old fork line

**Context.** `origin/dev-web` (`d151cbbf`) is 82 commits ahead and 34 behind upstream, on Flutter
3.29.3. `master` is an old mirror. `patches` holds the retired patch series. None of them is a safe
base for a Play release.

**Decision.** `main` starts at `upstream/master` `f617f2f3e9478ec0a90a00adbfe420565386c440`
(2026-08-22), with Flutter 3.41.6 and `targetSdk` 36. The old lines remain archive branches.

**Consequences.** The app gets upstream's recent playback, downloads, favorites, 2FA, quick actions and
action sheets for free. The old branding, i18n and SSO work is not inherited; it is reimplemented as
layers. The archive and bundle are in [`archive.md`](archive.md).

## ADR 2 — `main` is a linear stack; `dev-web` is archived

**Context.** The fork accumulated a patch series and a long-lived `dev-web` branch. A patch stack
cannot be reviewed as a product and conflicts with every upstream move.

**Decision.** `main` is `base/zapar` plus twelve `feat/*` commits, 13 in total over `upstream/master`.
One layer is one commit, each tip is a local anchor, and a change enters its owning layer. Upstream is
absorbed with `git rebase --update-refs`, never with a merge.

**Consequences.** The review unit is `git diff <anchor>~1..<anchor>`. Anchors are local. A fix rewrites
its layer and replays the later ones. `dev-web`, `patches` and `feat/google-sso-app-android` are not
bases and are never merged. See [`workflow.md`](workflow.md).

## ADR 3 — One execution from `app`; `web` is editable for declared items

**Context.** The earlier plan split the rebuild between a separate app session and a backend session.
That produced duplicated context and a local patch series for the app.

**Decision.** One session runs from `/proyectos/zapar/app`, and one agent executes. `../web` is
readable always and editable for an item in [`backend-gaps.md`](backend-gaps.md) or a new need
documented there first. The session never moves to `web`; `web/AGENTS.md` governs inside it.

**Consequences.** A backend item is implemented, gated and pushed before the app layer consumes it.
The contract is recorded in `api-contract.md` with the new SHA. Tags and deploys of `web` remain human
actions. No second work session and no transfer document exist.

## ADR 4 — `ar.zap.app` is frozen

**Context.** `ar.zap.app` is the package already published on Play. `com.zapar.app` is a different
app; `dev.koel.player` does not exist; `phanan.koel.app` is upstream Koel.

**Decision.** `applicationId`, `namespace` and the iOS bundle id are `ar.zap.app` in every
configuration. The display name comes from branding.

**Consequences.** Changing the package would create a new listing and lose installations. The
`package-identity-guard` fails any other id. The old `ANDROID_APPLICATION_ID` override and the
secret-based package are gone.

## ADR 5 — Explicit monotonic versionCode, `zapar_v2.2.10-Y` tags

**Context.** The old formula (`semantic * 10000 + run`, then `* 10 + ABI`) produced about
`2,020,500,600`; a rebuilt 2.2.5 would have produced a lower code that Play rejects, and the formula
does not survive 3.x.

**Decision.** `release/version.json` carries `versionName: 2.2.10`, `versionCodeBase: 2020600001` and
`ready`. The effective code is `versionCodeBase + (Y - 1)`. Tags are `zapar_v2.2.10-Y`; a rebuild
increments `Y`. The AAB and the universal APK share the code; the ABI multiplication is removed.

**Consequences.** Version codes never repeat or go down. The closing layer raises the base when a new
release line starts above the previous maximum. A published tag never moves. See
[`release-playstore.md`](release-playstore.md).

## ADR 6 — Web development lives in `main`, dev-only

**Context.** The old `dev-web` branch carried the web target. Keeping it as a product surface would
mean maintaining a second client and a second release path.

**Decision.** The web build is part of `base/zapar`: `web/` assets, PWA files, a Flutter 3.41.6
web-only Dockerfile, a `Makefile` and `lib/audio_handler_stub.dart`. It exists for development,
compilation and testing.

**Consequences.** The web build must stay green, but it is not a product target. The audio handler is
a no-op stub. No layer promises browser playback.

## ADR 7 — Android-first; iOS compiles but does not ship

**Context.** The product is distributed on Play. There is no macOS runner or App Store pipeline, and
the old iOS identity is Koel's.

**Decision.** Android is the release target. iOS keeps the `ar.zap.app` bundle id and compiles in CI
where a macOS runner exists; it is branded but not delivered to the App Store.

**Consequences.** No App Store review, signing or metadata are in scope. An iOS-only bug does not
block a Play release unless it breaks compilation.

## ADR 8 — CI uploads to internal; promotion is manual

**Context.** Automatic production promotion would make every tag irreversible in front of users.

**Decision.** `release.yml` uploads to the `internal` track with `status: completed` and creates a
GitHub Release with the AAB and APK. A human validates and promotes to production.

**Consequences.** A bad build stops at internal. Rollback is a previous build promotion or a higher
code, never a downgrade. The CI needs Play credentials but never a promotion decision.

## ADR 9 — Age 13+ is discarded; no age verification

**Date:** 2026-12-03.

**Context.** The backend deliberately removed `age_verified` on 2026-12-01. The current consent
contract has two documents, terms and privacy. The old app requirement asked for a third, age
document, which would require rewriting the `feat/consent` layer in `web` and replaying the stack.

**Decision.** **C2 is discarded**, not deferred. There is no age verification, no `age_verified`
field, no `web` rewrite and no age gate. The app uses only `{terms, privacy}` in consent, invitations
and anonymous sessions. C1 carries no age field.

**Consequences.** Layer 3, layer 4 and C1 have two documents and no age field. Reopening the question
requires a new product and legal decision with its own `web` rewrite, bundle, replay and human
authorization; it is not an in-flight C2 and no layer waits for it. The debt is recorded here so a
later change does not reintroduce age by inertia. See [`backend-gaps.md`](backend-gaps.md) §C2.

## ADR 10 — Trust and safety is release 2

**Date:** 2026-12-03.

**Context.** Reports, explicit content and moderation have no backend API in `web main`. Implementing
them in the app would mean inventing endpoints and dead UI. The release-1 scope is already the eleven
product layers through layer 11.

**Decision.** C3 (reports), C4 (explicit) and C5 (moderation), and the planned app layer 13
(`feat/trust-safety`), are **release 2 / post-release**. Release 1 closes at layer 11.

**Consequences.** Release 1 has no report button, no explicit label and no moderation state. Layer 13
is written only after C3–C5 are merged and, for the release, deployed. Layer 13 has no anchor yet and
waits for its backend; it never blocks layer 11, layer 12 or the release 1 tag, and it does not fake the
capability.

## ADR 11 — No host toolchain; gates in CI or the development container

**Context.** The host has no Flutter, Dart, Node or Android SDK. Android and screenshots were already
CI-only. Pretending a local gate ran would be a false verification.

**Decision.** Local gates run in the Flutter 3.41.6 web-only container. CI runs the same gates, the
Android build and the screenshot matrix. A missing container is a reported block, not a reason to
substitute static reading. Host Flutter is optional and stays at 3.41.6.

**Consequences.** Every completion claim names the environment that ran the gate. Android remains
CI-only in every setup. See [`local-development.md`](local-development.md) and
[`testing.md`](testing.md).

## ADR 12 — No server logic and no code copying in the app

**Context.** The old branch mixed server-derived behavior and app code, and the SSO branch was based
on `v9.1.1`.

**Decision.** ACL, roles, consent state, moderation, branding settings, share metadata and seeders stay
in `web`. The app consumes the API. No code is copied from `dev-web`, `patches` or
`feat/google-sso-app-android`; those branches are behavior references only.

**Consequences.** A missing capability is a backend item, not a Dart workaround. The app never derives
a permission the API did not grant, and it never publishes content on its own authority.

## ADR 13 — The agent cuts the app tag; `web` deploys and Play promotion are human

**Context.** The app tag is the normal end of a green gate run. A `web` deploy and a Play promotion are
irreversible and carry credentials the agent should not hold.

**Decision.** When the gates are green and the remote is reachable, the agent creates and pushes the
`zapar_v2.2.10-Y` tag. If credentials are unavailable, it leaves the validated tag local and
reports the block; it never pretends the push happened. The human creates `web` tags, deploys `web` and
promotes in Play. The agent may run `release.yml` in `dry_run`.

**Consequences.** The agent reports the tag it created (or left local) and the expected versionCode.
The human confirms the `web` deploy before an app release that needs it and performs the Play
promotion. No secret enters the session.

## ADR 14 — Documentation lives in the app tree

**Context.** An external plan or a transfer document goes stale the moment the code moves.

**Decision.** `docs/zapar/` is the operational source, committed in `base/zapar`; each later layer adds
its page. `AGENTS.md` at the repo root covers the rules that are not layer-specific. The workspace
`/proyectos/zapar/AGENTS.md` points here and does not duplicate the layer detail.

**Consequences.** A layer page and its code are one commit, so a page never describes code the layer
lacks. A change that makes a doc wrong is fixed in the same layer. The plan that motivated the rebuild
is a historical record, not the live runbook; [`delivery.md`](delivery.md) and
[`backend-gaps.md`](backend-gaps.md) are the live backlog.

## ADR 15 — Tall-style formatting and a warnings-fatal analyze gate

**Context.** `base/zapar` raised the Dart SDK floor to `>=3.9.0`, so `pub get` sets language version
3.9 and `dart format` switched to the tall style; the upstream tree was still in the legacy style and
241 of 326 tracked files failed the format gate. At the same time, `flutter_lints` surfaced ~250 infos
in code inherited from upstream, which never ran the analyzer.

**Decision.** `base/zapar` reformats every tracked Dart file in tall style once. `flutter analyze`
runs with `--no-fatal-infos` in `pipeline.yml` and `release.yml`: errors and warnings are fatal, infos
are declared debt that new code must not grow.

**Consequences.** The format gate is meaningful from the first commit, and the analyze gate stops
blocking on inherited style advice without hiding real defects. Every upstream sync reformats the
touched files again, so the format gate is re-run during the replay. See
[`features/00-base.md`](features/00-base.md) and [`upstream-sync.md`](upstream-sync.md).
