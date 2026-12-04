---
description: How the Zapar app stack is organized, reviewed, rebuilt, synced with upstream and released - one commit per layer, local anchors and no merges.
---

# Workflow: the 13-commit stack

`main` is a linear stack of 13 commits over `upstream/master`: layer 0 (`base/zapar`) plus twelve
product layers, through layer 12. Layer 13 `feat/trust-safety` is planned and has no commit, so it is
not part of those 13. Each tip is a local review anchor, a change enters its owning layer, and only a
validated tag releases.

## 1. The stack

| # | Anchor | What it delivers | Backend dependency |
|---|---|---|---|
| 0 | `base/zapar` | Identity, platform seams, web development build, CI/CD, guards and all docs. | None |
| 1 | `feat/logging` | `LogService`, redaction and the in-app log screen. | None |
| 2 | `feat/branding` | Zapar name, palette, icons, splash, notification channel, PWA. | Branding endpoint (exists) |
| 3 | `feat/legal-consent` | Terms/privacy acceptance and the mutation gate. | Consent endpoints (exist) |
| 4 | `feat/anonymous-sessions` | Account-less listening with restrictions and expiry. | Anonymous endpoint (exists) |
| 5 | `feat/google-sso` | Android Google Sign-In and consent for new accounts. | **C1** |
| 6 | `feat/roles-visibility` | Roles, privacy, verification, downloads, no Plus surface. | Existing fields |
| 7 | `feat/my-songs` | Own-songs list, cursor pagination, summary and queue. | Existing fields |
| 8 | `feat/welcome-message` | Configurable greeting on login. | Existing endpoint |
| 9 | `feat/radio-direct` | Radio from the station host, now-playing, no proxy. | Existing fields |
| 10 | `feat/i18n-coverage` | Complete ES/EN coverage and a language selector. | None |
| 11 | `feat/screenshots` | CI journeys for login, home, library, player, radio and consent. | None |
| 12 | `feat/serverless-playback` | Raw file playback, loopback ICY relay and cleartext radio on Android. | **C7** |
| 13 | `feat/trust-safety` | Report, explicit label and moderation state. **Backlog, not built.** | **C3–C5** |

The order is the dependency order. A layer builds only on the layers below it. `base/zapar` is the
single declared exception: it creates seams that every later layer touches, and it is not a complete
product by itself. The tip of `main` is the product tree.

## 2. The anchors

An anchor is the tip of a layer and a local review handle. It is not a base for another branch, it is
never merged, and it takes no second commit. `origin` receives `main` and the release tags, nothing
else.

Read a layer's delta against the layer below:

```bash
git diff feat/logging~1..feat/logging
git diff base/zapar~1..base/zapar     # ~1 of layer 0 is upstream/master
```

Never measure a layer from `git merge-base main <anchor>`: with `main` at the tip, the merge base of an
anchor is the anchor itself and the diff is empty.

## 3. Reviewing a layer

| Check | How |
|---|---|
| The delta belongs to the layer | `git diff <anchor>~1..<anchor> --stat` |
| The layer page declares what it adds | `docs/zapar/features/` |
| The seams and centrals are declared | The layer page plus `layers.json` and `layers.upstream.json` |
| No code from later layers | The diff must not introduce a screen or dependency owned above it |
| The contract is respected | No invented endpoint; `api-contract.md` matches the recorded `web main` |
| Tests live with the layer | `test/` next to the provider, model or widget under test |

A layer may touch a shared file. It is a violation only when the diff is undeclared: an undeclared
central, an unannounced contract change or a behavior that belongs to another layer.

## 4. Where a change enters

| The change is… | Enters | How |
|---|---|---|
| A behavior or UI of an existing app area | The layer that owns the area | Rewrite that layer and replay the later ones. |
| A transversal capability (logging, branding, consent, anonymous, SSO, roles, i18n) | The layer that introduced it | Rewrite that layer. |
| A new seam with no consumer | `base/zapar` | Expose the contract in layer 0, then rebuild the stack. |
| A new capability | A new layer at the end of the stack | Page, provider, tests and `layers.json` entry. |
| A fix to existing behavior | The owning layer | No fix layer and no fix branch. |
| A backend behavior needed by a layer | `../web` | Add it to `backend-gaps.md`, implement there, then return. |
| An operational documentation change | `base/zapar` | Layer 0 carries all of `docs/zapar/`. |
| A new `upstream/master` | Not a layer | Rebase the whole stack; see [`upstream-sync.md`](upstream-sync.md). |

```text
change
  |
  v
+---------------+  yes   +-----------------------------------------+
| owning layer? | -----> | rewrite it, replay later layers, verify |
+---------------+        +-----------------------------------------+
  | no
  v
append a new layer at the tip
```

## 5. Rebuilding the stack

1. Identify the layer that owns the change (§4).
2. Rewrite that layer's commit with the whole change.
3. Replay the later layers on top, in order, without reordering or merging.
4. Verify the new tip is the old tip plus the intended change:

   ```bash
   git log --oneline --first-parent upstream/master..main   # 13
   git diff <old-main> <new-main>                           # only the intended change
   git range-diff upstream/master <old-main> <new-main>
   ```

5. Review every rewritten anchor with `git diff <anchor>~1..<anchor>` and run the gates.

Anchors change SHA on a rebuild, which is fine because they are local. A published release tag never
moves; a fix is the next `zapar_v2.2.10-Y`.

## 6. Syncing with upstream

`main` never absorbs `upstream/master` with a merge:

```bash
git fetch upstream
git switch main
git rebase --update-refs upstream/master
```

`--update-refs` moves the 13 anchors with `main`. It does not update a branch checked out in a
worktree, so no worktree may hold an anchor while the sync runs. Reapply the app-specific hunks,
resolve each conflict once in the layer being replayed, and run the gates. Details in
[`upstream-sync.md`](upstream-sync.md).

## 7. Hard rules

- One layer, one commit; an anchor takes no extra commit.
- A change enters the layer that owns it; no per-feature, fix or chore layer.
- Anchors are local: not pushed, not merged, not a base, not checked out across a sync.
- The tip tree is the product: a difference between the intended tip and the tree is a bug.
- Upstream is absorbed by rebase only.
- A backend item is merged in `web main` before the app layer consumes it; for a release it is also
  deployed by a human-created `web` tag.
- Only a validated app release tag releases the app; the agent creates it when the gates are green.
- Never cite a SHA that does not exist in the repository.

## 8. Release

```bash
git switch main
git log -1 --format='%H %s'
# confirm release/version.json says 2.2.10 and ready: true
git tag -a zapar_v2.2.10-1 -m "zapar v2.2.10-1"
git push origin zapar_v2.2.10-1
```

| Rule | Detail |
|---|---|
| Format | `zapar_v2.2.10-Y`, `Y` starting at 1. |
| Version name | Must equal `release/version.json.versionName`. |
| Version code | `versionCodeBase + (Y - 1)`, an integer in `[1, 2100000000]`. |
| Filter | Tag format, `versionName`, `ready` and the versionCode only. Tag type, ancestry and `-Y` order are not checked. |
| New tag | Only a new tag triggers `release.yml`. |
| Immutability | A published tag never moves. |
| Play | Internal track, `status: completed`; production promotion is manual. |
| Owner | The agent creates and pushes the app tag when the gates are green and the remote is reachable; if credentials are unavailable, it leaves the validated tag local and reports the block. `web` tags/deploys and Play promotion are human. |

Layer 11 sets `ready: true` for release 1. The planned layer 13 `feat/trust-safety` is the release 2
cap and stays unbuilt; it never blocks release 1. See [`release-playstore.md`](release-playstore.md).

## 9. References

- [`feature-modules.md`](feature-modules.md): layer layout, seams and the declared delta.
- [`mapping.md`](mapping.md): which layer owns which area.
- [`delivery.md`](delivery.md): the ordered backlog and gates.
- [`cross-repo.md`](cross-repo.md) and [`backend-gaps.md`](backend-gaps.md): work in `../web`.
- [`testing.md`](testing.md): gates and environments.
- [`upstream-sync.md`](upstream-sync.md): rebasing on a new `upstream/master`.
- [`decisions.md`](decisions.md): accepted decisions and their consequences.
