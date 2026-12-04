---
description: The backend contract the app consumes - endpoints, request and response fields, /api/data flags and the Google mobile SSO endpoints, based on web main 88e0cf300.
---

# API contract

This page records what the app may consume. The snapshot is `web main` at
`88e0cf30029fd005e4a757bcbf0f5ee4a3cc3178`. It is a base, not a live pin: reread the current `web`
tree before implementing a layer and update this page with the new SHA and the exact fields.

## 1. Versioning and gating

- There is **no active API version**. `X-Api-Version: v6` is informational; `v6`, `v7` and a request
  without the header behave identically. Never gate a feature on the header.
- Feature flags come from `GET /api/data`. The app reads them from the data provider and
  `lib/utils/features.dart`.
- A missing flag is `false`; do not infer a capability from a server version.

## 2. Bootstrap and flags

`GET /api/data` is the initial payload and requires a token. The fields the app uses:

| Field | Meaning in the app |
|---|---|
| `allows_download` | Installation policy for downloads (`koel.download.allow`), not a right of the account. |
| `uses_radio` | Radio is enabled; when `false` every `/api/radio/*` route answers `404`. |
| `uses_podcasts` | Show podcast surfaces if upstream renders them. |
| `uses_last_fm` | Last.fm is configured on the server. |
| `supports_transcoding` | Informational; the app ignores it and never requests a transcode segment. |
| `supports_presigned_uploads` | The storage driver issues presigned upload URLs. |
| `koel_plus.active` | A Plus license is active. With the role it decides whether upload is possible. |
| `koel_plus.forced` | Plus is forced by license; there is no paid upsell. |
| `koel_plus.short_key`, `koel_plus.customer_name`, `koel_plus.customer_email` | License identity, informational. |
| `ui.plus_upgrade`, `ui.plus_edition`, `ui.plus_attribution`, `ui.plus_support`, `ui.plus_sponsorship_bar`, `ui.plus_release_notice` | Commercial surfaces. `false` means hidden. |
| `assignable_roles` | Roles the current user may assign; empty when the user cannot manage users. |
| `current_version` | Server version, informational only. |

There is **no upload flag**. Upload is decided on the server (`POST /api/upload` answers `403`):
Community needs `manage songs`; Plus allows any role but `guest`. The app derives the surface from
`koel_plus.active` plus `role`/`abilities` and still handles the `403`.

The payload also carries `current_user`, `playlists`, `playlist_folders`, `queue_state`, `settings`,
`song_count`, `song_length`, `media_path_set`, `current_theme`, `storage_driver`, `cdn_url`,
`latest_version` and the `uses_*` integration flags the shell needs. Do not assume an unlisted field;
read it from a real response and record it here.

## 3. Consent

| Method | Endpoint | Request | Response |
|---|---|---|---|
| GET | `/api/consent/config` | — | Document config and legal URLs. |
| GET | `/api/consent/status` | — | Whether the current user must accept. |
| POST | `/api/consent/accept` | `{ terms, privacy }` | Accepted state. |

- The app sends exactly `terms` and `privacy`. There is **no age field**: the age document is not in
  the current contract (see [`decisions.md`](decisions.md) ADR 9).
- A mutation blocked by consent returns `403 { code: "consent_required" }`. The app shows the
  blocking dialog and retries after acceptance; it does not log the user out.
- The legal URLs for the links come from `/api/consent/config`; do not hardcode them.

## 4. Anonymous sessions

`POST /api/me/anonymous`

```text
{ terms, privacy, locale }
-> 200 { token, audio-token }
-> 404 when the anonymous flag is off
```

- The body has no `user`: the app reads the profile from `GET /api/me` after storing the composite
  token, and never fabricates the session fields locally.
- The localized display name is the server's (`strange being` / `extraño ser`); the app does not
  invent it.
- An expired session returns `401 { code: "anonymous_session_expired" }`. The app returns to login and
  clears the stored token.
- Anonymous users cannot download, edit a profile, change settings or manage users. The app hides those
  surfaces and must not call the endpoints.

## 5. Branding

`GET /api/settings/branding-identity`

| Field | Use |
|---|---|
| `name` | App and login title. |
| `description` | Short product copy. |
| `logo` | Primary logo. |
| `cover` | Cover/login artwork. |
| `favicon` | Web favicon. |
| `share_image` | Share preview. |
| `accent_color` | Accent token. |

The app falls back to local assets when a field is missing or the request fails. Branding never changes
the package id.

## 6. Welcome message

`GET /api/welcome-message`

```text
{ body, variables: [ { name, url } ] }
```

- `body` is server-owned HTML sanitized before it is stored; it can be `null`, and `variables[].url`
  is the link a placeholder points at (absolute `http(s)` or a site-relative path).
- There is no `locale` and no per-language or per-organization variant: one message per installation.
- An empty message answers `200 { body: null, variables: [] }` and renders nothing; it does not break
  login.
- The message is cached per session and re-fetched when the session changes.

## 7. User profile

The current user carries:

| Field | Use |
|---|---|
| `role` | `admin`, `manager`, `user` or `guest`; drives available surfaces. An anonymous session has no role and the accessor falls back to `user`, so never infer permissions from `role`. |
| `abilities` | Permissions inherited from the role, nothing else: `manage settings`, `manage users`, `manage songs`, `manage radio stations`, `manage podcasts`. `admin` has all five; `manager` and `user` have the last four; `guest` and an anonymous session get `[]`. |
| `permissions.edit`, `permissions.delete` | Always `false` on `GET /api/me`: the user policy excludes the account itself. The real edit/delete gates arrive with each content resource. |
| `verified` | Verified badge; only a verified account publishes. |
| `is_anonymous` | Anonymous session restrictions. |
| `sso_provider` | `Google`, `OpenID Connect`, `Reverse Proxy`, a legacy provider name, or `null`. |
| `two_factor` | Whether 2FA is enabled (upstream owns the flow). |

The app renders only what the fields allow. A `403` from an action is shown as a clear error, not as a
missing button that pretends the action succeeded.

## 8. Content and radio

Song playback uses `GET /play/{songId}?t=<audio-token>` with no transcode segment. The response is the
stored file byte for byte, with its real `Content-Type`, `Accept-Ranges: bytes` and `Range` support.
The app never builds `/play/{id}/1/128` or any other transcode path, and `supports_transcoding` in
`/api/data` is ignored even while the server keeps advertising it. The server side of this contract is
C7 in [`backend-gaps.md`](backend-gaps.md).


| Resource | Visibility fields |
|---|---|
| Song | `is_public`, `owner_id`. No `permissions` and no `is_shareable`. |
| Album, artist | `permissions.edit`, `is_shareable`. No `owner_id` and no `is_public`. |
| Playlist | `owner_id` (plus legacy `user_id`) and `permissions.edit`/`permissions.delete`. No `is_public` or `is_shareable`. |
| Radio station | `is_public`. No `owner_id`; see the resource below. |

- `user` and `manager` hold `manage songs` and `manage radio stations`, so `permissions.edit` is `true`
  on other people's content too. Never read it as "this is mine"; use it as the gate it is.
- The app hides edit/delete/publish actions when the corresponding permission is absent. It does not
  render a disabled control for an action the role can never perform.
- Podcasts and episodes carry no `is_public` or `owner_id`: access follows the podcast subscription,
  not the song visibility rule.

`RadioStationResource`:

```text
{ type, id, name, url, homepage_url, logo, description, is_public, created_at,
  stream_origins[], favorite, permissions { edit, delete } }
```

- The app streams directly from `station.url`. There is no proxy: `/api/radio/stream/{id}` and
  `stream-url` are not registered and answer `404`.
- `station.url` may be `http` or `https`. The app opens `https` directly and sends `http` through a
  loopback relay that only normalizes the legacy `ICY <code>` status line. Creating an `http` station
  over an `https` request still needs C7 in [`backend-gaps.md`](backend-gaps.md).
- `GET /api/radio/stations/{id}/now-playing` returns `{ stream_title, updated_at }`, with both `null`
  while the station reports no ICY metadata. The server caches it for 15 s: poll at most every 15 s
  and only while the station is playing.

## 9. My songs

| Method | Endpoint | Notes |
|---|---|---|
| GET | `/api/my-songs` | Cursor or offset pagination, 50 per page. |
| GET | `/api/my-songs/summary` | `{ song_count, song_length }` for the screen header. |
| GET | `/api/my-songs/queue` | A flat JSON array of songs, up to 500. |

- The cursor is used **only when the query has the `cursor` key**, even with an empty value. The
  response is `{ data, links, meta }` with `meta.next_cursor` (`null` at the end).
- Without `cursor` the server falls back to `simplePaginate(50)` with `?page=`: the links are
  `first`/`last`/`prev`/`next` and the meta is page-based.
- `sort` is a comma-separated list of column names and is **not validated** on `/api/my-songs`: an
  unknown value reaches the query builder and answers `500`. Send the alias keys `title`, `track`,
  `length`, `created_at`, `disc`, `year`, `artist_name`, `album_name`, `genre`, `rating` (a raw column
  name also passes).
- `/api/my-songs/queue` requires `sort` unless `order=rand`, validates it against those columns plus
  the podcast ones and `favorite`, takes `order` in `asc|desc|rand` and `limit` in `1..500`.
- The list is the caller's own content and is gated by role on the server. The app does not filter a
  general song list to fake ownership.

## 10. Downloads

- Downloads require `allows_download` and a non-anonymous session.
- `allows_download` is an installation setting, not a per-user right. When it is off the server does
  not register `GET /api/songs/{song}/download-url` at all, so the route answers `404`.
- An anonymous session gets `403` even when the flag is on.
- Downloads use the same raw URL as playback, `GET /play/{songId}?t=<audio-token>`: the app streams the
  body to disk, keeps the real extension from `Content-Type` and never asks for a transcode segment.
  `/api/data` still reports `supports_batch_downloading` (the `zip` extension), but no batch route is
  registered and the app does not call one.

## 11. Plus

`koel_plus.forced` and `ui.plus_*` are read so the app can hide the commercial surface. The app shows
no upsell, no purchase button and no “upgrade” prompt. Plus capabilities that the server exposes to the
account are used normally; the app never sells them.

## 12. Google Sign-In — available in `web main` @ `88e0cf300`

The endpoints exist in the snapshot (`feat/google-mobile-sso`). Neither route carries `auth`
middleware: the ID token is the credential. Both are throttled at `10` requests per minute, both sit
behind `#[RequiresPlus]` (a Community license answers `404` before any verification) and both count as
session establishment paths for an anonymous token.

**`POST /api/me/google`**

| Item | Value |
|---|---|
| Request | `{ id_token }` |
| Validation | `id_token` required, string, max `4096`; a failure is the standard `422 { message, errors: { id_token: [...] } }` |

```text
200 known identity  { token, audio-token }
200 two factors     { two_factor: true, login_token }
200 new identity    { requires_consent: true,
                      sso_user: { provider, id, email, name, avatar },
                      legal_urls: { terms_url, privacy_url } }
401                 { message, code }   code: invalid_token | email_unverified
422                 { message, code }   code: consent_unavailable
429                 Too Many Attempts.
```

- The login body is exactly `{ token, audio-token }`; there is no `user` in it. Read the profile from
  `/api/me` or the bootstrap payload after storing the token.
- `two_factor: true` comes with `login_token` and no token. The app opens the existing 2FA screen and
  posts `login_token` to `/api/me/two-factor-challenge`; this endpoint never bypasses 2FA.
- A new identity returns `requires_consent: true`, the `sso_user` (`provider` is `Google`) and
  `legal_urls`, and writes no `users` row. The URL values can be `null` and are relative paths
  (`/terms`, `/privacy`); resolve them against the host and never hardcode them.
- `401 invalid_token` covers signature, issuer, audience, expiry and a missing `sub` or `email`.
  `401 email_unverified` means the token has no verified address. `422 consent_unavailable` means the
  server has no legal configuration, so a first-time identity cannot consent yet.
- The route itself never answers `403`. The global consent gate can still answer
  `403 { code: "consent_required" }` when the request arrives with a bearer token whose account has a
  pending acceptance; sign-in is called without a session, so the app should not send a stale token.

**`POST /api/me/google/consent`**

| Item | Value |
|---|---|
| Request | `{ id_token, terms, privacy }` |
| Validation | The same `id_token`; `terms` and `privacy` must be accepted (`true`, `1`, `"1"`, `"yes"` or `"on"`); a failure is the standard `422` validation shape |

```text
200 { token, audio-token } | { two_factor: true, login_token }
401 { message, code }   code: invalid_token | email_unverified
422 { message, code }   code: consent_unavailable
429 Too Many Attempts.
```

- The server re-verifies the token, creates or links the account and records the two acceptances
  (`TERMS`, `PRIVACY`, source `GOOGLE`) in one transaction. The app sends no identity fields.
- The success body has the same two shapes as login, including the 2FA challenge.

**Client notes**

- Android gets the ID token with `google_sign_in` 7.x and `serverClientId`; there is no Firebase.
  `serverClientId` must match `GOOGLE_SERVER_CLIENT_ID` in the app build and `GOOGLE_MOBILE_CLIENT_ID`
  in `web`.
- The backend validates the token against Google's JWKS (cached for an hour), issuer, audience,
  expiry (60 s leeway), `sub`, `email` and `email_verified`.
- `age` is not part of any payload, and the old `/api/me/google` shape from a predecessor branch is
  not this contract. The app sends `id_token`; it never sends an `access_token`.

## 13. Trust and safety — not available

The snapshot has no reports endpoint, no `is_explicit` field and no `moderation_status`. Those are C3,
C4 and C5, release 2. The app does not render a report button, an explicit label or a moderation state
against this contract.

## 14. Error shapes

- `401 { "error": "Unauthenticated." }` — no token, or a rejected token, on an `auth` route.
- `403 { "message": "This action is unauthorized." }` — a policy denied the action.
- `403 { "message": "<localized text>" }` — an anonymous session outside its allowance, including
  downloads and uploads. The text is translated, so switch on the status, not on the string.
- `403 { "message": ..., "code": "consent_required" }` — a mutation with a pending terms/privacy
  acceptance.
- `401 { "message": ..., "code": "anonymous_session_expired" }` — the guest session expired; return to
  login and clear the token.
- `404` with no body — radio disabled (`uses_radio` false), `download-url` not registered
  (`allows_download` false), or an archived anonymous endpoint.
- `422 { message, errors }` — validation failed.

The app treats `401` as "sign in again" (or "restart the guest session" for `anonymous_session_expired`)
and every other `4xx` as a visible error, never as a silent success. `code` appears only on the consent
and anonymous-expiry cases; do not invent one elsewhere.

## 15. Change protocol

When a backend item lands:

1. Record the new `web main` SHA at the top of this page.
2. Add or update the endpoint table, request fields, response fields, status codes and error codes.
3. Update the `/api/data` flag table if a flag was added or changed.
4. Mark the item available in [`delivery.md`](delivery.md).
5. Only then implement or unlock the app layer.

A contract change is documented on both sides: the `web` layer page and this page.
