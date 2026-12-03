---
description: How the Zapar app stack absorbs a new koel/player upstream - fetch, rebase with --update-refs, expected conflicts, dependency bumps and revalidation.
---

# Syncing with upstream

`main` never merges `upstream/master`. The whole 13-commit stack is rebased as a unit and the anchors
move with it. The product tree is the invariant; a sync must not change behavior that no upstream
change intended.

## 1. Fetch and inspect

```bash
git fetch upstream
git log --oneline -5 upstream/master
git log --oneline --first-parent upstream/master..main | wc -l   # 13 before the sync
```

Read the upstream delta before rebasing. A new upstream feature may already cover a layer: if it does,
keep upstream and mark the layer `upstreamed` in its page instead of replaying a conflicting
implementation. The upstreamed table in [`mapping.md`](mapping.md) is the current list.

## 2. Rebase

```bash
git switch main
git rebase --update-refs upstream/master
```

`--update-refs` moves `base/zapar` and the twelve `feat/*` anchors with `main`. It does not update a
branch checked out in a worktree, so no worktree may hold an anchor while the sync runs.

Resolve each conflict once, in the layer being replayed, and let the later layers inherit it. Never
merge `main` or upstream into a layer.

The tree is formatted in the tall style of the declared SDK (language version 3.9). An upstream hunk
that only differs in layout is resolved by taking upstream's content and running
`dart format --language-version=3.9` on the touched files; a semantic conflict is resolved by hand.
Rebuilds that replay the whole stack can pass `--strategy-option=ignore-all-space` to skip
whitespace-only collisions, then format the result.

## 3. Expected conflicts

| Area | Why it collides | Resolution |
|---|---|---|
| `pubspec.yaml`, `pubspec.lock` | Flutter and package bumps | Keep upstream's versions; reapply the fork's additions (`google_sign_in` when layer 5 exists, test tooling). |
| `android/app/build.gradle`, `android/build.gradle` | AGP, Kotlin, targetSdk, version code | Keep upstream versions; reapply `ar.zap.app`, the signing config and the `-P` version override. |
| `AndroidManifest.xml`, `MainActivity.kt` | Package, permissions, activity | Reapply the `ar.zap.app` package and the moved Kotlin path. |
| `ios/Runner.xcodeproj/project.pbxproj` | Bundle id, deployment target, Podfile | Keep upstream's target; reapply `ar.zap.app`. |
| `lib/main.dart` | Bootstrap and providers | Take upstream's bootstrap; reapply `app_providers` and the web conditional import. |
| `lib/router.dart` | Route table | Take upstream routes; reapply the layer routes. |
| `lib/app_providers.dart` | Provider tree | Keep the extracted tree in sync with upstream's new providers. |
| `lib/audio_handler.dart` | Playback service | Take upstream's handler; reapply only a fork-specific hook. |
| `lib/ui/theme_data.dart`, `lib/constants/colors.dart` | Theme and tokens | Take upstream's structure; reapply the Zapar palette in its layer. |
| `lib/l10n/`, `l10n.yaml` | ARB and generated output | Keep both sets; regenerate, never hand-edit generated localization. |
| `test/` helpers | Harness and fixtures | Take upstream; reapply the fork's fixtures. |
| `AGENTS.md`, `docs/zapar/` | Rules and docs | Keep the fork's corpus; it is not upstream's. |

## 4. Reapply the app-specific values

After the replay, verify the values a rebase can silently restore:

- `applicationId` / `namespace` / iOS bundle id: `ar.zap.app`.
- Default host in `lib/constants/strings.dart`: `https://zap.ar`.
- `KOEL_HOST` remains an override only.
- `release/version.json` still has `versionName: 2.2.10` and the intended `versionCodeBase`.
- `android/app/build.gradle` reads the version from `-P` and keeps the signing config.
- The web PWA files and the audio stub are present.
- The Zapar palette and ARB keys are intact.

## 5. Revalidate

```bash
git log --oneline --first-parent upstream/master..main | wc -l   # 13
git range-diff upstream/master <old-main> <new-main>
dart format --set-exit-if-changed .
flutter analyze --no-fatal-infos
flutter test
flutter build web --release
node --test scripts/guards/*.test.mjs
node scripts/guards/layer-manifest-guard.mjs
```

`range-diff` must show the same patches plus the intended upstream absorption. A missing or reordered
patch is a failed sync. `layer-manifest-guard` is run after every rebuild because it needs the commits
and `upstream/master`, which a shallow PR checkout does not have.

## 6. Flutter and dependency bumps

- The Flutter version is pinned to 3.41.6 in the container, in CI and in the docs. Bumping it is a
  base-layer change with its own commit rewrite and replay, not a side effect of a sync.
- A `google_sign_in` version must match Flutter 3.41.6 and the `serverClientId` API in use; verify the
  current API before coding layer 5.
- Do not adopt `native-ios-scaffold` (the KMP path). The base is Flutter; monitor it, do not merge it.
- A dependency bump that changes plugin registration is a base change and needs the web build and the
  CI Android build.

## 7. After the sync

- Update `base/zapar` and any layer page whose behavior or declared delta changed.
- Regenerate `layers.json` and `layers.upstream.json`; update `conflictSurface` if the surface moved.
- Run `pipeline.yml` on the new `main`. Anchors trigger no CI.
- Do not create a release tag as part of a sync. A release is cut only when the scope is ready, the
  gates are green and the remote is reachable; the agent creates the tag (or leaves it local and
  reports the block), and the human promotes in Play.

## 8. Hard rules

- No merge commit; `upstream/master` is absorbed by rebase only.
- One layer, one commit; an anchor takes no extra commit.
- Resolve a conflict in the layer that owns the hunk, not at the tip.
- Never move a published release tag.
- Never cite an upstream SHA that is not in the repository.
- Never let a sync silently restore `phanan.koel.app`, `dev.koel.koel` or a `Koel` display name.
