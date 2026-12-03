---
description: Layer 3 of the app stack - terms and privacy acceptance at boot, legal links from the server and the mutation gate that blocks writes until both documents are accepted.
---

# Layer 3 — Legal consent (`feat/legal-consent`)

`feat/legal-consent` adds the only legal gate in the product: the user accepts the terms of service
and the privacy policy, and the API refuses mutations until both acceptances exist for the current
document fingerprint. The app never collects a birth date, never derives an age and never hides a
third document.

**Commit:** `feat: accept terms and privacy`
**Anchor:** `feat/legal-consent`
**Parent:** `feat/branding`

## 1. Need

The backend already ships the consent endpoints and the `EnsureConsentIsAccepted` middleware. A signed
in user with a missing or stale acceptance receives `403 { code: "consent_required" }` on every
mutation, and a client that does not handle it looks broken: likes, playlist edits and downloads fail
without an explanation. Legal links are deployment settings, so the app must read them from the API
instead of hardcoding a URL. The gate must also survive a document update: the server compares the
stored fingerprint with the current one, and the app must ask again when the status says so.

The 2026-12-01 decision removed the age document. This layer sends and renders `{terms, privacy}`
only; `age_verified`, a birth date and a third checkbox do not exist in the current contract.

## 2. Scope

- `ConsentConfig` and `ConsentStatus` models with tolerant `fromJson`.
- `ConsentProvider`: loads the public configuration always, loads the authenticated status when a
  token exists, accepts both documents with the exact payload, listens to login/logout, and exposes a
  `showGate()`/`hideGate()` flag that prevents duplicate navigation.
- `api_request` calls `onConsentRequired` only for a non-2xx `403` whose JSON body carries
  `code: "consent_required"`. It never logs the response body.
- `AppRouter.navigatorKey` wired into `MaterialApp`; the handler in `main.dart` pushes `ConsentScreen`
  once per blocked mutation.
- `ConsentScreen`: blocking, no back, two checkboxes with the server links, loading, error, retry and
  the unconfigured/unusable-link states.
- Boot in `InitialScreen`: an authenticated session loads consent before routing and goes to
  `ConsentScreen` when `pending` is true. Anonymous startup and the login screen are not blocked.
- ARB keys for the screen and tests for the provider, the gate and the screen states.

Out of scope: anonymous session creation (layer 4), Google Sign-In consent (layer 5), legal copy
managed by the server beyond the configured URLs and texts, an age document, a local acceptance cache
and any server-side policy.

## 3. API

`GET /api/consent/config` (public)

| Field | Type | Use |
|---|---|---|
| `configured` | `bool` | `true` only when both links are valid. |
| `version` | `string?` | Informational document version; sent back on accept. |
| `fingerprint` | `string?` | Identity of the current documents; the server compares it. |
| `links.terms.url` | `string?` | Terms link. |
| `links.terms.state` | `string` | `ok`, `missing` or `invalid`. |
| `links.privacy.url` | `string?` | Privacy link. |
| `links.privacy.state` | `string` | `ok`, `missing` or `invalid`. |
| `texts.terms` | `string?` | Optional terms text. |
| `texts.privacy` | `string?` | Optional privacy text. |

`GET /api/consent/status` (authenticated)

```text
{ pending: bool, required: ["terms", "privacy"], version: string?, fingerprint: string? }
```

`POST /api/consent/accept` (authenticated)

```text
{ terms: true, privacy: true }
-> { pending: false, accepted_at: ISO-8601 }
```

Blocked mutation:

```text
403 { message: string, code: "consent_required" }
```

Every field is optional on the app side. An absent, empty or wrongly typed value becomes `null`,
`false` or an empty list. A config request failure leaves `config = null` and a visible error; a
status request failure keeps the previous `pending` value and never clears the token or logs out. The
app does not send a mutation on its own after acceptance; the next user action goes through the API
with the new acceptance in place. There is no age field in any request.

## 4. UX and navigation

- **Boot with a session.** `InitialScreen` resolves `/me`, loads consent and then replaces itself with
  `ConsentScreen` when `status.pending` is true or with `DataLoadingScreen` otherwise. The spinner
  stays visible while the consent requests run; a network failure falls through to
  `DataLoadingScreen`, where the existing retry path handles it.
- **Blocked mutation.** `api_request` sees the `403` code and invokes the handler. If no gate is
  visible, `ConsentScreen` is pushed over the current route; the current screen and its state stay
  below it. A second `403` while the gate is visible does nothing.
- **Blocking.** `PopScope(canPop: false)` and no app-bar back button. The user leaves only after a
  successful acceptance. On success, the screen pops back to the route that triggered the gate, or,
  when it replaced the boot route, it replaces itself with `DataLoadingScreen`.
- **Links.** Each row shows the URL from the config and opens it with `launchUrl` in the external
  browser. If `state != "ok"` or the URL is missing, the screen shows `consentLinksUnavailable` and
  the accept button stays disabled.
- **Unconfigured server.** When `configured` is false, the screen shows `consentNotConfigured`, the
  checkboxes are disabled and `accept()` is never called. A user with no configured documents is not
  trapped by a request the server would reject.
- **Acceptance.** The button is enabled only when both checkboxes are checked, the configuration is
  usable and no request is in flight. A network or validation failure keeps the screen open, shows
  `consentError` and offers `consentRetry`, which reloads config and status.
- **No session.** The login screen keeps its current route. The anonymous entry from layer 4 may call
  the same screen and provider without a token.

## 5. Copy

| Key | English | Spanish |
|---|---|---|
| `consentTitle` | Terms and privacy | Términos y privacidad |
| `consentIntro` | To keep listening and using your account, review and accept the terms of service and privacy policy. | Para seguir escuchando y usando tu cuenta, revisá y aceptá los términos del servicio y la política de privacidad. |
| `consentTermsLabel` | I accept the Terms of Service | Acepto los Términos del Servicio |
| `consentPrivacyLabel` | I accept the Privacy Policy | Acepto la Política de Privacidad |
| `consentAccept` | Accept and continue | Aceptar y continuar |
| `consentRetry` | Try again | Reintentar |
| `consentError` | We couldn't load or save your consent. Check your connection and try again. | No pudimos cargar o guardar tu consentimiento. Revisá tu conexión e intentá de nuevo. |
| `consentLinksUnavailable` | This document is not available yet. | Este documento todavía no está disponible. |
| `consentNotConfigured` | The server has not configured the legal documents. You cannot accept them right now. | El servidor no configuró los documentos legales. No podés aceptarlos en este momento. |
| `consentAccepted` | Thanks. You can keep using Zapar. | Gracias. Podés seguir usando Zapar. |

The URL text itself comes from the server; it is not a translation key.

## 6. Acceptance criteria

- `ConsentProvider.load()` issues `GET /api/consent/config` on every call, issues
  `GET /api/consent/status` only when `preferences.apiToken != null`, and never throws to the caller.
- A failed status request leaves the previous `pending` value untouched; a failed config request
  leaves `config = null`, sets `error` and keeps `isPending` false.
- `ConsentProvider.accept()` posts exactly `{"terms": true, "privacy": true}`, sets
  `status.pending = false` on success, notifies once and returns `true`; it returns `false` and sets
  `error` on a network or validation failure.
- The provider reloads on `AuthProvider.userLoggedInStream` and clears the status on
  `userLoggedOutStream`.
- `api_request` invokes `onConsentRequired` only for a `403` JSON body with
  `code == "consent_required"`; a plain `403`, a `401` and a malformed body do not invoke it.
- `AppRouter.navigatorKey` is the `MaterialApp.navigatorKey`; a blocked mutation pushes
  `ConsentScreen` once, and the flag is released when the screen is disposed.
- `ConsentScreen` has no back affordance, starts with both checkboxes unchecked and the accept button
  disabled, enables it only with both checked and usable links, and shows the unconfigured and
  unusable-link warnings.
- An authenticated boot with `pending: true` lands on `ConsentScreen`; an authenticated boot with
  `pending: false` lands on `DataLoadingScreen`; a boot without a token lands on `LoginScreen`.
- `test/providers/consent_provider_test.dart` covers config + status parsing, anonymous load, the
  exact accept payload, the `403` gate callback, a non-consent `403`, a preserved pending state on a
  network error and duplicate gate suppression.
- `test/ui/screens/consent_screen_test.dart` covers the checkbox-to-button transition, the legal
  links, acceptance navigation, an unusable link, an unconfigured server and the acceptance error.
- `dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test` and the web build
  are green in CI.

## 7. Declared centrals

- `lib/models/consent_config.dart`, `lib/models/consent_status.dart`, `lib/models/models.dart`.
- `lib/providers/consent_provider.dart`, `lib/providers/providers.dart`, `lib/app_providers.dart`.
- `lib/utils/api_request.dart`: `onConsentRequired` and the defensive `403` decode.
- `lib/router.dart`, `lib/ui/app.dart`, `lib/main.dart`: navigator key, route and gate handler.
- `lib/ui/screens/consent_screen.dart`, `lib/ui/screens/screens.dart`,
  `lib/ui/screens/initial.dart`.
- `lib/l10n/app_en.arb`, `lib/l10n/app_es.arb`.
- `test/providers/consent_provider_test.dart`, `test/ui/screens/consent_screen_test.dart`.

## 8. Related pages

- [`02-branding.md`](02-branding.md): the previous layer and the visual tokens this screen reuses.
- [`../api-contract.md`](../api-contract.md): the consent endpoints and the no-age decision.
- [`../backend-gaps.md`](../backend-gaps.md): C2 is discarded; no age verification exists.
- [`../delivery.md`](../delivery.md): layer order and gates.
- [`../mapping.md`](../mapping.md): ownership of the provider, the gate and the screen.
