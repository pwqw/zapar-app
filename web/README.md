# Web target (development only)

This `web/` directory only runs and inspects the app in a browser. It is not a product target
and has no release pipeline.

- The audio layer is a stub (`lib/audio_handler_stub.dart`); playback does not work on web.
- Use it for `flutter run -d web-server` and quick layout screenshots.
- Icons and `favicon.png` were derived from `../gráfica/zapar512.png` at 512/192/32 px; the
  maskable variants reuse the same art, so the branding layer must refine the safe zone.
- Flutter generates the PWA files; no hand-written service worker lives here.
