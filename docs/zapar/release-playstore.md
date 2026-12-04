---
description: Zapar Player's Play release contract - frozen identity, monotonic versionCode, zapar_v2.2.10-Y tags, secrets, internal track, manual promotion and rollback.
---

# Release on Google Play

A release is a tag `zapar_v2.2.10-Y` on `main`. The agent creates and pushes the tag when the gates
are green; `release.yml` filters it, runs the gates, builds, uploads to the **internal** track and
creates a GitHub Release. Promotion to production is manual.
The agent creates and pushes the release tag when the remote is reachable; if credentials are
unavailable, it leaves the validated tag local and reports the block.

## 1. Identity

| Item | Value |
|---|---|
| Play package | `ar.zap.app` (frozen) |
| Android namespace | `ar.zap.app` |
| iOS bundle id | `ar.zap.app` |
| Host | `https://zap.ar` |
| versionName | `2.2.10` |
| versionCode base | `2020600001` |

`com.zapar.app` is a different published app; `dev.koel.player` does not exist. A package change is a
new listing and a loss of installations, so the identity is not a per-release decision.

## 2. `release/version.json`

```json
{
  "versionName": "2.2.10",
  "versionCodeBase": 2020600001,
  "ready": false
}
```

- `versionName` is the SemVer name displayed by Play. It stays `2.2.10` for this release line.
- `versionCodeBase` is the first versionCode of the line. The closing layer raises it only when a new
  release line starts above the previous maximum.
- `ready` is `false` while the releaseable scope is open. The layer that closes the scope sets it to
  `true`; there is no separate release commit.

The tag never carries a versionCode of its own. The workflow computes it from the file and the tag's
`Y`.

## 3. Tags

| Rule | Detail |
|---|---|
| Format | `zapar_v2.2.10-Y`, `Y` an integer starting at `1`. |
| Version name | `2.2.10` equals `release/version.json.versionName`. |
| Ready | `release/version.json.ready` is `true`; a dispatch dry run may pass `ALLOW_UNREADY=1`. |
| Version code | `versionCodeBase + (Y - 1)`, an integer in `[1, 2100000000]`. |
| Type, origin and order | Not checked. The agent still creates an annotated tag on `main` and increments `Y`; the workflow does not inspect the tag object, ancestry, the remote or the sequence. |
| Immutability | A published tag never moves and is never deleted. |
| New tag only | Moving or deleting a tag does not release. |

The `validate` job applies only this filter. It does not check the tag object, the ancestry of the
tagged commit, the remote tag list or the `-Y` sequence; those are review practices, not gates.

Examples for the initial base:

| Tag | versionCode |
|---|---|
| `zapar_v2.2.10-1` | `2020600001` |
| `zapar_v2.2.10-2` | `2020600002` |
| `zapar_v2.2.10-3` | `2020600003` |

A rebuild is a new `-Y`, not a new commit forced onto the old tag. If a later release adds layers, the
closing layer raises `versionCodeBase` above the highest code used; the first tag of that release uses
the new base.

## 4. The release workflow

```text
tag zapar_v2.2.10-Y
   |
   v
validate: pattern, versionName, ready, versionCode, ceiling
   |  ABORT: invalid tag; no build, no Play
   v
gates: format, analyze, tests, web build, guards
   |  ABORT: any red gate
   v
build: signed AAB + universal APK, same versionCode
   |
   v
Play: track internal, status completed
   |
   v
GitHub Release: APK + AAB attached
   |
   v
human validates internal and promotes to production
```

`release.yml` also accepts a manual dispatch. A dispatch is always a dry run: it filters and builds
without uploading to Play or creating the GitHub Release. It is the way to prove the contract before
the first tag is cut. Publishing is only possible from a `zapar_v*` tag push.

## 5. Secrets

| Secret | Environment | Purpose |
|---|---|---|
| `KEYSTORE_BASE64` | `PlayStore` | Base64 of the signing keystore. |
| `KEYSTORE_PASSWORD` | `PlayStore` | Keystore password. |
| `KEY_ALIAS` | `PlayStore` | Signing key alias. |
| `KEY_PASSWORD` | `PlayStore` | Key password. |
| `GOOGLE_PLAY_SERVICE_ACCOUNT` | `PlayStore` | Play Developer API service account JSON. |
| `GOOGLE_SERVER_CLIENT_ID` | `PlayStore` | OAuth server client id used by Google Sign-In. |
| `KOEL_HOST` | `PlayStore` | Backend host for the build, normally `https://zap.ar`. |
| `KOEL_EMAIL`, `KOEL_PASSWORD` | `Test` | Test credentials used by the CI journeys only. |

Release secrets live in the `PlayStore` environment, not at repository level. A job that reads them
must declare `environment: PlayStore`; without it GitHub resolves every secret to an empty string and
the build fails at its first guard. The screenshot secrets live in the `Test` environment instead.

`PACKAGE_NAME` and `APP_LABEL` are not secrets: the package is constant and the label comes from
branding. The keystore, its passwords and the service account are never written to the repo, a commit
or the session log.

## 6. Signing and artifacts

- The AAB and the universal APK are signed with the same keystore and share the same versionCode.
  The old `versionCode * 10 + ABI` multiplication is gone.
- The AAB is the Play artifact. The APK exists for the GitHub Release and for manual re-upload.
- Both artifacts are attached to the release under the tag name (`<tag>.aab` and `<tag>.apk`), so a
  Play outage does not destroy the build.
- The APK versionCode and versionName must equal the workflow's computed values. They come from the
  AGP APK metadata (`build/app/outputs/apk/release/output-metadata.json`) and fall back to `aapt2`
  when that file is absent. AGP writes no such metadata for a bundle, so the AAB is verified from its
  own manifest: `base/manifest/AndroidManifest.xml`, `BundleConfig.pb` and the versionName must be
  present. A mismatch aborts.

## 7. Promotion and rollback

- The CI uploads to `internal` with `status: completed`. It never promotes to production.
- The human installs the internal build, checks login, consent, playback and downloads, then promotes
  manually in Play Console.
- Code rollback is a previous build promotion; a versionCode is never lowered. Play rejects a
  downgrade.
- A failure before Play is fixed and released as the next `-Y`.
- A failure after internal is handled by promoting the previous build or shipping a higher code; the
  tag is not deleted.
- If a release depends on a new backend item, the `web` tag is deployed before the app tag. The app
  does not assume an undeployed backend.

## 8. What the agent does and does not do

| Action | Agent | Human |
|---|---|---|
| Update `release/version.json` in the closing layer | Yes | — |
| Run `release.yml` in a dry run | Yes | — |
| Validate the tag command and the computed versionCode | Yes | — |
| Create and push `zapar_v2.2.10-Y` | Yes, when the gates are green and the remote is reachable; otherwise leave the validated tag local and report the block | — |
| Promote internal to production | No | Yes |
| Hold keystore and Play credentials | No | Yes |
| Create/push a `web` tag or deploy `web` | No | Yes |

## 9. Related pages

- [`testing.md`](testing.md): the gates the tag runs.
- [`workflow.md`](workflow.md): where the closing layer sits in the stack.
- [`delivery.md`](delivery.md): which layers belong to release 1 and release 2.
- [`decisions.md`](decisions.md): the versionCode and tag decisions.
