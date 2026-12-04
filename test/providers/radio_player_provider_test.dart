import 'package:app/audio_handler.dart';
import 'package:app/exceptions/radio_stream_exception.dart';
import 'package:app/main.dart';
import 'package:app/models/radio_station.dart';
import 'package:app/providers/radio_player_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    audioHandler = KoelAudioHandler();
  });

  RadioStation stationWithUrl(String url) =>
      RadioStation(id: 's1', name: 'Jazz FM', url: url);

  group('direct stream URL', () {
    test('uses the station URL exactly as the server sent it', () {
      final station = stationWithUrl('https://stream.example.com/live.mp3');

      expect(
        RadioPlayerProvider.resolveStreamUrl(station),
        'https://stream.example.com/live.mp3',
      );
    });

    test('never rewrites the URL to the removed audio proxy', () {
      final station = stationWithUrl('https://stream.example.com/live.mp3');
      final resolved = RadioPlayerProvider.resolveStreamUrl(station);

      expect(resolved, isNot(contains('/radio/stream/')));
      expect(resolved, isNot(contains('stream-url')));
      expect(resolved, isNot(contains('t=')));
    });

    test('accepts http without a port and https with a port', () {
      expect(
        RadioPlayerProvider.resolveStreamUrl(
          stationWithUrl('http://stream.example.com/live'),
        ),
        'http://stream.example.com/live',
      );
      expect(
        RadioPlayerProvider.resolveStreamUrl(
          stationWithUrl('https://stream.example.com:8443/live'),
        ),
        'https://stream.example.com:8443/live',
      );
    });

    test('rejects anything that is not an absolute http(s) URL', () {
      const invalid = [
        '',
        'stream.example.com/live',
        '/radio/stream/s1',
        'ftp://stream.example.com/live',
        'javascript:alert(1)',
        'https://',
        'file:///tmp/live.mp3',
      ];

      for (final url in invalid) {
        expect(
          () => RadioPlayerProvider.resolveStreamUrl(stationWithUrl(url)),
          throwsA(isA<RadioStreamException>()),
          reason: url,
        );
        expect(RadioPlayerProvider.isPlayableUrl(url), isFalse, reason: url);
      }
    });
  });

  group('playback URL', () {
    test('keeps an https station URL unchanged', () async {
      final provider = RadioPlayerProvider();
      addTearDown(provider.dispose);

      final resolved = await provider.resolvePlaybackUrl(
        stationWithUrl('https://stream.example.com/live.mp3'),
      );

      expect(resolved, 'https://stream.example.com/live.mp3');
    });

    test('routes a plain http station through the loopback relay', () async {
      final provider = RadioPlayerProvider();
      addTearDown(provider.dispose);

      final resolved = await provider.resolvePlaybackUrl(
        stationWithUrl('http://stream.example.com/live.mp3'),
      );

      expect(resolved, startsWith('http://127.0.0.1:'));
      expect(resolved, contains('/s/'));
      expect(
        Uri.parse(resolved).path,
        matches(RegExp(r'^/s/[0-9a-f]{32}/stream$')),
      );
      expect(resolved, isNot(contains('stream.example.com')));
    });
  });

  group('now-playing parsing', () {
    test('reads stream_title from the payload', () {
      expect(
        RadioPlayerProvider.streamTitleFromResponse({
          'stream_title': 'Morning Jazz',
          'updated_at': '2026-01-02T03:04:05+00:00',
        }),
        'Morning Jazz',
      );
    });

    test('returns null for a null, missing or blank title', () {
      expect(
        RadioPlayerProvider.streamTitleFromResponse({
          'stream_title': null,
          'updated_at': null,
        }),
        isNull,
      );
      expect(
        RadioPlayerProvider.streamTitleFromResponse({'updated_at': null}),
        isNull,
      );
      expect(
        RadioPlayerProvider.streamTitleFromResponse({'stream_title': '   '}),
        isNull,
      );
      expect(
        RadioPlayerProvider.streamTitleFromResponse({'stream_title': 42}),
        isNull,
      );
    });

    test('tolerates a non-map payload', () {
      expect(RadioPlayerProvider.streamTitleFromResponse(null), isNull);
      expect(RadioPlayerProvider.streamTitleFromResponse('oops'), isNull);
      expect(RadioPlayerProvider.streamTitleFromResponse([]), isNull);
    });

    test('polls every 15 seconds', () {
      expect(
        RadioPlayerProvider.nowPlayingPollInterval,
        const Duration(seconds: 15),
      );
    });
  });
}
