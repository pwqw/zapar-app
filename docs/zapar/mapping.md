---
description: Ownership map of the app stack - which layer owns which area and file, what upstream already covers, and where a sync conflict is resolved.
---

# Ownership map

The base is `upstream/master`; the stack is in [`workflow.md`](workflow.md), the seam contract in
[`feature-modules.md`](feature-modules.md). This page answers two questions: which layer owns a given
area, and where an upstream conflict belongs.

## 1. The 13 commits and their areas

| # | Anchor | Area it owns | Page |
|---|---|---|---|
| 0 | `base/zapar` | Identity, platform seams, web dev, CI, guards, docs, archive. | `00-base.md` |
| 1 | `feat/logging` | `LogService`, redaction, log screen and the 5-tap entry. | layer page |
| 2 | `feat/branding` | Name, palette, icons, splash, notification channel, PWA, login look. | `02-branding.md` |
| 3 | `feat/legal-consent` | Consent provider, blocking dialog/screen, 403 handling, legal links. | `03-legal-consent.md` |
| 4 | `feat/anonymous-sessions` | Anonymous entry, locale name, expiry, restrictions, upgrade to login. | `04-anonymous-sessions.md` |
| 5 | `feat/google-sso` | `google_sign_in`, token exchange, consent screen, avatar, errors. | `05-google-sso.md` |
| 6 | `feat/roles-visibility` | Role/ability mapping, visibility, verified badge, downloads, Plus hiding. | `06-roles-visibility.md` |
| 7 | `feat/my-songs` | My-songs entry, cursor list, summary, queue, empty/error states. | `07-my-songs.md` |
| 8 | `feat/welcome-message` | Welcome fetch, body/variables render, safe links, cache. | `08-welcome-message.md` |
| 9 | `feat/radio-direct` | Radio URL, stream origins, now-playing, buffering/error. | `09-radio-direct.md` |
| 10 | `feat/i18n-coverage` | ARB audit, ES/EN, dates/numbers, errors, language selector. | layer page |
| 11 | `feat/screenshots` | `integration_test/`, `test_driver/`, journeys, keys, matrix, artifacts. | `11-screenshots.md` |
| 12 | `feat/serverless-playback` | Raw file playback/downloads, ICY relay, Android network security config, transcode-flag removal. | `12-serverless-playback.md` |
| 13 | `feat/trust-safety` | Report sheet, explicit label/filter, moderation state. **Backlog, not built.** | layer page |

Layer pages live in `docs/zapar/features/` and are added with their layer. The folder has the base,
logging, branding, consent, anonymous-session, Google Sign-In, roles/visibility, my-songs,
welcome-message, radio-direct, i18n, screenshots and serverless-playback pages; each later layer adds
`NN-<slug>.md`. Layer 13 has no commit and no page yet, so today the stack is 13 commits (layers
0–12).

## 2. Platform files

| Area | Files | Owner |
|---|---|---|
| Identity | `android/app/build.gradle`, `android/build.gradle`, `AndroidManifest.xml`, `MainActivity.kt`, `ios/Runner.xcodeproj/project.pbxproj`, `ios/Runner/Info.plist` | `base/zapar`; layer 12 adds the network security config reference |
| Host and strings | `lib/constants/strings.dart`, `lib/constants/constants.dart` | `base/zapar`; branding edits the display name |
| API client | `lib/utils/api_request.dart` | `base/zapar`; logging adds its hook, consent adds the 403 gate, anonymous sessions add the 401 expiry hook, Google SSO the `authenticated` flag, roles/visibility the empty-2xx rule; every layer calls through it |
| Platform | `lib/utils/platform_compat.dart` | `base/zapar` |
| Providers | `lib/app_providers.dart` | `base/zapar`; each layer registers its own |
| Router | `lib/router.dart` | `base/zapar`; each screen layer registers its route; consent owns the navigator key |
| Theme | `lib/constants/colors.dart`, `lib/ui/theme_data.dart` | `base/zapar`; branding owns the palette |
| Audio | `lib/audio_handler.dart`, `lib/audio_handler_stub.dart` | `base/zapar`; radio layer consumes it |
| l10n | `lib/l10n/`, `l10n.yaml` | `base/zapar`; layer 10 completes coverage |
| Flags | `lib/utils/features.dart` | `base/zapar` |
| Web dev | `web/index.html`, `web/manifest.json`, icons | `base/zapar`; branding refines the identity |
| Release | `release/version.json`, `.github/workflows/` | `base/zapar`; the closing layer flips `ready` |
| Guards | `scripts/guards/`, `scripts/worktree.sh` | `base/zapar` |
| Docs | `docs/zapar/`, `AGENTS.md`, `docs/AGENTS.md` | `base/zapar`; each layer adds its page |

## 3. What upstream already covers

Do not reimplement these. If a layer needs a variation, extend the upstream widget or provider.

| Need | Upstream coverage |
|---|---|
| Home overview, latest/random/recently added, saved order | #203 |
| Downloads: song sheet, live refresh, metadata, favorite retention | #176, #200, #210, #175 |
| Playback: repeat, stream timeout/abandon | #209 |
| Reactive favorite with rollback | #199, #213 |
| Apple Music-style action sheets and swipe-to-delete | #179–#195, #189 |
| Route state | #172 |
| Quick actions | #205 |
| 2FA | #201 |
| Custom order for playlists and favorites | #207 |
| Android 16 / targetSdk 36, AGP 8.6.0, Kotlin 2.1.0, Gradle 8.7 | upstream 2026-08 |
| Flutter 3.41.6 and `lucide_icons_flutter` | upstream CI |

## 4. Where upstream conflicts fall

`main` never merges upstream; the stack is rebased as a unit. The layer that introduced the hunk
resolves the conflict and the later layers inherit the result.

| File or area | Typical collision | Resolved in |
|---|---|---|
| `pubspec.yaml`, `pubspec.lock` | Flutter/dependency bump | `base/zapar`, then replay all layers |
| `android/app/build.gradle`, `android/build.gradle` | AGP, Kotlin, targetSdk, version code | `base/zapar` |
| `android/app/src/main/AndroidManifest.xml`, `MainActivity.kt` | Package, permissions, activity, cleartext policy | `base/zapar`; layer 12 owns the network security config |
| `ios/Runner.xcodeproj/project.pbxproj` | Bundle id, deployment target, Podfile | `base/zapar` |
| `lib/main.dart` | Provider and audio bootstrap | `base/zapar`; a layer that registers a provider |
| `lib/router.dart` | Route table | `base/zapar`; the layer that adds the screen |
| `lib/app_providers.dart` | Provider tree | `base/zapar`; the layer that adds the provider |
| `lib/utils/api_request.dart` | Client, headers, error decode | `base/zapar`; logging adds the hook, consent the 403 gate, anonymous sessions the 401 expiry hook, Google SSO the `authenticated` flag |
| `lib/audio_handler.dart` | Playback service | `base/zapar`; radio layer if it changes stream behavior |
| `lib/ui/theme_data.dart`, `lib/constants/colors.dart` | Theme tokens | `base/zapar`; branding |
| `lib/l10n/`, `l10n.yaml` | ARB keys and generated localization | `base/zapar`; layer 10 |
| `test/` helpers | Mock harness and fixtures | `base/zapar`; the layer that changes the fixture |
| `AGENTS.md`, `docs/zapar/` | Rules and docs | `base/zapar`; the layer page that changes the rule |

## 5. Archive and generations

`dev-web` (`d151cbbf`), `patches` (`772fd56f`) and `feat/google-sso-app-android` (`a7d0a7b6`) are
archive branches. They are not bases, not merged and not used in worktrees. `main` does not inherit
the `patches` branch or the old `dev-web` tree; it starts from `upstream/master`. See
[`archive.md`](archive.md).

The only live line is `main`. A file that exists only on an archive branch is not owned by any layer
and must not be copied without a declared need.

## 6. Related pages

- [`feature-modules.md`](feature-modules.md): the seam contract and delta rule.
- [`workflow.md`](workflow.md): rebuild and replay.
- [`upstream-sync.md`](upstream-sync.md): the rebase procedure.
- [`layers.json`](layers.json) and [`layers.upstream.json`](layers.upstream.json): the machine record.
