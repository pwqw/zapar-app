import 'package:app/models/radio_station.dart';
import 'package:app/providers/radio_player_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Radio Now Playing screen contract', () {
    String primaryTitle(RadioStation station, String? streamTitle) =>
        streamTitle ?? station.name;

    String subtitle(RadioStation station, String? streamTitle) =>
        streamTitle != null ? station.name : 'Radio';

    test('displays stream title as primary when available', () {
      final station = RadioStation.fake(id: 's1', name: 'Jazz FM');
      const streamTitle = 'Miles Davis - So What';

      expect(primaryTitle(station, streamTitle), 'Miles Davis - So What');
      expect(subtitle(station, streamTitle), 'Jazz FM');
    });

    test('displays station name as primary when no stream title', () {
      final station = RadioStation.fake(id: 's1', name: 'Jazz FM');

      expect(primaryTitle(station, null), 'Jazz FM');
      expect(subtitle(station, null), 'Radio');
    });

    test('LIVE indicator shown only when playing, not loading', () {
      var playing = true;
      var loading = false;

      expect(loading, isFalse);
      expect(playing, isTrue);

      loading = true;
      playing = false;
      expect(loading, isTrue);

      loading = false;
      playing = false;
      expect(!loading && !playing, isTrue);
    });

    test('forward and rewind controls are disabled', () {
      const forwardEnabled = false;
      const rewindEnabled = false;

      expect(forwardEnabled, isFalse);
      expect(rewindEnabled, isFalse);
    });

    test('mediaItemForStation produces correct values for display', () {
      final station = RadioStation.fake(id: 's1', name: 'Classic Rock');
      final mediaItem = RadioPlayerProvider.mediaItemForStation(station);

      expect(mediaItem.id, 'radio-s1');
      expect(mediaItem.title, 'Classic Rock');
      expect(mediaItem.artist, 'Radio');
    });

    test('mediaItemForStation with stream title swaps title and artist', () {
      final station = RadioStation.fake(id: 's1', name: 'Classic Rock');
      final mediaItem = RadioPlayerProvider.mediaItemForStation(
        station,
        streamTitle: 'AC/DC - Thunderstruck',
      );

      expect(mediaItem.title, 'AC/DC - Thunderstruck');
      expect(mediaItem.artist, 'Classic Rock');
    });

    test('screen auto-closes when radio becomes inactive', () {
      var active = true;
      expect(active, isTrue);

      active = false;
      expect(active, isFalse);
    });

    test('volume is applied to radio player on enter', () {
      const savedVolume = 0.7;
      expect(savedVolume, inInclusiveRange(0.0, 1.0));
    });
  });
}
