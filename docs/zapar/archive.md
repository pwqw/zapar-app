---
description: The archived pre-rebuild app line - tags and SHAs, the external bundle, the archive branches and how to inspect them without inheriting them.
---

# Archive of the pre-rebuild line

The rebuild starts from `upstream/master`. The previous app line — `dev-web`, the retired patch
series and the old mobile SSO branch — is preserved as tags, branches and an external bundle. It is
reference material, not a base.

## 1. Archive tags

| Tag | Commit | What it preserves |
|---|---|---|
| `archive/zapar-app-dev-web-2026-12-03` | `d151cbbf86ce2f769dc0a5d60a31b6be84dcbad9` | The tip of `dev-web` (2026-07-02), the last product line before the rebuild. |
| `archive/zapar-app-google-sso-2026-04-13` | `a7d0a7b6f681f56a16777a6bd43b555f1da4556d` | The local `feat/google-sso-app-android` tip, based on `v9.1.1`. |
| `archive/zapar-app-patches-2026-12-03` | `772fd56fa5906fe53bbede33c6174d60594b613d` | The retired patch documentation and series. |

The tags are annotated and immutable. They are not release tags and do not deploy anything.

## 2. Bundle and refs

The line is also preserved outside git, in the workspace:

```text
/proyectos/zapar/rehearsal/zapar-app-pre-rebuild-2026-12-03.bundle
/proyectos/zapar/rehearsal/zapar-app-pre-rebuild-2026-12-03-refs.txt
```

`refs.txt` records every branch, remote ref and tag as it stood before the rebuild. The bundle is
`--all`, so it contains the archive branches and the tags. Verify it before relying on it:

```bash
git bundle verify /proyectos/zapar/rehearsal/zapar-app-pre-rebuild-2026-12-03.bundle
```

To inspect the old line in a scratch clone, without touching this repository:

```bash
git clone /proyectos/zapar/rehearsal/zapar-app-pre-rebuild-2026-12-03.bundle /tmp/zapar-app-archive
git -C /tmp/zapar-app-archive branch -a
git -C /tmp/zapar-app-archive log --oneline dev-web -5
```

## 3. Archive branches

These branches remain in the repository and on `origin`:

| Branch | Commit | Status |
|---|---|---|
| `dev-web` | `d151cbbf` | Archive. Not a base, not merged, not used in a worktree. |
| `patches` | `772fd56f` | Archive. The patch series is retired; `main` does not inherit it. |
| `feat/google-sso-app-android` | `a7d0a7b6` local, `3c59203a0` on `origin` | Archive. Reference behavior only, no code copied. |

`main` is `upstream/master` plus `base/zapar` and the twelve product layers. It does not inherit the
`patches` branch, the `dev-web` tree or the old SSO implementation. A file that exists only on an
archive branch has no owner in the current stack.

## 4. Inspecting the old line

Use the archive to answer a behavioral question, never to copy a file into `main`:

```bash
# What did dev-web look like at the archive point?
git show archive/zapar-app-dev-web-2026-12-03:lib/constants/strings.dart

# What was the old Google flow?
git log --oneline archive/zapar-app-google-sso-2026-04-13 -10
git grep -n "me/google" archive/zapar-app-google-sso-2026-04-13 -- '*.dart'

# What did the retired patch series document?
git show archive/zapar-app-patches-2026-12-03:patches/README.md
```

Treat the archive as historical evidence. If a behavior is still needed, write the need in the owning
layer page and implement it against the current contract; do not cherry-pick the old commit.

## 5. Old tags

The pre-rebuild tags `v43`, `v50`, `v55`, `v58`, `v60`, `v65`, `v66`, `v70`, `v72`, `v73`, `v74` and
`v75` remain. `v75` is `d151cbbf`. `v43` and `v50` were missing on `origin` and were pushed during the
archive step. They are historical build tags, not `zapar_v2.2.10-Y` release tags, and they never
trigger the current release workflow.

## 6. Rules

- Do not use an archive branch as a base, a target, a tag source or a worktree.
- Do not merge `dev-web`, `patches` or `feat/google-sso-app-android` into `main`.
- Do not delete or move an archive tag; it is the history of the old line.
- Do not copy code from the archive without a declared need in the current layer page.
- Do not reuse an old build tag as a release. Releases are `zapar_v2.2.10-Y` only.

## 7. Related pages

- [`mapping.md`](mapping.md) §5: generations and archive ownership.
- [`decisions.md`](decisions.md) ADR 1 and ADR 2: why the rebuild starts upstream.
- [`workflow.md`](workflow.md): the live stack.
