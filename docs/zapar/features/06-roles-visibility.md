---
description: Layer 6 of the app stack - role and ability mapping, per-resource visibility, verified badges, download gating and the deliberate absence of a Plus upsell, against the contract in web main 88e0cf300.
---

# Layer 6 — Roles and visibility (`feat/roles-visibility`)

`feat/roles-visibility` makes the client render only what the server already allows. It reads the
current profile's role and abilities, the per-resource permission objects and the installation flags,
then hides every action the account can never perform. It also marks the signed-in user as verified,
publishes and privatizes songs, and stops offering downloads when the installation or the session
does not allow them. The app never derives a permission the backend did not grant.

**Commit:** `feat: respect roles, visibility and downloads`
**Anchor:** `feat/roles-visibility`
**Parent:** `feat/google-sso`

## 1. Need

Upstream hides a few actions behind `permissions.edit`, but the app still treated every signed-in
account as a potential owner and read two `/api/data` keys with the wrong names. That produced three
concrete failures:

- A `guest` could see edit or publish affordances that the server would reject with `403`.
- A verified owner could not publish a private song from the app.
- Downloads were offered in installations where the route is not registered at all (`404`) and to
  anonymous sessions, which always answer `403`.

The backend already exposes everything needed. This layer consumes it; it adds no endpoint, no batch
download and no server-side policy. Out of scope: user management screens, role assignment UI, upload,
moderation and any kind of Plus sale. `ar.zap.app` stays frozen.

## 2. Role and ability contract

`GET /api/me` carries `role`, `abilities`, `verified` and `is_anonymous`. The abilities are inherited
from the role and nothing else; `permissions.edit` and `permissions.delete` on the profile are always
`false` because the user policy excludes the account itself. The app never reads them.

| Role | Abilities | Typed helpers |
|---|---|---|
| `admin` | `manage settings`, `manage users`, `manage songs`, `manage radio stations`, `manage podcasts` | `isAdmin`, all five `canManage*` |
| `manager` | `manage users`, `manage songs`, `manage radio stations`, `manage podcasts` | `isManager`, `canManageUsers`, `canManageSongs`, `canManageRadioStations`, `canManagePodcasts` |
| `user` | `manage users`, `manage songs`, `manage radio stations`, `manage podcasts` | `canManageUsers`, `canManageSongs`, `canManageRadioStations`, `canManagePodcasts` |
| `guest` | none | none |
| anonymous | none | none; `isAnonymous` is true |

`User.abilities` is parsed tolerantly: only trimmed non-empty strings survive and a missing or
malformed list becomes empty. The helpers are `isVerified`, `isAdmin`, `isManager`, `isGuest`,
`hasAbility`, `canManageSongs`, `canManageRadioStations`, `canManageUsers`, `canManageSettings` and
`canManagePodcasts`. `role` is never used to infer an ability; the list is the source.

`GET /api/data` contributes the installation flags:

| Field | App use |
|---|---|
| `allows_download` | `DataProvider.allowsDownload`, default `false`. |
| `koel_plus.active` | `DataProvider.isPlusActive`; informational. |
| `ui.plus_*` | `DataProvider.showsPlusSurface`; true when any Plus surface is enabled. |
| `assignable_roles` | `DataProvider.assignableRoles` (`id`, `label`); empty when the user cannot manage users. |
| `uses_last_fm` | `AppState['app','useLastFm']`, with `use_last_fm` as a legacy fallback. |
| `supports_transcoding` | `AppState['app','transcoding']`, with `transcoding` as a legacy fallback. |

A malformed `koel_plus`, `ui` or `assignable_roles` value falls back to the safe default instead of
throwing.

## 3. Visibility by resource

| Resource | Fields | Client rule |
|---|---|---|
| Song | `is_public`, `owner_id` | Edit, delete and publish stay hidden unless the resource grants them. Publish/privatize requires a verified, non-anonymous account that can manage songs or owns the song. |
| Album | `permissions.edit`, `is_shareable` | Edit stays behind `permissions.edit`. |
| Artist | `permissions.edit`, `is_shareable` | Edit stays behind `permissions.edit`. |
| Playlist | `owner_id`, `permissions.edit`, `permissions.delete` | Edit and delete stay behind their permission flags. |
| Radio station | `is_public`, `permissions.edit`, `permissions.delete` | Edit and delete stay behind their permission flags. |
| Podcast / episode | none | Access follows the subscription; no song visibility rule is applied. |

The app hides an action it can never perform. It never renders a disabled button as a substitute for a
permission it lacks. Swipe-to-delete follows the same rule as the row menu.

Songs are published with `PUT /api/songs/publicize` and privatized with
`PUT /api/songs/privatize`, both with `{ "songs": [id] }`. Publicize answers `204` with an empty body
and privatize answers JSON; the client treats an empty `2xx` body as `null` and does not log a decode
failure. The action is offered only when the account is verified, not anonymous and either holds
`manage songs` or owns the song. An unverified account never sees it.

The provider flips the cached instance and the caller's instance optimistically, notifies listeners
and sends the request. A failure restores both instances and rethrows. The action sheet keeps itself
open until the request settles, updates its own label without reloading the list and shows a visible
overlay on failure.

## 4. Downloads

Downloads require both `allows_download` and a non-anonymous session. When the installation disables
them the server does not register the download route at all, so the app must not offer the action; an
anonymous session receives `403` even when the flag is on.

- `PlayableActionSheet` hides the Download/Remove block when either condition is false.
- `PlayableCacheIcon` hides the download action when either condition is false.
- `DownloadProvider.download()` defends itself: it returns without touching the network when the flag
  is off or the session is anonymous, and records a warning. It never throws for a denied download.
- Already downloaded files keep playing and stay listed in Downloaded. The gate only affects new
  downloads.
- There is no batch download. The app follows the existing one-song flow.

## 5. Verification and no Plus surface

`User.verified` drives `isVerified` and the `VerifiedBadge` widget. The badge is a small token-colored
icon with an ARB tooltip and semantic label. It appears next to the signed-in user's own name in the
`ProfileAvatar` menu only; it never decorates another account's content, because the server exposes the
flag only on the current profile.

`ui.plus_*`, `koel_plus.active` and `koel_plus.forced` are read so the client can hide commercial
surfaces. The app never sells Plus: no upgrade button, no purchase prompt, no forced-license upsell.
`showsPlusSurface` is a record of what the server exposes, not a trigger to render anything. A widget
test asserts that the new sheet never renders purchase or upgrade copy even when the flag is true.

## 6. UX and errors

- The action sheet and the cache icon simply omit unavailable actions; there is no empty placeholder
  or greyed control.
- Publishing or privatizing keeps the sheet open, updates the row label and shows an overlay when the
  request fails. The song reverts to its previous state.
- Anonymous sessions keep their existing restrictions: no downloads, favorites, playlist adds,
  profile, settings or user menus.
- A `403` from an action is surfaced as an error by the existing API layer; it is never converted into
  a silent success.
- `dart format`, `flutter analyze`, `flutter test` and the guards are the gates. Android behavior is
  verified in CI, not on this host.

## 7. Acceptance

Measurable closure criteria:

1. `User.fromJson` reads `abilities`, `verified`, `role` and `is_anonymous`; every helper in §2 returns
   the expected value for all four roles and for an anonymous session, and tolerates malformed input.
2. `/api/data` with `allows_download: true`, an active `koel_plus`, `ui.plus_edition: true` and two
   assignable roles yields `allowsDownload`, `isPlusActive`, `showsPlusSurface` and typed roles; a
   payload without those fields yields `false`/empty.
3. `uses_last_fm` and `supports_transcoding` populate `AppState`; the legacy `use_last_fm` and
   `transcoding` keys still do.
4. The Download action and the cache icon are absent when `allows_download` is false or the session is
   anonymous; a downloaded file still shows its cached indicator.
5. `DownloadProvider.download()` performs no network call and logs a warning under either denied
   condition.
6. A verified account that can manage songs, or owns the song, sees exactly one visibility action; an
   unverified account and a verified account without the ability or ownership see none.
7. Publishing sends `PUT /api/songs/publicize` with `{"songs": [id]}`, flips the label to “Make
   private” and leaves the sheet open; a failed request restores the song and shows the error.
8. A `204` with an empty body returns `null` without logging “Failed to decode API response”.
9. The verified badge appears only for a verified account in the profile menu.
10. No new screen renders purchase or upgrade copy when `showsPlusSurface` is true.

## 8. Central files

| Area | Files |
|---|---|
| Profile | `lib/models/user.dart` |
| Song | `lib/models/song.dart` |
| Flags | `lib/providers/data_provider.dart` |
| Visibility mutation | `lib/providers/playable_provider.dart` |
| Downloads | `lib/providers/download_provider.dart`, `lib/app_providers.dart` |
| API client | `lib/utils/api_request.dart` |
| UI | `lib/ui/screens/playable_action_sheet.dart`, `lib/ui/widgets/playable_cache_icon.dart`, `lib/ui/widgets/profile_avatar.dart`, `lib/ui/widgets/frosted_context_menu.dart`, `lib/ui/widgets/verified_badge.dart`, `lib/ui/widgets/widgets.dart` |
| Copy | `lib/l10n/app_en.arb`, `lib/l10n/app_es.arb` |
| Tests | `test/models/user_test.dart`, `test/models/song_test.dart`, `test/providers/data_provider_test.dart`, `test/providers/playable_provider_test.dart`, `test/providers/download_provider_test.dart`, `test/ui/screens/playable_action_sheet_test.dart`, `test/ui/widgets/song_cache_icon_test.dart`, `test/ui/widgets/profile_avatar_test.dart`, `test/utils/api_request_test.dart` |

The layer consumes `web main` @ `88e0cf300` as recorded in [`../api-contract.md`](../api-contract.md)
§7–§11. It adds no backend item and no `web` change.
