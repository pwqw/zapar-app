---
description: Layer 1 of the app stack - the redacted local LogService, its API and audio hooks, the in-app log screen and the five-tap entry point.
---

# Layer 1 — Local diagnostics (`feat/logging`)

`feat/logging` adds a local, redacted diagnostics buffer and the screen that reads it. It does not
send anything to the backend and it does not change playback or request behavior: it only observes the
failures both layers already handle.

**Commit:** `feat: keep a redacted local diagnostics log`
**Anchor:** `feat/logging`
**Parent:** `base/zapar`

## 1. Need

A user can hit a failed request or a playback error that the app recovers from silently. Without a log
there is nothing to copy when the failure is reported, and the network layer already has a hook
(`apiLogSink`) with no consumer. The diagnostic log must stay on the device, must never retain a
credential and must be reachable without a permanent developer button.

## 2. Scope

- `lib/services/log_service.dart`: `LogLevel`, `LogEntry` and the `LogService.instance` singleton.
- A bounded in-memory buffer of 500 entries; the oldest entry is dropped first.
- `debug`, `info`, `warning`, `error` and `add`, with optional error and stack trace.
- `redact`, `export`, `clear` and a test-only reset.
- The API client hook in `lib/main.dart` and the audio hooks in `lib/audio_handler_io.dart`.
- `lib/ui/screens/log_screen.dart`, its route and the five-tap entry on the login logo.
- ES/EN copy for the screen.

Out of scope: persistence, file export, sharing, remote upload, a permanent settings entry, changes to
the API contract or to playback behavior.

## 3. API

None. The layer reads no endpoint and writes no server state. The app keeps calling the same
`lib/utils/api_request.dart` client; the layer only assigns its existing `apiLogSink`.

## 4. UX

- The login logo opens the screen after five consecutive taps. There is no visible button and no
  second entry point.
- The screen shows the entries oldest first with `HH:mm:ss`, the level in its token color, the
  message, the error and an expandable stack trace.
- Copy puts the whole redacted report on the clipboard and confirms it.
- Clear asks for confirmation and then empties the buffer.
- An empty buffer shows the localized empty state.

| Token | Level |
|---|---|
| `Colors.white54` | debug |
| `AppColors.text` | info |
| `Colors.amber` | warning |
| `AppColors.red` | error |

## 5. Copy

| Key | English | Spanish |
|---|---|---|
| `logScreenTitle` | Logs | Registros |
| `logScreenEmpty` | No log entries yet. | Todavía no hay registros. |
| `logScreenCopy` | Copy logs | Copiar registros |
| `logScreenCopied` | Logs copied | Registros copiados |
| `logScreenClear` | Clear logs | Limpiar registros |
| `logScreenClearTitle` | Clear logs? | ¿Limpiar registros? |
| `logScreenClearMessage` | This removes every log entry from this device. | Esto elimina todos los registros de este dispositivo. |
| `logScreenClearConfirm` | Clear | Limpiar |
| `logScreenCancel` | Cancel | Cancelar |
| `logScreenErrorDetails` | Error details | Detalles del error |

## 6. Acceptance criteria

- The buffer never exceeds 500 entries and `entries` is unmodifiable and chronological.
- `redact` removes `Authorization: Bearer …`, any `eyJ…` JWT and the values of `token`, `api_token`,
  `audio_token`, `audio-token`, `id_token`, `password` and `authorization` (case-insensitive) while
  leaving the rest of the message and ordinary URLs intact.
- `export` returns ISO timestamps, level, message, error and stack with the same redaction.
- `apiLogSink` is assigned before audio initialization and writes through `LogService.instance.error`.
- Playback stream errors, failed source loads and queue restore failures reach the log.
- Five taps on the login logo push `/logs`; the route is registered in `AppRouter.routes`.
- The empty state, one entry and the confirmed clear are covered by widget tests.
- `dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test` and the web build
  are green in CI.

## 7. Declared centrals

- `lib/main.dart`: assigns `apiLogSink`.
- `lib/utils/api_request.dart`: existing hook, contract unchanged.
- `lib/audio_handler_io.dart`: logs the errors it already catches; playback logic unchanged.
- `lib/router.dart`: registers `LogScreen.routeName`.
- `lib/ui/screens/screens.dart`: exports the screen.
- `lib/ui/screens/login.dart`: five-tap detector on the logo.
- `lib/l10n/app_en.arb`, `lib/l10n/app_es.arb`: the ten keys above.

## 8. Related pages

- [`00-base.md`](00-base.md): the seams this layer consumes.
- [`../delivery.md`](../delivery.md): the layer order and gates.
- [`../workflow.md`](../workflow.md): one commit per layer.
- [`../testing.md`](../testing.md): the gates and the CI-only environments.
