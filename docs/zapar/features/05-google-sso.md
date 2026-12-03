---
description: Layer 5 of the app stack - Android Google Sign-In, the public token exchange, the first-time consent dialog and the 2FA branch, against the C1 contract in web main 88e0cf300.
---

# Layer 5 — Google Sign-In (`feat/google-sso`)

`feat/google-sso` adds an Android-only “Continue with Google” path to the login screen. The ID token
is the credential: the app never sends a password, never sends an access token and never carries a
stale bearer to the exchange. A known identity gets a normal session, a 2FA account gets the existing
challenge screen and a first-time identity gets a consent dialog before the server creates the user.

**Commit:** `feat: sign in with Google on Android`
**Anchor:** `feat/google-sso`
**Parent:** `feat/anonymous-sessions`

## 1. Need

Google accounts are the lowest-friction path into the product for the Android audience, and the
backend already exposes the two public endpoints. Without this layer the only entry points are email
and password, a one-time QR token or an anonymous session; a user who wants an account has to create
one on the web.

The exchange is security-sensitive: the exchange route is public, the ID token must go straight from
the native Google flow to the backend, and the client must not reuse the anonymous bearer it may
already hold. The layer also has to distinguish three success shapes that look alike to a naive
client: session created, second factor required and consent required.

Out of scope: iOS native sign-in, Firebase, Google One Tap on web, account linking management, server
configuration and Play Console changes. `ar.zap.app` stays frozen.

## 2. Contract

The snapshot is `web main` at `88e0cf30029fd005e4a757bcbf0f5ee4a3cc3178`; the full contract is in
[`../api-contract.md`](../api-contract.md) §12. Both routes are public and throttled at 10 requests
per minute. Neither carries `auth` middleware: the ID token is the credential.

**`POST /api/me/google`**

```text
{ id_token }
-> 200 { token, audio-token }
-> 200 { two_factor: true, login_token }
-> 200 { requires_consent: true,
         sso_user: { provider, id, email, name, avatar },
         legal_urls: { terms_url, privacy_url } }
-> 401 { message, code }   invalid_token | email_unverified
-> 422 { message, code }   consent_unavailable
-> 429 Too Many Attempts.
```

**`POST /api/me/google/consent`**

```text
{ id_token, terms, privacy }
-> 200 { token, audio-token } | { two_factor: true, login_token }
-> 401 / 422 / 429 as above
```

- The login body is exactly `{ "id_token": "..." }`. No identity fields, no `access_token`.
- `sso_user` and `legal_urls` can be missing or `null` and every field is parsed tolerantly. The URL
  values are relative paths (`/terms`, `/privacy`) and are resolved against the active host. They are
  never hardcoded.
- `requires_consent: true` writes no `users` row. The account is created only by the consent call.
- The 2FA branch returns `login_token` and no session. The app opens the existing
  `TwoFactorChallengeScreen`, which posts to `/api/me/two-factor-challenge`.
- A success body carries no `user`; the profile is read once with `GET /api/me`.

## 3. Client

- **Dependency.** `google_sign_in: ^7.2.0`, Android only. There is no Firebase.
- **Service.** `lib/services/google_sign_in_service.dart` is the only file that imports the plugin.
  It exposes `isConfigured`, `isSupported`, `getIdToken()` and `signOut()`. `isSupported` is
  `isAndroidPlatform`; `isConfigured` is a non-empty `GOOGLE_SERVER_CLIENT_ID`.
- **Initialization.** `GoogleSignIn.instance.initialize(serverClientId: ...)` runs once behind a
  memoized future. A failed initialization or a cancelled flow logs without the token and returns
  `null`; the login screen shows no error for a cancellation.
- **API 7.x.** The flow uses `GoogleSignIn.instance.authenticate()` and
  `account.authentication.idToken`. It never calls the removed 6.x `signIn()`.
- **Injection.** `AuthProvider` accepts a `GoogleSignInService` in its constructor and exposes
  `setGoogleSignInServiceForTesting` for tests. Widget and provider tests replace the service with a
  fake, so no test initializes the plugin.
- **No bearer.** `api_request.request`, `post`, `get`, `patch`, `put` and `delete` accept
  `authenticated` (default `true`). Both Google calls pass `authenticated: false`, so a stale
  anonymous or expired token is never attached.

## 4. Configuration

`GOOGLE_SERVER_CLIENT_ID` is a build-time constant read with
`const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID')`. It is passed to the Android build from the
`GOOGLE_SERVER_CLIENT_ID` secret in GitHub Actions; the value must match `GOOGLE_MOBILE_CLIENT_ID` in
`web`. When the define is absent the client id is empty, the service reports `isConfigured == false`
and the button is not rendered. No error is logged on every build.

The Android app already uses `ar.zap.app`; no package change, Play Console change or keystore change is
part of this layer.

## 5. UX and navigation

- **Entry.** The login screen shows an outlined “Continue with Google” button below the password
  button and above the QR button. It is hidden on every platform other than Android and when the
  client id is missing.
- **Token.** Tapping the button starts the native account picker with its own loading state. A
  cancelled picker or a null token ends the flow silently; the login form stays usable.
- **Host.** The host field on the login screen is standardized (`https://` when missing, trailing
  slashes removed) and stored before the exchange. When the field is empty the configured default
  host is used.
- **Known identity.** A normal success stores `token` and `audio-token`, reads `GET /api/me` once and
  replaces the route with `DataLoadingScreen`, the same path as the password login.
- **Second factor.** The existing challenge screen opens with the `login_token`; a successful code
  reads the profile and goes to `DataLoadingScreen`. Returning without a code leaves the login screen
  in place.
- **First-time identity.** A consent dialog shows the Google name and email (avatar when the server
  sends one), an explanation and two checkboxes with the resolved legal links. Continue stays disabled
  until both are checked. Accepting calls `/api/me/google/consent` and then follows the session or 2FA
  branch.
- **Links.** `Uri.parse(host).resolve(path)` turns the relative paths into absolute URLs. A link opens
  in the external browser. A missing URL leaves the checkbox as text with no link; the app never
  invents a document.
- **Errors.** `invalid_token`, `email_unverified`, `consent_unavailable`, a `429` and network failures
  map to ARB copy. The login screen shows a snackbar and stays open; the consent dialog shows the
  error inline and keeps its checkboxes. The ID token is never logged.

## 6. Copy

| Key | English | Spanish |
|---|---|---|
| `googleContinue` | Continue with Google | Continuar con Google |
| `googleConsentTitle` | Continue with Google | Continuar con Google |
| `googleConsentIntro` | This is the first time you sign in with this Google account. Accept the Terms of Service and the Privacy Policy to create your Zapar account. | Es la primera vez que ingresás con esta cuenta de Google. Aceptá los Términos del Servicio y la Política de Privacidad para crear tu cuenta de Zapar. |
| `googleConsentTerms` | I accept the Terms of Service | Acepto los Términos del Servicio |
| `googleConsentPrivacy` | I accept the Privacy Policy | Acepto la Política de Privacidad |
| `googleConsentContinue` | Continue | Continuar |
| `googleConsentCancel` | Cancel | Cancelar |
| `googleErrorInvalidToken` | We couldn't verify your Google account. Please try again. | No pudimos verificar tu cuenta de Google. Intentá de nuevo. |
| `googleErrorEmailUnverified` | Your Google account has no verified email address. | Tu cuenta de Google no tiene un correo verificado. |
| `googleErrorConsentUnavailable` | The server has no legal documents configured yet. Please try again later. | El servidor todavía no tiene los documentos legales configurados. Intentá más tarde. |
| `googleErrorTooManyAttempts` | Too many attempts. Wait a minute and try again. | Demasiados intentos. Esperá un minuto e intentá de nuevo. |
| `googleErrorGeneric` | We couldn't sign in with Google. Check your connection and try again. | No pudimos iniciar sesión con Google. Revisá tu conexión e intentá de nuevo. |
| `googleSigningIn` | Signing in… | Iniciando sesión… |
| `googleAccountLabel` | Google account | Cuenta de Google |

## 7. Acceptance criteria

- `signInWithGoogle` posts exactly `{"id_token": "x"}` to `me/google`; `completeGoogleConsent` posts
  exactly `{"id_token": "x", "terms": true, "privacy": true}` to `me/google/consent`.
- Neither request carries an `Authorization` header, even when a token is already stored.
- A normal response stores `token` and `audio-token` and returns `GoogleSignInSuccess`.
- A `two_factor` response returns a `TwoFactorChallenge` and stores no token.
- A `requires_consent` response returns the ID token, the parsed `sso_user` and the parsed
  `legal_urls`, including when both objects are missing or partial.
- `email_unverified`, `consent_unavailable` and `invalid_token` propagate as
  `HttpResponseException`; the UI maps them to their ARB copy.
- `signOutGoogle` calls the service sign-out and clears the local session without `DELETE me`.
- The button is hidden without a client id and outside Android; a cancellation shows no error.
- The consent dialog disables Continue until both checkboxes are checked, resolves relative links
  against the host and calls the consent endpoint with both acceptances.
- No test initializes the `google_sign_in` plugin.
- `dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test` and the web build are
  green in CI.

## 8. Declared centrals

- `pubspec.yaml`: `google_sign_in` 7.x (`pubspec.lock` is regenerated by `flutter pub get`).
- `lib/services/google_sign_in_service.dart`.
- `lib/models/google_sign_in.dart`, `lib/models/models.dart`.
- `lib/providers/auth_provider.dart`.
- `lib/utils/api_request.dart`: the `authenticated` flag.
- `lib/ui/widgets/google_sign_in_button.dart`, `lib/ui/widgets/google_consent_dialog.dart`,
  `lib/ui/widgets/google_sign_in_error.dart`, `lib/ui/widgets/widgets.dart`.
- `lib/ui/screens/login.dart`, `lib/ui/screens/two_factor_challenge.dart`.
- `lib/l10n/app_en.arb`, `lib/l10n/app_es.arb`.
- `test/providers/auth_provider_test.dart`, `test/services/google_sign_in_service_test.dart`,
  `test/ui/widgets/google_sign_in_button_test.dart`.

## 9. Related pages

- [`04-anonymous-sessions.md`](04-anonymous-sessions.md): the session and expiry behaviour the Google
  path reuses after the exchange.
- [`03-legal-consent.md`](03-legal-consent.md): the global legal gate, which is separate from the
  first-time Google consent dialog.
- [`../api-contract.md`](../api-contract.md) §12: the endpoint contract.
- [`../delivery.md`](../delivery.md): layer order and gates.
- [`../mapping.md`](../mapping.md): ownership of the service, provider and widgets.
