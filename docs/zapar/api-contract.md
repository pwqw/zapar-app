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

`GET /api/data` is the initial payload. The flags the app uses:

| Flag | Meaning in the app |
|---|---|
| `allows_download` | Downloads are allowed by the installation policy. Anonymous sessions are denied regardless. |
| `uses_radio` | Show radio surfaces; radio is available. |
| `uses_podcasts` | Show podcast surfaces if upstream renders them. |
| `koel_plus.forced` | Plus is forced by license; there is no paid upsell. |
| `ui.plus_*` | Commercial surface flags; the app hides upsells and never sells. |
| `current_version` | Server version, informational only. |

The payload also carries the current user when authenticated and the settings the shell needs. Do not
assume an unlisted field; read it from a real response and record it here.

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
{ body, variables }
```

- `body` is rendered with the resolved `variables`.
- Links are opened safely; an absent or empty message renders nothing and does not break login.
- The message is cached per session and re-fetched when the session changes.

## 7. User profile

The current user carries:

| Field | Use |
|---|---|
| `role` | `admin`, `manager`, `user` or `guest`; drives available surfaces. |
| `abilities` | Named abilities the server grants. |
| `permissions.edit`, `permissions.delete` | Per-resource action gates. |
| `verified` | Verified badge; only a verified account publishes. |
| `is_anonymous` | Anonymous session restrictions. |
| `sso_provider` | Which provider linked the account, when any. |
| `two_factor` | Whether 2FA is enabled (upstream owns the flow). |

The app renders only what the fields allow. A `403` from an action is shown as a clear error, not as a
missing button that pretends the action succeeded.

## 8. Content and radio

- Songs, albums, artists and playlists expose `is_public`, `owner_id`, `permissions` and
  `is_shareable` where applicable.
- The app hides edit/delete/publish actions when the corresponding permission is absent. It does not
  render a disabled control for an action the role can never perform.
- Radio stations expose `url` and `stream_origins`. The app streams directly from the host; there is
  no proxy.
- `GET /api/radio/stations/{id}/now-playing` returns the current metadata. It is polled only while the
  station is playing.
- Podcasts and episodes are public by design; do not apply the song visibility rule to them.

## 9. My songs

| Method | Endpoint | Notes |
|---|---|---|
| GET | `/api/my-songs` | Cursor pagination, 50 per page. |
| GET | `/api/my-songs/summary` | Totals for the screen header. |
| GET | `/api/my-songs/queue` | The queue for the current list. |

The list is the caller's own content and is gated by role on the server. The app does not filter a
general song list to fake ownership.

## 10. Downloads

- Downloads require `allows_download` and a non-anonymous session.
- The server policy decides; the app does not grant itself a download the API denies.
- Hiding the download control for an anonymous user is a UX rule, not the authorization. The endpoint
  still rejects it.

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

## 14. Change protocol

When a backend item lands:

1. Record the new `web main` SHA at the top of this page.
2. Add or update the endpoint table, request fields, response fields, status codes and error codes.
3. Update the `/api/data` flag table if a flag was added or changed.
4. Mark the item available in [`delivery.md`](delivery.md).
5. Only then implement or unlock the app layer.

A contract change is documented on both sides: the `web` layer page and this page.
