---
description: The contract for a Zapar app layer - Flutter layout, declared seams, the delta rule and what belongs in the base instead of a feature layer.
---

# Feature layers and seams

An app layer is one product capability, delivered by one commit with one `feat/*` anchor. Unlike the
backend, Flutter has no module registry: a layer is a set of screens, providers, models and utilities
in the upstream tree, plus its page and its declared delta. The base layer holds the composition
roots; later layers extend them without replacing the upstream architecture.

## 1. What a layer owns

A layer owns the files it introduces and the behavior it changes. Typical layout:

```text
lib/
+-- providers/<capability>_provider.dart      state and API orchestration
+-- models/<capability>*.dart                 hand-written models
+-- ui/screens/<capability>/                   screens and widgets
+-- ui/widgets/<capability>*.dart             reusable widgets
+-- utils/<capability>*.dart                  pure helpers
test/
+-- providers/<capability>_provider_test.dart
+-- ui/screens/<capability>_test.dart
docs/zapar/features/NN-<slug>.md              the layer page
```

A layer may also edit a shared file when the page declares it and the delta is reviewed. The common
ones are `lib/app_providers.dart`, `lib/router.dart`, `lib/constants/colors.dart`,
`lib/constants/strings.dart`, `lib/utils/api_request.dart`, `lib/l10n/` and `lib/ui/theme_data.dart`.

## 2. Declared seams

Layer 0 exposes the seams every later layer uses. A seam is a contract, not a screen: a layer may
extend it, but a new seam belongs in `base/zapar` before a feature consumes it.

| Seam | File | What a layer may do with it |
|---|---|---|
| API client | `lib/utils/api_request.dart` | Add a call through the injected client; never call `http` directly. |
| Logging | `lib/services/log_service.dart` and the hook in `api_request` | Emit a redacted record; layer 1 implements the service and the screen. |
| Providers | `lib/app_providers.dart` | Register a provider or a `ChangeNotifier`; do not build a private tree in a widget. |
| Platform | `lib/utils/platform_compat.dart` | Ask `isIOS`/`isAndroid`/`isWeb`; no new `dart:io` import in shared code. |
| Localization | `lib/l10n/` + `l10n.yaml` | Add ARB keys; the base seeds `tabHome`, `tabSearch`, `tabLibrary`. |
| Audio | `lib/audio_handler.dart` (native), `lib/audio_handler_stub.dart` (web) | Use the handler; web stays a no-op stub. |
| Theme tokens | `lib/constants/colors.dart`, `lib/ui/theme_data.dart` | Add or consume a token; no hardcoded hex in a widget. |
| Router | `lib/router.dart` | Register a screen or a route-state transition. |
| Feature flags | `lib/utils/features.dart` and the data provider | Read a `/api/data` flag; never gate on `X-Api-Version`. |
| Identity | `android/app/build.gradle`, `ios/Runner.xcodeproj` | Consume `ar.zap.app`; never change the package. |

## 3. The declared delta

`layers.json` and `layers.upstream.json` are the machine record; the layer page is the human record.
A layer declares:

- the need and the measurable acceptance criteria;
- the endpoints and fields it consumes, with the `web main` SHA from `api-contract.md`;
- every shared file it touches and why;
- the copy in both languages;
- the tests that prove each branch;
- the screenshots or CI job that proves the UI, when the layer has one.

An undeclared edit to a composition root is a defect, even when the code works. A declared edit is
normal in a cumulative stack: order decides, not exclusion.

## 4. Base versus feature

| Put it in `base/zapar` when… | Put it in a `feat/*` layer when… |
|---|---|
| It is a seam with no consumer yet. | It is a user-visible capability. |
| It is identity, build, CI, guards or the docs corpus. | It is a screen, a provider or a product flow. |
| Every later layer must see the contract. | It can be described by one layer page and one commit. |
| It replaces a `dart:io` dependency for the web build. | It depends on a backend item declared in `backend-gaps.md`. |

`base/zapar` is the single declared exception to the dependency rule: it touches files in every area
because it creates the seams, but it is not a complete product. Only the tip is.

## 5. Rules for a new layer

1. **Need first.** Write the page and the acceptance criteria before the code. No code copied from
   `dev-web` or the old mobile branch.
2. **Upstream first.** Fetch and compare; if upstream already covers the need, keep it and mark the
   layer `upstreamed` instead of rewriting Koel's UX.
3. **One commit.** The review diff is `git diff <anchor>~1..<anchor>`; the tip tree is the product.
4. **No server logic.** ACL, moderation, consent, branding settings and share metadata are backend
   concerns.
5. **Blocked does not merge.** If a backend item is missing, wait or keep the UI behind a flag; never
   invent an endpoint or dead code.
6. **No restyling of upstream.** Adapt tokens and branding on new screens; do not redesign the Koel
   shell.
7. **Strings in ARB, colors by token, hosts by constant.** No literal copy, hex or `https://zap.ar`
   scattered through a widget.
8. **Tests per branch and call site.** Regenerate mocks; do not edit them; no comments in tests.
9. **Full gates.** `dart format`, `flutter analyze`, `flutter test`, `flutter build web`, guards; the
   Android build in CI.

## 6. What each layer adds

| Layer | Main new area | Shared files it may declare |
|---|---|---|
| `feat/logging` | `lib/services/log_service.dart`, `lib/ui/screens/logs/` | `api_request`, `app_providers`, `router`, `constants/strings` |
| `feat/branding` | `assets/`, `web/`, `android/`, `ios/` | `constants/colors`, `ui/theme_data`, `constants/strings`, `ui/app` |
| `feat/legal-consent` | `lib/providers/consent_provider.dart`, consent screens | `app_providers`, `router`, `api_request`, `l10n` |
| `feat/anonymous-sessions` | anonymous provider and entry point | `app_providers`, `router`, `auth_provider`, `l10n` |
| `feat/google-sso` | Google sign-in service and consent screen | `auth_provider`, `app_providers`, `router`, `constants/strings` |
| `feat/roles-visibility` | permission mapping and gates | `auth_provider`, `data_provider`, screens that hide actions |
| `feat/my-songs` | my-songs provider, screen and summary | `app_providers`, `router`, `l10n` |
| `feat/welcome-message` | welcome provider and login banner | `auth_provider`, login screen, `l10n` |
| `feat/radio-direct` | radio provider and now-playing | `radio_station_provider`, `router`, `api_request` |
| `feat/i18n-coverage` | ARB audit and language selector | all screens with literal copy, `l10n` |
| `feat/screenshots` | `integration_test/`, workflows | `.github/workflows/screenshots.yml` |
| `feat/serverless-playback` | ICY relay, raw playback and download, Android network security config | `radio_player_provider`, `song`, `data_provider`, `download_provider`, `android/` |
| `feat/trust-safety` | report sheet, explicit badge, moderation state (backlog, not built) | content widgets, `api_request`, `l10n` |

The table is a map, not a permission list: the layer page names the exact files and the reason.

## 7. Related pages

- [`mapping.md`](mapping.md): area ownership and upstream conflicts.
- [`workflow.md`](workflow.md): how a layer is rewritten and replayed.
- [`testing.md`](testing.md): the gates a layer must pass.
- [`api-contract.md`](api-contract.md): the fields a layer may consume.
