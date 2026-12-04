---
description: Layer 12 of the app stack - raw file playback, a loopback relay that normalizes legacy ICY status lines for http radio, an Android network security config for dynamic station hosts, and the deliberate removal of the transcode flag.
---

# Layer 12 — Playback without the server in the path (`feat/serverless-playback`)

`feat/serverless-playback` takes the server out of the audio path. Songs always request the stored
file and radio opens the station host directly. Plain `http://` stations go through a loopback relay
that rewrites the legacy `ICY <code>` status line ExoPlayer refuses; `https://` stations play direct.
Android allows cleartext only through a Network Security Config, so the API host stays on TLS, and the
app stops reading `supports_transcoding` altogether.

**Commit:** pending; the layer is one commit at the tip.
**Anchor:** `feat/serverless-playback`
**Parent:** `feat/screenshots`

## 1. Need

Two assumptions from the old contract were still in the app. Songs asked for
`/play/{id}/1/128?t=` when the server advertised transcoding, so every play and every download went
through ffmpeg and changed format and size. Radio went straight to `station.url`, which works for
`https://` but fails on Android for two independent reasons: the manifest only allowed cleartext
through the deprecated `usesCleartextTraffic` attribute, and ExoPlayer's `DefaultHttpDataSource`
rejects the `ICY 200 OK` status line that every SHOUTcast v1 server sends.

The app is Android-only. The server still rejects `http://` stations when the request is secure, which
is always the case against `https://zap.ar`, so the product cannot register the stations it can now
play. The backend side is [`../backend-gaps.md`](../backend-gaps.md) C7.

## 2. What it delivers

| Area | Behavior |
|---|---|
| Song playback | `Song.sourceUrl` is `$host/play/$id?t=${audioToken}`; no transcode segment, no cached URL. |
| Downloads | The stored file is streamed to disk and named with the real extension from `Content-Type`; the whole body is never buffered in RAM. |
| `https` radio | `station.url` is opened verbatim. |
| `http` radio | A loopback relay opens the station and normalizes the status line; the player opens `http://127.0.0.1:<port>/s/<token>/stream`. |
| Android | `network_security_config.xml` permits cleartext in `base-config`, denies it for `zap.ar`; `usesCleartextTraffic` is gone. |
| Transcode flag | `supports_transcoding` is no longer read; `preferences.transcoding` is deleted. |

## 3. The relay

```text
PHONE (everything in RAM, no server involved)
┌──────────────────────────────────────────────────────────────────┐
│ Flutter: RadioPlayerProvider                                     │
│   setUrl('http://127.0.0.1:53124/s/<token>/stream')              │
│        │                                                         │
│        ▼                                                         │
│ just_audio → ExoPlayer → DefaultHttpDataSource   (unmodified)    │
│                              │  TCP 127.0.0.1:<ephemeral port>   │
│                              ▼                                   │
│                   Relay (Dart: ServerSocket + Socket)            │
│                   1. accept, validate token                      │
│                   2. open Socket to the registered origin        │
│                   3. read first line: "ICY 200 OK"               │
│                   4. rewrite it: "HTTP/1.0 200 OK"               │
│                   5. bidirectional pipe, headers untouched       │
└──────────────────────────────┬───────────────────────────────────┘
                               │  TCP/80 (or :8000)
                               ▼
                    ┌─────────────────────────┐
                    │ SHOUTcast v1            │
                    │ ICY 200 OK              │
                    │ audio/mpeg + icy-metaint│
                    └─────────────────────────┘
```

`IcyRelay.start(origin)` binds `InternetAddress.loopbackIPv4` on port `0` and returns the loopback URL,
or `null` when it cannot serve that origin. It performs no network I/O to the origin: a station that is
offline still produces a URL, and the upstream connection happens when the player connects. The token
is 32 lowercase hex characters from `Random.secure()`; any other path or a wrong token is closed
without a response.

The relay opens `GET <origin.path?query> HTTP/1.0` with `Host`, `User-Agent`, `Icy-MetaData: 1`,
`Accept: */*` and `Connection: close`. It reads the response head up to `\r\n\r\n` with a 16 KB cap,
replaces exactly the four-byte `ICY ` prefix of the first line with `HTTP/1.0 `, and forwards every
other header and every body byte untouched, including `icy-metaint`. `ICY 404 Not Found` stays a 404.
A client that closes destroys the upstream socket; an upstream close or error closes the client so
ExoPlayer errors and `just_audio` retries. `stop()` closes the server socket and every live socket,
clears the token and is safe to call twice or while connections are live.

### Why a relay

`just_audio` hardcodes `DefaultHttpDataSource`; it offers no data-source injection. That source parses
the status line as HTTP/1.x and throws `ProtocolException` on `ICY ...`. OkHttp parses ICY, but swapping
it in means forking the plugin. A loopback relay is the smallest fix that keeps the plugin, the player
and the audio handler unmodified.

### Why only `http`

An `https://` origin is valid HTTP and ExoPlayer accepts it directly, so the relay would add a hop
without solving anything. It also refuses to speak TLS: there is no certificate to validate, no
`badCertificateCallback` and no reason to terminate TLS inside the app.

### Threat model

- The listener binds loopback only. It is not reachable from the network.
- The port is ephemeral, not `53124`; the diagram uses a fixed number for readability.
- The destination is fixed in memory by `start(origin)`. The request path carries a token, never a URL
  or a query, so a client cannot point the relay at an arbitrary host.
- At most `maxConnections` (2) concurrent client sockets; excess connections are destroyed immediately.
- Redirects are followed up to 5 hops, resolving relative `Location` values against the current
  origin. Every hop target must pass the public-address check: `localhost`, `*.local`, loopback,
  private, link-local, carrier-grade NAT, unspecified, multicast and IPv6 ULA addresses are rejected.
  The check resolves names with `InternetAddress.lookup` and rejects on the first forbidden address.
- TLS keeps the platform defaults. The guard fails any `badCertificateCallback` under `lib/`.

### Timeouts

Connect timeout is 10 seconds. After the first byte there is **no idle timeout**: a paused player stops
reading its socket, and TCP backpressure is normal, so an inactivity timer would kill a stream that the
user intends to resume. What bounds a connection instead is the connect timeout plus an absolute
lifetime cap of 12 hours, after which both sockets close and the player reconnects through its normal
retry path.

## 4. Network Security Config

Station hosts are user-supplied and change at runtime, so they cannot be allowlisted per domain.
`android/app/src/main/res/xml/network_security_config.xml` therefore permits cleartext in
`base-config` with the system trust anchors, and denies it for `zap.ar` with `includeSubdomains` in a
`domain-config`. The API host can never degrade to HTTP through this app.

`android:usesCleartextTraffic="true"` is removed from `AndroidManifest.xml` because it is deprecated
and cannot express a per-domain exception; the manifest declares
`android:networkSecurityConfig="@xml/network_security_config"` instead. There is a single
configuration, with no debug override and no separate debug variant. `scripts/guards/android-network-guard.mjs`
fails when the deprecated attribute returns, when the reference or the file is missing, when
`base-config` does not permit cleartext or trust the system store, when the `zap.ar` denial disappears,
when `lib/` uses `badCertificateCallback`, or when `ios/Runner/Info.plist` enables
`NSAllowsArbitraryLoads`.

## 5. Raw playback

`Song.sourceUrl` is the stored file, not a transcode segment:

```dart
// Zapar divergence from upstream: the stored file is served as-is and the
// app never requests a transcode. Reintroducing `supports_transcoding`
// requires the same change in `DownloadProvider` and in the download
// extension logic.
return Uri.encodeFull('$host/play/$id?t=${preferences.audioToken}');
```

The old `_cachedSourceUrl` field is gone: it cached the URL forever and would have served a stale token
or host. `DownloadProvider` downloads the same URL, streams the body to a `.part` file, checks the
status code, derives the extension from `Content-Type` (`audio/flac` → `.flac`, `audio/ogg` → `.ogg`,
`audio/opus` → `.opus`, `audio/mpeg` → `.mp3`, `audio/mp4`/`audio/aac`/`audio/x-m4a` → `.m4a`,
`audio/wav`/`audio/x-wav` → `.wav`), and renames it into place.

The transcode flag is deleted on purpose:

```dart
// Zapar divergence from upstream: `supports_transcoding` is intentionally
// not read. Playback always requests the stored file (see `Song.sourceUrl`).
```

`DataProvider` no longer writes `AppState['app','transcoding']` and `preferences.transcoding` is
removed. The backend may keep advertising `supports_transcoding` in `/api/data`; the app ignores it.
`GET /play/{id}?t=` must return the stored bytes with the real `Content-Type`, `Accept-Ranges: bytes`
and `Range` support, which is backend item C7.

## 6. Files

| Area | Files |
|---|---|
| Relay | `lib/services/icy_relay.dart`, `lib/services/icy_relay_io.dart`, `lib/services/icy_relay_stub.dart` |
| Radio | `lib/providers/radio_player_provider.dart` |
| Songs | `lib/models/song.dart`, `lib/providers/data_provider.dart`, `lib/utils/preferences.dart` |
| Downloads | `lib/providers/download_provider.dart`, `lib/services/download_storage.dart`, `lib/services/download_storage_io.dart`, `lib/services/download_storage_web.dart`, `lib/exceptions/download_exception.dart`, `lib/exceptions/exceptions.dart` |
| Android | `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/res/xml/network_security_config.xml` |
| Guards | `scripts/guards/android-network-guard.mjs`, `scripts/guards/android-network-guard.test.mjs`, `package.json`, `Makefile` |
| Tests | `test/services/icy_relay_test.dart`, `test/providers/radio_player_provider_test.dart`, `test/models/song_test.dart`, `test/providers/data_provider_test.dart`, `test/services/download_storage_test.dart`, `test/providers/download_provider_test.dart` |
| Docs | this page, [`../backend-gaps.md`](../backend-gaps.md), [`../api-contract.md`](../api-contract.md), [`09-radio-direct.md`](09-radio-direct.md) and the stack bookkeeping |

`icy_relay.dart` only re-exports the IO peer or the stub, so `dart:io` never enters shared code. The
stub returns `null` from `start()` and does nothing on `stop()`, which keeps `flutter build web`
green.

## 7. Tests

- Relay: ICY 200 becomes `HTTP/1.0 200 OK` with identical body bytes; a well-formed HTTP status line is
  forwarded unmodified; ICY 404 stays 404; a wrong path or token is closed without a response; a third
  concurrent connection is refused while two still work; a redirect to loopback is rejected; a
  self-redirect loop gives up after 5 hops; an upstream close ends the client stream.
- Provider: `https` returns the station URL unchanged; `http` returns a `127.0.0.1` URL with `/s/` and a
  token and never the station host; `resolveStreamUrl` keeps its previous behavior.
- Songs: `sourceUrl` matches `/play/<id>?t=` for both server flag values and never contains
  `/transcode` or `/1/128`.
- Data: `AppState['app','transcoding']` is never set, including the legacy `transcoding` key.
- Downloads: a non-200 response leaves no file; the extension follows `Content-Type`; a missing file is
  not listed.
- Guards: `node --test scripts/guards/android-network-guard.test.mjs` covers the green fixture and
  every red case.

## 8. Backend dependency

The app behavior is complete against the current contract, but two server rules must change before the
capability is real end to end: the raw `play` route must never transcode, and
`SafeRadioStreamUrl.php` must accept a public `http://` station created over `https`. Both are C7 in
[`../backend-gaps.md`](../backend-gaps.md). `supports_transcoding` may stay in `/api/data`; the app
ignores it. When the `/web` layer is deployed, [`../api-contract.md`](../api-contract.md) gets the new
`web main` SHA and the confirmed response fields.

## 9. Replay contract

- One commit at the top of `main`, parent `feat/screenshots`; the anchor `feat/serverless-playback`
  takes no second commit.
- The layer touches only the files in §6 plus its bookkeeping and docs. It adds no endpoint and no
  server-side policy.
- It consumes C7 as declared in [`../backend-gaps.md`](../backend-gaps.md), not an invented route.
- Rewriting the layer means rewriting this commit and replaying nothing above it; it is the tip. The
  planned trust-and-safety layer becomes 13 and stays unbuilt until C3–C5.
- `layers.json` carries placeholder counts until
  `node scripts/guards/layer-manifest-guard.mjs --write` reads the real anchor.

## 10. Platform scope

Android is the only distribution target. There is no web or iOS release: `flutter build web` is a
compile gate that exercises the relay stub, not a product target, and iOS keeps App Transport Security
at its default with no distribution promise. Browser radio over `http` stays impossible because of
mixed content; the relay does not exist to change that.
