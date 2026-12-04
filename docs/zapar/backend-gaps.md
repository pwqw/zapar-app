---
description: Runbook for the seven backend items the app may need - C1 Google mobile SSO, C2 age (closed), C3-C5 trust and safety, C6 legal/account, C7 raw playback and public http radio - with contracts, tests, gates and human doors.
---

# Backend runbook: C1–C7

Each item below is implemented in `/proyectos/zapar/web`, from this session, under the rules in
[`cross-repo.md`](cross-repo.md) and `web/AGENTS.md`. A normal item is a new layer at the tip of the
`web` stack; a rewrite of an existing layer needs explicit human approval.

The app never consumes an item that is only planned. It consumes an item that is merged in `web main`
and recorded in [`api-contract.md`](api-contract.md); for a release, the item is also deployed by a
human-created `web` tag.

## C1 — Google mobile SSO

**Why.** The app's Google Sign-In needs a mobile token exchange that `web main` does not have. The old
`feat/google-sso-app-android` line is based on `v9.1.1`, was never merged and is not a source of code.

**`web` layer.** New `feat/google-mobile-sso` at the top of the stack.

**Contract.**

```text
POST /api/me/google
  { id_token }
  -> 200 { token, audio-token }
  -> 200 { requires_consent: true,
           sso_user: { provider, id, email, name, avatar },
           legal_urls: { terms_url, privacy_url } }
  -> 401 invalid_token | email_unverified
  -> 429 lockout

POST /api/me/google/consent
  { id_token, terms, privacy }
  -> 200 { token, audio-token }
  -> 422 validation
```

`age` is **not** part of the payload: C2 is discarded.

**Implementation.**

- Verify the ID token against Google's JWKS: signature, `iss`, `aud` (the Android client), `exp` and
  `email_verified`. Never trust an email from an unverified token.
- Reuse `SsoUserProvisioner`, `ConsentService` and the web `GoogleSsoService` linking behavior. Do not
  duplicate the linking logic.
- A new account is created with its acceptances in one transaction; consent is required before the
  account exists.
- Linking is by verified email only. Do not overwrite a manual avatar; update it only when the source
  is still Google.
- Config: `GOOGLE_MOBILE_CLIENT_ID` is the server/web client id the app passes as `serverClientId`,
  and it must equal the app secret `GOOGLE_SERVER_CLIENT_ID`. Document it in `web/.env.example` and
  `web/docs/environment-variables.md`.
- Google Cloud (human): register the Android OAuth client for `ar.zap.app` with the **Play App
  Signing** SHA-1, plus upload/debug SHA-1 for local tests. Without the Play signing SHA-1 the flow
  fails in production even when it works in debug.
- Security: rate limit/lockout, audit logging, never log the `id_token`, never accept an
  `access_token` as a substitute.
- Tests: valid token, invalid signature, expired token, wrong audience, unverified email, new user,
  existing user, consent required, replay, lockout, and the consent success path.
- Page in `web/docs/zapar/features/` per the current naming convention; ledgers updated; `web` gates
  green.

**Human door.** The `web` tag that deploys C1 must be in production before an app release that
includes layer 5. If it is not deployed, layer 5 stays out of the release.

**App return.** Record the SHA, endpoints and fields in `api-contract.md`; then implement
`feat/google-sso`.

## C2 — Age 13+ (discarded)

**Decision.** **C2 is discarded.** There is no age verification, no `age_verified` field and no
rewrite of `web`. On 2026-12-01 the backend deliberately removed `age_verified`; the current consent
contract has two documents, terms and privacy, and the product decision keeps it that way.

**Consequence for the app.** Layer 3 and layer 4 send and render `{terms, privacy}` only. There is no
age field, no age gate, no third document and no layer waiting for C2. The decision is recorded in
[`decisions.md`](decisions.md) with its date and reason so it is not reintroduced by inertia.

**Reopening.** A future age requirement is a new product and legal decision, not a deferred C2. It
would rewrite `web` `feat/consent` (layer 2), replay the stack, require human authorization and then
add the field and its tests to app layers 3 and 4 and to C1's consent payload. Nothing in the current
scope waits for that.

## C3 — Content reports

**Why.** Release 2 adds reporting. Release 1 does not ship a report button.

**`web` layer.** New layer at the tip, after release 1.

**Contract.**

```text
POST /api/reports
  { reportable_type, reportable_id, reason, message?, email? }
  -> 201 { id, status }
  -> 401 | 422 validation | 429 rate_limited

GET /api/reports/{id}        # the reporter's own report
  -> 200 { id, status, created_at }
```

**Implementation.**

- `content_reports` table: reporter, polymorphic reportable, reason, message, email, status,
  timestamps.
- Authenticated create; validation; rate limit; reasonable deduplication. The report is persisted even
  when the notification mail is not configured. No ticket system.
- Admin listing and email notification only when the environment has mail configured.
- Tests: create, validation, unauthorized, duplicate/rate limit, own-report visibility, admin listing.
- Migration non-destructive with `down()`.

**App scope.** Only report, confirm and show the caller's own status. No inbox.

## C4 — Explicit content

**Why.** Release 2 labels and filters explicit songs.

**`web` layer.** New layer after C3.

**Contract.** Add `is_explicit` to the affected resources. The minimum is songs; the layer page
defines any additional entity. Search and recommendations filter on it.

**Implementation.**

- Non-destructive migration with `default(false)`.
- Expose the flag in the resources the app reads.
- Add the preference/filter to search and recommendations.
- Tests: default value, resource exposure, filter on/off, permission interaction.
- App: `E`/🔞 label and the preference filter, only after this is deployed.

## C5 — Moderation

**Why.** Release 2 shows “In review”, “Approved” or “Rejected” on user content.

**`web` layer.** New layer after C4.

**Contract.** `moderation_status` (`pending|approved|rejected`) on user content; the resources expose
it. A moderation queue, approve/reject actions, notification and a publication gate.

**Implementation.**

- Non-destructive migration with a safe default.
- Respect ACL, privacy and verification; do not break `is_public` or `verified`.
- Tests: queue transitions, publication gate, permission checks, notification, resource field.
- App: render the status only when the deployed contract exposes it.

## C6 — Legal and account (optional, web-only)

Not a blocker for the app. If the product asks for it: 30-day account deletion, a contact channel and
a creator dashboard. It is planned and implemented in `web` as its own layer, with its own page and
tests. The app does not depend on it.

## C7 — Raw playback and public http radio

**Why.** The app stops asking the server to transcode and is Android-only: it can open a legacy
`http://` station directly. Two server rules still stand in the way. The raw `play` route can fall back
to ffmpeg, which changes the bytes the app expects to store and play as-is. And
`app/Rules/SafeRadioStreamUrl.php` rejects every `http://` station while the request is secure, which
is always the case against `https://zap.ar`, so a public `http://` station cannot be created at all.

**`web` layer.** New layer at the tip.

**Contract.**

```text
GET /play/{songId}?t=<token>          # no transcode segment
  -> 200 stored bytes, byte for byte
     Content-Type: audio/flac | audio/ogg | audio/mp4 | audio/mpeg
     Accept-Ranges: bytes
     Range: bytes=<start>-<end> -> 206 with the same bytes and Content-Range
  -> no ffmpeg invocation and no transcoded body

POST/PUT /api/radio/stations
  { name, url: "http://host:8000/stream", is_public? }
  -> 201/200 resource          # accepted over https
  -> 422 validation            # SSRF and origin checks still apply

GET /api/data
  supports_transcoding: true|false    # may keep being advertised; the client ignores it
```

**Implementation.**

- Serve the stored file on the raw path: real `Content-Type`, `Accept-Ranges: bytes`, `Range` support
  and `206`/`Content-Range`; never invoke ffmpeg and never change the stored format or quality.
- Inspect how the bytes leave PHP-FPM. If PHP relays the file, propose `X-Accel-Redirect` (or the
  existing equivalent) and report the infrastructure change before touching nginx.
- Remove the mixed-content rejection from `SafeRadioStreamUrl.php` while keeping `SafeUrl` and
  `RadioStationOriginResolver` untouched: SSRF, redirect hops and public-IP validation stay.
- Update the tests that pin the old rejection and add the public `http` station created over an
  `https` request.
- Keep `supports_transcoding` in `/api/data`; it is informational and the app does not read it.
- Tests: raw bytes and `Content-Type` per format, `Range` request and `206`, no ffmpeg on the raw path,
  `https` request creating an `http` station, SSRF rejection still active, redirect hops still capped.
- The browser build remains unable to play `http` radio because of mixed content. That is expected:
  the web build is a development stub and is not distributed.

**App return.** Layer 12 `feat/serverless-playback` consumes this contract; when the `/web` layer is
deployed, record the new `web main` SHA in `api-contract.md`.

## Checklist for every item

- [ ] The need is written in this runbook before the edit.
- [ ] The preflight in `cross-repo.md` passed; `web main` was read at its current SHA.
- [ ] A new layer at the tip, or an approved rewrite with bundle and replay.
- [ ] One commit, one `feat/*` anchor, no merge.
- [ ] Page in `web/docs/zapar/features/`; both ledgers updated.
- [ ] Migration is non-destructive and has `down()` (when applicable).
- [ ] Tests cover the new branches; `web` gates are green.
- [ ] `web main` pushed; no tag and no deploy.
- [ ] `app/docs/zapar/api-contract.md` updated with SHA, endpoints and fields.
- [ ] `app/docs/zapar/delivery.md` marks the item available.
- [ ] If a release uses it, the human deployed the `web` tag before the app tag.
