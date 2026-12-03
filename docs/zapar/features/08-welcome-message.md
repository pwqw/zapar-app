---
description: Layer 8 of the app stack - the configurable login greeting, rendered from the server HTML body and its declared variables, with safe external links and a per-process cache, against the contract in web main 88e0cf300.
---

# Layer 8 — Welcome message (`feat/welcome-message`)

`feat/welcome-message` shows one server-owned greeting on the login screen. The operator writes the
message in the web client; the app only fetches it, substitutes the declared variables and opens the
links it points at. Login never depends on the greeting being present.

**Commit:** `feat: greet people with the configured welcome message`
**Anchor:** `feat/welcome-message`
**Parent:** `feat/my-songs`

## 1. Need

Branding already carries the name, the palette and a short description, but there was no way for an
installation to explain itself on the login screen: a maintenance notice, a welcome text or a link to
the community. Duplicating that copy in Dart would force a release for every wording change and would
disagree with the web client.

The backend already exposes `GET /api/welcome-message`; this layer consumes it and adds no endpoint
and no `web` change. Out of scope: writing the message, translating it, scheduling it or showing it
anywhere after login. The message is one per installation, not per locale or per account.

## 2. Contract

```text
GET /api/welcome-message        (public, no authentication)
-> 200 { body: string|null, variables: [ { name: string, url: string|null } ] }
```

| Item | Value |
|---|---|
| Authentication | None. The provider calls the route with `authenticated: false`. |
| `body` | HTML sanitized by the server: `p`, `br`, `strong`/`b`, `em`/`i`, `u`, `s`, `h2`/`h3`, `ul`/`ol`/`li` and `a[href]` with `http`/`https`/`mailto`. No scripts, event handlers or `style`. |
| `variables` | Placeholders declared for the body. `name` is the token written as `{name}`; `url` is the optional link target, absolute `http(s)` or a site-relative path. |
| Empty message | `200 { body: null, variables: [] }`. It is not an error and never a `404`. |
| Locale | None. There is no per-language variant in this contract. |

`body` may be `null`; `variables` may be missing or malformed. The model parses tolerantly: a
non-string body becomes `null`, a non-list `variables` becomes an empty list and an entry without a
non-empty `name` is dropped. A missing or empty `url` is `null`.

## 3. Model and provider

`WelcomeMessage` lives in `lib/models/welcome_message.dart` and exposes `body` (nullable),
`variables` (unmodifiable `WelcomeVariable` list), `WelcomeMessage.empty` and
`bool get isEmpty` (null or blank body). `WelcomeVariable` exposes `name` and nullable `url`.

`WelcomeMessageProvider` is a `ChangeNotifier` registered in `lib/app_providers.dart` and exported
from `lib/providers/providers.dart`. It holds `message`, `loading` and `error`.

- `load({bool force = false})` returns immediately when a previous load succeeded, unless `force`
  asks for a refresh.
- Concurrent calls share the same in-flight future, so the login screen and any later caller cannot
  issue duplicate requests.
- A success stores `message`, sets `isLoaded` and clears `error`; the cache lasts for the process.
- A non-object payload is a failure, not an empty message: an invalid JSON body or a decoded value
  that is not a map stores `error` and leaves `isLoaded` false, so the next call retries.
- A failure stores `error` and leaves `message` unchanged. It never throws, so the login form keeps
  working.
- `clear()` resets every field and invalidates any in-flight response through a generation counter.
  It exists for tests and for an explicit logout seam; the message is public and installation-wide,
  so logout does not need to hide it.

## 4. Render, variables and links

`WelcomeMessageView` in `lib/ui/widgets/welcome_message_view.dart` returns `SizedBox.shrink()` when
the body is null or blank. Otherwise it renders the substituted HTML with `flutter_html` and styles
taken from the theme: `AppColors.text` for the body, `AppColors.highlight` for links, the body-medium
font size and a 1.4 line height. No hex value is hard-coded.

Substitution walks the body with `{name}` matches:

1. A declared variable becomes its `name`, HTML-escaped, wrapped in `<a href="...">` only when its
   `url` is a safe target.
2. An `http`/`https` URL is accepted only with a host and without credentials; a relative target must
   start with a single `/` and is resolved with `Uri.resolveUri` against the configured host.
3. `javascript:`, `data:`, `file:`, protocol-relative `//host`, bare relative paths and URLs with
   `user:pass@` are discarded; the variable renders as plain text. A `mailto:` link that comes from
   the sanitized body itself still opens with the external launcher; a variable target never becomes
   `mailto:`.
4. A placeholder that is not declared stays literal. The server already sanitizes the body and
   validates the declarable URLs; the app revalidates as defence in depth.

`onLinkTap` repeats the same validation. A safe URI is opened with
`launchUrl(mode: LaunchMode.externalApplication)`. A `false` result or an exception is logged through
`LogService` without the URL, and the screen is not affected. The container carries the
`welcomeMessageLabel` semantics label.

## 5. UX on login

`LoginScreen.initState` reads the provider and calls `load()` without awaiting it; the form is
interactive immediately. The build watches the provider and inserts `WelcomeMessageView` after
`branding.description` and before the host field, only when the loaded message has a body. There is
no spinner and no reserved gap: while loading, on error or when the message is empty the widget tree
is unchanged from the previous layer. A rebuild does not fetch again because the provider caches the
success.

## 6. Copy

`lib/l10n/app_en.arb` and `lib/l10n/app_es.arb` add `welcomeMessageLabel` with a description. The
greeting text itself is server content and is never duplicated in ARB. No error copy is visible
because a failed fetch silently renders nothing.

## 7. Acceptance

1. A null, empty or whitespace body renders nothing and leaves no gap on login.
2. `GET /api/welcome-message` is sent without an `Authorization` header and the response is parsed
   into `body` and `variables`.
3. A second `load()` after success sends no request; `load(force: true)` sends exactly one more.
4. Three concurrent `load()` calls send one request and all complete.
5. A `500` or invalid JSON stores `error`, does not throw and does not block login; a later `load()`
   retries.
6. `{name}` is replaced by the variable name; an undeclared `{name}` stays literal.
7. A variable with an `http(s)` URL renders an external link; a `/path` resolves against the host and
   opens externally; a variable without a safe URL renders as text.
8. `javascript:`, `data:`, `file:`, `//host` and credential-bearing URLs never reach `launchUrl`.
9. A launcher that returns `false` or throws does not crash the screen.
10. The view exposes the `welcomeMessageLabel` semantics label.

## 8. Central files

| Area | Files |
|---|---|
| Model | `lib/models/welcome_message.dart`, `lib/models/models.dart` |
| Provider | `lib/providers/welcome_message_provider.dart`, `lib/providers/providers.dart`, `lib/app_providers.dart` |
| View | `lib/ui/widgets/welcome_message_view.dart`, `lib/ui/widgets/widgets.dart` |
| Login | `lib/ui/screens/login.dart` |
| Copy | `lib/l10n/app_en.arb`, `lib/l10n/app_es.arb` |
| Tests | `test/models/welcome_message_test.dart`, `test/providers/welcome_message_provider_test.dart`, `test/ui/widgets/welcome_message_view_test.dart` |

The layer consumes `web main` @ `88e0cf300` as recorded in [`../api-contract.md`](../api-contract.md)
§6. It adds no backend item and no `web` change.
