---
description: Layer 4 of the app stack - account-less listening with terms/privacy consent, server-owned naming, global session expiry and the read-only restrictions for anonymous users.
---

# Layer 4 — Anonymous sessions (`feat/anonymous-sessions`)

`feat/anonymous-sessions` lets a visitor listen without an account. The server creates the session,
chooses the localized display name, owns the lifetime and refuses mutations; the app collects the same
two consent documents as the legal gate, hides every write surface and returns to login when the
session expires.

**Commit:** `feat: listen without an account`
**Anchor:** `feat/anonymous-sessions`
**Parent:** `feat/legal-consent`

## 1. Need

The backend already accepts `POST /api/me/anonymous` behind a feature flag. Before this layer the only
way into the product was a full account, so a visitor had to register before hearing anything. The
product decision is the opposite: listening is open, writing requires an account.

The session is a real server session with a token and an audio token, and it expires. A client that
ignores the expiry keeps calling endpoints with a dead token and shows generic errors; a client that
offers account actions inside an anonymous session lets the user hit a `403` on every attempt. This
layer fixes both: one global expiry handler and one restriction rule applied before the controls are
rendered.

## 2. Scope

- `User` parses `is_anonymous`, `role` and `verified` tolerantly and exposes `canMutate` as
  `!isAnonymous`.
- `AuthProvider.loginAnonymously` posts the consent payload, stores the composite token, sets the
  user from the response (or from a single `GET me`) and emits `userLoggedInStream`.
- `AuthProvider.clearSession` drops the local session without `DELETE me`, so an already expired
  session never sends a request that would fail again.
- `api_request` gains `onAnonymousSessionExpired` and invokes it for a `401` JSON body whose `code` is
  `anonymous_session_expired`; the body is never logged.
- `main.dart` registers the handler once, clears the local session, clears route state, stops audio
  and replaces the stack with `LoginScreen`.
- `AnonymousLoginButton` on the login screen: consent dialog with both documents, locale-aware
  request, error dialog on failure.
- `ProfileAvatar` and `PlayableActionSheet` hide account and mutation surfaces for anonymous users.
- ARB copy in English and Spanish; provider, dialog and menu tests.

Out of scope: account creation, Google Sign-In (layer 5), role/visibility rules beyond the anonymous
flag (layer 6), server-side quotas, rate limiting and the anonymous session duration. None of those are
client decisions.

## 3. API

`POST /api/me/anonymous` (public, throttled)

```text
{ terms: true, privacy: true, locale: "en" | "es" }
-> 200 { token, audio-token }
-> 404 when the anonymous flag is off
```

- `name` is the server's localized label (`strange being` / `extraño ser`); the app never invents or
  translates it. The server name is rendered as-is.
- `locale` is the UI language of the login screen: `es` when the device language is Spanish, `en`
  otherwise.
- `terms` and `privacy` are always `true`: the dialog only enables Continue with both checked.
- The response carries only the composite token. The app reads the profile with exactly one
  `GET /api/me` through the existing `tryGetAuthUser`; a `user` object in the body, if the server ever
  adds one, is used without a second fetch.
- Expired session:

```text
401 { code: "anonymous_session_expired" }
```

Every other `401`, a non-JSON body or a different `code` is an ordinary authentication failure and
does not trigger the expiry handler. A `404` on creation means the server flag is off; the dialog
shows `anonymousError` and no token is stored.

## 4. UX and navigation

- **Entry.** The login screen shows “Listen without an account” below the QR button, and only while no
  other login is in flight. Tapping it opens the consent dialog.
- **Consent dialog.** It reads `ConsentProvider.config`. When the config is missing it calls `load()`
  once and shows a spinner; the checkboxes are disabled until the configuration is `configured` and
  both links are usable. Each document row shows its server URL and opens it in the external browser.
- **Unavailable documents.** A missing config, `configured: false` or a link whose state is not `ok`
  disables Continue and shows `anonymousLinksUnavailable`. The app never posts an acceptance the
  server could reject.
- **Continue.** Enabled only with both checkboxes checked, usable links and no request in flight. It
  calls `loginAnonymously`, and on success replaces the route with `DataLoadingScreen`. On failure it
  keeps the dialog open and shows the `anonymousError` alert; the screen stays usable.
- **Expiry.** Any API response with the expiry code clears the local session once, clears route state,
  stops playback and replaces the stack with `LoginScreen`, which shows `anonymousSessionExpired`. The
  handler is guarded against re-entry so the `DELETE me` path never loops; the guard resets when a new
  session starts.
- **Upgrade.** The profile menu shows a single “Create account” entry for an anonymous session. It
  opens `LoginScreen` without deleting the anonymous token, so cancelling leaves the visitor listening
  and a successful login replaces the session.

## 5. Restrictions

Anonymous sessions are read-only. The app hides, without rendering a disabled control:

| Surface | Anonymous behaviour |
|---|---|
| Download quick action in the playable sheet | Hidden. |
| Favorite quick action | Hidden. |
| “Add to a Playlist…” | Hidden. |
| Edit, delete and publish actions | Not rendered by the sheets the session can reach. |
| Clear downloads, Log out in the profile menu | Replaced by “Create account”. |
| Play, queue, details, album/artist/podcast navigation | Available. |
| Public library, search, radio and podcasts | Available. |

The UI rule is not the authorization: the server still rejects a mutation from an anonymous token.
Hiding the control only keeps the user from hitting an avoidable error.

## 6. Copy

| Key | English | Spanish |
|---|---|---|
| `anonymousButton` | Listen without an account | Escuchar sin cuenta |
| `anonymousTitle` | Listen without an account | Escuchar sin cuenta |
| `anonymousIntro` | You can listen without creating an account. Downloads, favorites, playlists and profile changes stay blocked until you sign in. | Podés escuchar sin crear una cuenta. Las descargas, los favoritos, las listas y los cambios de perfil quedan bloqueados hasta que inicies sesión. |
| `anonymousTerms` | I accept the Terms of Service | Acepto los Términos del Servicio |
| `anonymousPrivacy` | I accept the Privacy Policy | Acepto la Política de Privacidad |
| `anonymousContinue` | Continue | Continuar |
| `anonymousCancel` | Cancel | Cancelar |
| `anonymousError` | We couldn't start the session. Check your connection and try again. | No pudimos iniciar la sesión. Revisá tu conexión e intentá de nuevo. |
| `anonymousSessionExpired` | Your listening session expired. Sign in to keep listening. | Tu sesión de escucha expiró. Iniciá sesión para seguir escuchando. |
| `anonymousCreateAccount` | Create account | Crear cuenta |
| `anonymousLinksUnavailable` | This document is not available yet. | Este documento todavía no está disponible. |

Legal URLs are not keys: they come from `/api/consent/config`.

## 7. Acceptance criteria

- `loginAnonymously` posts exactly `{"terms": true, "privacy": true, "locale": "es" | "en"}` to
  `me/anonymous`, stores `token` and `audio-token` and resolves `isAnonymous` from the profile.
- The provider issues exactly one `GET me` and never a second fetch; the login stream emits once per
  successful session.
- A `404` throws and stores no token.
- `clearSession` clears the user and the tokens and sends no request.
- `api_request` invokes `onAnonymousSessionExpired` only for a `401` body with
  `code == "anonymous_session_expired"`; a plain `401` does not.
- The dialog disables Continue without both checkboxes and with unusable links, sends the device
  locale (`es`/`en`), navigates on success and shows the error dialog on failure.
- The anonymous profile menu shows only “Create account”; a normal session keeps “Clear downloads” and
  “Log out”.
- The playable sheet hides download, favorite and add-to-playlist for an anonymous session while
  keeping play, queue, details and navigation.
- `dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test` and the web build are
  green in CI.

## 8. Declared centrals

- `lib/models/user.dart`.
- `lib/providers/auth_provider.dart`, `lib/app_providers.dart`, `lib/main.dart`.
- `lib/utils/api_request.dart`: `onAnonymousSessionExpired` and the defensive `401` decode.
- `lib/ui/widgets/anonymous_login_button.dart`, `lib/ui/widgets/widgets.dart`,
  `lib/ui/screens/login.dart`.
- `lib/ui/widgets/profile_avatar.dart`, `lib/ui/screens/playable_action_sheet.dart`.
- `lib/l10n/app_en.arb`, `lib/l10n/app_es.arb`.
- `test/providers/auth_provider_test.dart`, `test/ui/widgets/anonymous_login_button_test.dart`,
  `test/ui/widgets/profile_avatar_test.dart`.

## 9. Related pages

- [`03-legal-consent.md`](03-legal-consent.md): the consent provider and legal links this dialog
  reuses.
- [`../api-contract.md`](../api-contract.md): the anonymous endpoint and the expiry code.
- [`../delivery.md`](../delivery.md): layer order and gates.
- [`../mapping.md`](../mapping.md): ownership of the provider, the expiry hook and the widgets.
