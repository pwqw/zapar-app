---
description: The toolchain, container commands and skill policy an agent needs in this repo.
---

# Agent environment

The machine that runs an agent is not a build host. This page records what actually executes where
and which references are authoritative. It complements [`local-development.md`](local-development.md)
and [`testing.md`](testing.md).

## 1. Toolchain

There is no Flutter SDK on the host, and the host Dart and Node are not the pinned versions. Flutter
work runs in the running `koel-dev` container:

```bash
export DOCKER_HOST=tcp://dev-proxy:2375
docker exec koel-dev flutter analyze
```

`dev-proxy` is the write plane: it accepts `exec`, `start`, `stop` and `build` on the whitelisted
containers. `socket-proxy` is read-only (`ps`, `logs`, `stats`, `inspect`) and rejects `exec` with
`403`. `make` builds a fresh `koel-dev` image; the already-running container is what a one-off command
uses, so do not rebuild to run a single test.

## 2. Localization trap

Run `flutter gen-l10n` after `flutter pub get` and before `analyze`, `test` or `build`. CI generates
the bindings and the **Makefile does not**, so a local run without `gen-l10n` fails on missing
`lib/l10n/generated/` symbols. That directory is analyzer-excluded and never committed.

## 3. Guard parity

`make guards` runs three guards plus `node --test scripts/guards/*.test.mjs`. CI runs
`npm run guard:all`, which includes five guards and the `scripts/ci` tests. Always verify with
`npm run guard:all`; a green `make guards` does not prove the layer ledger or the workflow guard.

The container ships Node 18 while `package.json` declares `engines: >=20`. When a guard behaves
differently there, run it with the host Node 22.

## 4. Document precedence

[`AGENTS.md`](../../AGENTS.md) wins over `CLAUDE.md`. `CLAUDE.md` is upstream residue; its advice to
avoid running tests on every edit is superseded, because every layer ships with green gates. Read the
layer rules in [`features/00-base.md`](features/00-base.md) and the layer model in
[`workflow.md`](workflow.md) before changing a layer.

## 5. Skills

`.agents/skills/` holds four generic Dart and Flutter references kept because they are compatible
with this tree: `dart-use-pattern-matching`, `flutter-add-widget-test`,
`flutter-build-responsive-layout` and `flutter-implement-json-serialization`. They are advisory and
never override `AGENTS.md` or `docs/zapar/`.

Seventeen vendor skills were removed because they prescribed `freezed`, `go_router`, direct `http`,
`--fatal-infos`, local Android builds, FFI, CLI or coverage tooling, or `synthetic-package`
localization, all of which contradict this tree. A skill is not a source of project policy; when one
conflicts with `AGENTS.md`, the skill is wrong.

## 6. Layers

The stack is `base/zapar` plus one commit per layer. Layer 12 `feat/serverless-playback` is built. The
planned layer 13 `feat/trust-safety` is declared in the backlog but not built: it has no
`features/13-trust-safety.md` and no anchor commit yet. A change enters the layer that owns it; a fix
rewrites that layer instead of adding a commit.

## 7. Platform

Android is the product. The web build is a development stub and makes no product promise. There is no
App Store pipeline: iOS keeps the identity and builds, but the release path is Play only. See
[`release-playstore.md`](release-playstore.md).
