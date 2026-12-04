---
description: Layer 9 of the app stack - radio stations play straight from the URL the server sends, now-playing metadata polled at the server's 15-second cache window, permission-gated edit and publish, and no server-side audio proxy.
---

# Layer 9 — Radio from the station host (`feat/radio-direct`)

`feat/radio-direct` makes the radio player stream `station.url` directly. The layer removes the old
audio proxy and token from the playback path, parses the full radio resource including
`homepage_url`, `stream_origins` and `created_at`, keeps the now-playing poll inside the server's
cache window and hides edit, delete and publish behind the permissions the server sends.

**Commit:** `feat: play radio straight from the station host`
**Anchor:** `feat/radio-direct`
**Parent:** `feat/welcome-message`

## 1. Need

Radio stations point at an external Icecast/Shoutcast stream. Routing that stream through the app's
host was an assumption from an older server contract: the backend registers no proxy and no
`stream-url` endpoint, so the old
`${host}/radio/stream/{id}?t=${audioToken}` path was a guaranteed failure. The station URL is the
only playable source the server exposes, and it needs no authentication.

The website also grows the resource with `homepage_url`, `stream_origins` and `created_at`. The app
ignores them for playback but must not drop them when it parses, re-emits or merges a station.
Publishing (`is_public`) is a verified-only action; station editing and deletion follow the
per-resource `permissions` object.

This layer sends `station.url` to the player. A plain `http://` station is completed by layer 12: an
`ICY <code>` status line is normalized through a loopback relay and Android allows cleartext through a
Network Security Config. There is still no server-side proxy and no mixed-content workaround; the app
is Android-only.

## 2. Contract

`RadioStationResource` from `web main` @ `88e0cf300`, recorded in
[`../api-contract.md`](../api-contract.md) §8:

```text
{ type, id, name, url, homepage_url, logo, description, is_public, created_at,
  stream_origins[], favorite, permissions { edit, delete } }
```

| Method | Endpoint | Request | Response |
|---|---|---|---|
| GET | `/api/radio/stations` | — | Flat array of `RadioStationResource`. |
| GET | `/api/radio/stations/{id}/now-playing` | — | `{ stream_title: string|null, updated_at: string|null }` |
| PUT | `/api/radio/stations/{id}` | `name`, `url` (required), `is_public`, `homepage_url` | Updated resource. |

- There is **no proxy**. `/api/radio/stream/{id}` and
  `/api/radio/stations/{id}/stream-url` are not registered and answer `404`.
- `station.url` is absolute `http(s)` and is fetched by the player without the API token. An `https`
  URL is opened verbatim; an `http` URL is served through the loopback relay of layer 12.
- Creating an `http://` station over an `https` API request depends on backend item C7; the mixed-content
  rejection in `web` still blocks it until that layer is deployed.
- `now-playing` may answer `{ null, null }`. The first request triggers an ICY probe on the server
  that can take up to 5 seconds; the payload is cached for 15 seconds.
- Changing `is_public` requires a verified account. `permissions.edit` and `permissions.delete`
  decide whether the actions exist at all.

## 3. Model

`RadioStation` lives in `lib/models/radio_station.dart` and gains:

| Field | JSON | Parsing |
|---|---|---|
| `homepageUrl` | `homepage_url` | String or `null`; any other type becomes `null`. |
| `streamOrigins` | `stream_origins` | `List<String>`; `null`, a non-list or a list with non-string entries is tolerated and yields only the strings (empty when nothing valid). |
| `createdAt` | `created_at` | `DateTime.tryParse` of a string, otherwise `null`. |

Constructor parameters are optional so existing call sites keep compiling. `toJson()` emits the
whole resource (`type: radio-stations`, permissions included) and `merge(remote)` copies every field
so a refreshed station never loses the new ones. `RadioStation.fake()` is unchanged.

## 4. Direct playback

`RadioPlayerProvider.play(station)` resolves the stream source before it pauses the queue or enters
radio mode:

1. `resolveStreamUrl(station)` rejects anything that is not an absolute `http(s)` URL with a host by
   throwing `RadioStreamException`.
2. Otherwise it returns `station.url` verbatim: no host rewrite, no `/radio/stream/`, no `?t=`.
3. `setUrl` receives that string, or the loopback URL that layer 12 derives from it for `http`.

Layer 12 wraps step 3 in `resolvePlaybackUrl(station)`: `https` keeps the station URL, `http` starts
the loopback relay and hands `just_audio` a `127.0.0.1` URL, and a relay that cannot start falls back
to the direct URL. The relay rewrites only the legacy `ICY <code>` status line and forwards headers
and body untouched; it is local RAM and not a server proxy. It never handles `https`, never speaks
TLS and never accepts a destination from the request path.

An invalid URL leaves the current queue and the radio state untouched. The card and the action
sheet check `isPlayableUrl` before starting a station and show `radioInvalidUrl` while the sheet is
still open; the radio list catches `RadioStreamException` from `play` and shows the same copy. The
buffering/loading/error handling, `enterRadioMode`, `exitRadioMode`, `stop()` and the media session
(`mediaItemForStation`) are unchanged.

Android permits cleartext for station hosts through
`android/app/src/main/res/xml/network_security_config.xml`: `base-config` allows HTTP and the
`zap.ar` `domain-config` denies it, so the API host never degrades. `usesCleartextTraffic` is not used.
The app is Android-only: there is no web or iOS distribution and no browser mixed-content promise.

## 5. Now-playing

- The poll runs only after the stream starts and only while the station is current. It is a
  `Timer.periodic` at `nowPlayingPollInterval` (15 seconds), matching the server cache.
- `streamTitleFromResponse` reads a map and accepts only a non-blank string; a missing key, `null`,
  a blank string or any other type is `null` and clears the previous title.
- A successful response with a different title updates `_streamTitle`, re-emits the OS media item
  and notifies listeners; an unchanged title does nothing.
- A network or decode failure keeps the current title, never pauses or stops the audio, and logs one
  `LogService.debug` line per failure streak. The next success resets the streak.
- `LogService` redacts secrets; no token or full URL is passed to it.

`RadioStationProvider.getNowPlaying` remains a thin accessor to the same endpoint; the player keeps
its own subscription so it can cancel it with the playback lifecycle.

## 6. Permissions and publishing

- `RadioStationActionSheet` renders Edit only when `canEdit` and Delete only when `canDelete`. No
  action is rendered disabled.
- The edit sheet exists and is reused. Its public toggle renders only when `station.canEdit` and the
  signed-in account `isVerified`; the PUT still sends `name`, `url`, `is_public` (and the
  description the form already had). An unverified account keeps the station's current value and
  never sees the control, so the server-side `verified` rule is never hit by the app.
- `is_public` is visible without inventing filters: the station card shows a `radioPublic` label and
  the action sheet repeats it. The list still shows exactly what `GET /api/radio/stations` returns.

## 7. UI states

| State | What renders |
|---|---|
| Idle | Station card with logo/name/optional description and the public label when `is_public`. |
| Loading | Player shows the buffering indicator; the list keeps the card tappable with the Stop action. |
| Playing | Now-playing screen shows `radioLive`, the stream title when known and the station name as artist. |
| No metadata | `{ null, null }` leaves the station name as the title; the previous title is cleared. |
| Invalid URL | `radioInvalidUrl` overlay; the player is never asked to load it. |
| No permission | Edit and Delete are absent from the action sheet. |
| Unverified account | The public toggle is absent from the edit sheet. |
| Error on play | The player rolls back radio state and the list shows the existing play error. |

## 8. No downloads

Radio stations are streamed only. They are not `Playable`s, carry no download action, are not
offered from the action sheet and never appear in Downloaded. This layer adds no download path.

## 9. Copy

`lib/l10n/app_en.arb` and `lib/l10n/app_es.arb` add `radioInvalidUrl`, `radioPublic` and
`radioLive`, each with its `@` description. No new user-visible string is hard-coded; the rest of the
upstream radio copy is completed by layer 10.

## 10. Acceptance

1. `RadioStation.fromJson` reads `homepage_url`, `stream_origins` and `created_at`; `null` or a
   malformed `stream_origins` yields `[]`.
2. `toJson` round-trips every field and `merge` replaces the local station with the remote one.
3. Playing an `https` station calls `setUrl` with exactly `station.url`; playing an `http` station
   calls it with a `127.0.0.1` relay URL that contains `/s/` and a token. Neither string contains
   `/radio/stream/` or `t=`.
4. A station whose URL is not absolute `http(s)` throws `RadioStreamException` before any player
   call, and the card, action sheet and radio list show `radioInvalidUrl` instead.
5. Buffering, loading, stop and media-session behavior are unchanged; switching to queue playback
   stops radio.
6. The now-playing poll runs every 15 seconds, parses `{ stream_title, updated_at }`, clears the
   title on `null` and survives a failed request without stopping audio or logging per poll.
7. Edit and Delete are absent without `permissions.edit`/`permissions.delete`; no disabled buttons.
8. The public toggle is absent unless the station is editable and the account is verified; saving a
   published station sends `is_public: true`.
9. A public station shows `radioPublic` on its card and in the action sheet.
10. Radio offers no download and never appears in Downloaded.
11. A legacy `http` station plays through the loopback relay even when the upstream sends
    `ICY 200 OK`; the manifest declares the network security config, `base-config` allows cleartext and
    `zap.ar` does not.

## 11. Central files

| Area | Files |
|---|---|
| Model | `lib/models/radio_station.dart` |
| Playback | `lib/providers/radio_player_provider.dart`, `lib/exceptions/radio_stream_exception.dart`, `lib/exceptions/exceptions.dart` |
| Stations | `lib/providers/radio_station_provider.dart`, `lib/ui/screens/radio_stations.dart` |
| Actions | `lib/ui/screens/radio_station_action_sheet.dart`, `lib/ui/screens/edit_radio_station_sheet.dart`, `lib/ui/widgets/radio_station_card.dart`, `lib/ui/screens/radio_now_playing.dart` |
| Copy | `lib/l10n/app_en.arb`, `lib/l10n/app_es.arb` |
| Playback follow-up (layer 12) | `lib/services/icy_relay.dart`, `lib/services/icy_relay_io.dart`, `lib/services/icy_relay_stub.dart`, `lib/providers/radio_player_provider.dart` |
| Android cleartext (layer 12) | `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/res/xml/network_security_config.xml` |
| Tests | `test/models/radio_station_test.dart`, `test/providers/radio_player_provider_test.dart`, `test/services/icy_relay_test.dart`, `test/ui/screens/edit_radio_station_sheet_test.dart`, `test/ui/screens/radio_station_action_sheet_test.dart`, `test/ui/widgets/radio_station_card_test.dart` |

The layer consumes `web main` @ `88e0cf300` as recorded in
[`../api-contract.md`](../api-contract.md) §8. It adds no backend item and no `web` change. Public
`http` stations over an `https` request are backend item C7, consumed by layer 12.
