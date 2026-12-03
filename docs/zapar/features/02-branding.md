---
description: Layer 2 of the app stack - the Zapar name, palette, launcher icons, splash, PWA identity and the branding provider that feeds the login and app title.
---

# Layer 2 — Branding (`feat/branding`)

`feat/branding` puts the Zapar identity on every surface upstream already renders. It does not
restyle the UX: the screens, navigation and widgets keep their structure and only read the new name,
palette and optional server branding.

**Commit:** `feat: brand the app as Zapar`
**Anchor:** `feat/branding`
**Parent:** `feat/logging`

## 1. Need

The fork still showed the upstream name in the launcher, the iOS bundle, the login placeholders, the
app title and the PWA. The upstream palette (purple and pink) and launcher art were also still in the
bundle. The product needs one identity: `Zapar`, `#181818` canvas, `#19D163` accent, Zapar icons and a
splash that matches the first Flutter frame. The backend already exposes an optional branding identity,
so a deployment can override the name, logo and accent without a new app build.

## 2. Scope

- `AppStrings.appName` is `Zapar`; Android, iOS and the web manifest carry the same display name.
- The full token palette in `lib/constants/colors.dart` and a dark theme built only from tokens.
- `GradientDecoratedContainer` becomes a black to dark-green gradient; the mini player, form sheets,
  action sheets, headers, login and QR button use the tokens instead of the upstream purple.
- Android launcher, round icon and splash at every density; iOS app icons, launch images and launch
  screen; the existing PWA icons are verified.
- `BrandingIdentity` and `BrandingProvider`, registered once and loaded without blocking startup.
- Login logo, title and subtitle read the provider with a local fallback; the app title follows the
  provider.
- `assets/images/logo.png` (and its 2x/3x variants) and the default fallback art are the Zapar
  mark.

Out of scope: layout changes, new screens, copy beyond the branding strings, the notification channel
(it already uses the Zapar channel), the API contract and server-side branding settings.

## 3. API

`GET /api/settings/branding-identity`

| Field | Type | Use |
|---|---|---|
| `name` | `string?` | Login and app title. |
| `description` | `string?` | Login subtitle. |
| `logo` | `string?` | Login logo (network image). |
| `cover` | `string?` | Reserved for cover artwork. |
| `favicon` | `string?` | Web favicon. |
| `share_image` | `string?` | Share preview. |
| `accent_color` | `string?` | Optional accent override. |
| `has_custom` | `map<string, bool>` | Which images the server customized. |

The model also accepts `shareImage`, `accentColor` and `hasCustom` for forward compatibility. Every
field is optional: an absent, empty or wrongly typed value becomes `null` (or an empty map), and a
request error leaves `identity = null`. The app never blocks startup on this request and never falls
back to a package id change.

## 4. UX

- The login shows the provider logo when `logo` is present; while it loads, or if the request fails,
  the bundled `assets/images/logo.png` is used, so the screen works offline.
- The login title is `displayName` and the subtitle is `description` when the server sends one.
- The app title in the task switcher is `displayName`.
- Five taps on the logo still open the diagnostic log.
- The canvas is the `#181818` to `#0B3A21` gradient; the highlight (`#19D163`) is used for primary
  actions, sliders, the mini-player progress and focus rings. Text on the highlight uses
  `AppColors.onHighlight` for AA contrast.
- The launcher, splash and PWA show the same Zapar tree mark at every density.

## 5. Copy

| Key | English | Spanish |
|---|---|---|
| `AppStrings.appName` | Zapar | Zapar |
| Login host hint | `https://zap.ar` | `https://zap.ar` |
| Login email hint | `you@zap.ar` | `you@zap.ar` |
| Login title | server `name`, else `Zapar` | server `name`, else `Zapar` |
| Login subtitle | server `description` | server `description` |

The remaining login labels (`Host`, `Email`, `Password`, `Log In`) keep their upstream copy until
layer 10 localizes the app.

## 6. Acceptance criteria

- `grep -rn "Koel" lib android/app/src/main/AndroidManifest.xml ios/Runner/Info.plist` returns only
  internal ids and comments; no visible string contains `Koel` or `koel.music`.
- `AppColors.background`/`black` are `#181818`, `highlight` is `#19D163`, `highlightAccent` is
  `#14A84F`, `red` is `#BF2043`, `blue` is `#0191F7` and `warning`/`danger` are `#C34848`.
- `themeData` uses `AppColors.background` for the canvas and `ColorScheme.surface`, `highlight` for
  `primary` and the primary button, and `onHighlight` for its foreground; no loose hex remains in the
  theme.
- `onHighlight` over `highlight` meets WCAG AA for normal text (at least 4.5:1), and `text` over
  `background` does as well.
- Android has `48/72/96/144/192` launcher and round icons plus a splash at `96/144/192/288/384`, all
  generated from the Zapar mark, and both launch backgrounds use `#181818`.
- iOS has all icon sizes declared in `AppIcon.appiconset/Contents.json`, opaque PNGs, the launch images
  and a `#181818` launch screen.
- `web/manifest.json` keeps `theme_color: #19D163` and `background_color: #181818`; `web/index.html`
  matches; the four PWA icons are the Zapar mark.
- `BrandingProvider.load()` parses the endpoint, notifies once, never throws and keeps the fallback
  name when the response is 4xx, 5xx or invalid JSON; concurrent calls issue one request.
- `test/models/branding_identity_test.dart`, `test/providers/branding_provider_test.dart` and
  `test/ui/theme_test.dart` pass.
- `dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test` and the web build
  are green in CI.

## 7. Declared centrals

- `lib/constants/colors.dart`: the complete token palette.
- `lib/ui/theme_data.dart`: dark `ColorScheme`, app bar, buttons, inputs, snackbars, Cupertino theme.
- `lib/ui/widgets/gradient_decorated_container.dart`: token gradient.
- `lib/ui/widgets/mini_player.dart`, `lib/ui/widgets/form_sheet.dart`,
  `lib/ui/widgets/qr_login_button.dart`, `lib/ui/screens/playable_action_sheet.dart`: token colors.
- `lib/ui/widgets/app_bar.dart`, `lib/ui/widgets/playable_list_header.dart`: header scrim and pill
  tokens instead of the upstream purple.
- `lib/models/branding_identity.dart`, `lib/providers/branding_provider.dart`,
  `lib/app_providers.dart`, `lib/providers/providers.dart`, `lib/models/models.dart`.
- `lib/ui/screens/login.dart`: provider load, logo fallback, title/subtitle and Zapar hints.
- `lib/ui/screens/initial.dart`: provider load for every cold start, before routing.
- `lib/ui/app.dart`: app title from the provider.
- `lib/constants/strings.dart`: `appName`.
- `AndroidManifest.xml`, `res/values/colors.xml`, `res/drawable*/launch_background.xml`,
  `res/drawable-*/splash.png`, `res/mipmap-*/ic_launcher*.png`.
- `ios/Runner/Info.plist`, `ios/Runner.xcodeproj/project.pbxproj`,
  `ios/Runner/Assets.xcassets/AppIcon.appiconset`, `LaunchImage.imageset`,
  `ios/Runner/Base.lproj/LaunchScreen.storyboard`.
- `assets/images/logo.png`, `2.0x/logo.png`, `3.0x/logo.png`, `background.webp`,
  `default-image.webp` (the fallback art is the Zapar mark, not the upstream crow).
- `web/index.html`, `web/manifest.json`.
- `pubspec.yaml`: description only; dependencies unchanged.

## 8. Related pages

- [`00-base.md`](00-base.md): the identity and platform seams this layer completes.
- [`01-logging.md`](01-logging.md): the previous layer and the five-tap log entry.
- [`../api-contract.md`](../api-contract.md): the branding endpoint shape.
- [`../delivery.md`](../delivery.md): layer order and gates.
- [`../mapping.md`](../mapping.md): ownership of the palette, icons and web shell.
