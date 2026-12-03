import 'package:app/audio_handler.dart';
import 'package:app/constants/colors.dart';
import 'package:app/models/radio_station.dart';
import 'package:app/providers/radio_player_provider.dart';
import 'package:app/providers/radio_station_provider.dart';
import 'package:app/ui/screens/radio_stations.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';

import '../../extensions/widget_tester_extension.dart';

class _FakeRadioStationProvider extends RadioStationProvider {
  _FakeRadioStationProvider(this._stations);

  final List<RadioStation> _stations;

  @override
  List<RadioStation> get stations => List.of(_stations);

  @override
  Future<void> fetchAll() async {}
}

class _FakeRadioPlayerProvider extends Mock implements RadioPlayerProvider {
  _FakeRadioPlayerProvider({
    this.currentStation,
    this.playing = false,
    this.loading = false,
  });

  @override
  RadioStation? currentStation;

  @override
  bool playing;

  @override
  bool loading;
}

final _activeOverlayColor = const Color(0xFF410928).withValues(alpha: .7);

const _animationAsset = 'assets/images/loading-animation.gif';

void main() {
  Future<void> pumpStations(
    WidgetTester tester, {
    required RadioStation? current,
    bool playing = false,
    bool loading = false,
    List<RadioStation>? stations,
  }) async {
    final player = _FakeRadioPlayerProvider(
      currentStation: current,
      playing: playing,
      loading: loading,
    );

    await tester.pumpAppWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<RadioStationProvider>.value(
            value: _FakeRadioStationProvider(
              stations ?? [RadioStation.fake(id: 'station-1', name: 'Jazz FM')],
            ),
          ),
          ChangeNotifierProvider<RadioPlayerProvider>.value(value: player),
        ],
        child: const RadioStationsScreen(),
      ),
    );
    await tester.pump();
  }

  Text titleOf(WidgetTester tester, String name) =>
      tester.widget<Text>(find.text(name));

  Icon trailingIcon(WidgetTester tester) => tester.widget<Icon>(
    find.byWidgetPredicate((widget) => widget is Icon && widget.size == 16),
  );

  Finder overlayFinder() => find.byWidgetPredicate(
    (widget) => widget is Container && widget.color == _activeOverlayColor,
  );

  Finder animationFinder() => find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is AssetImage &&
        (widget.image as AssetImage).assetName == _animationAsset,
  );

  testWidgets('highlights the station that is playing', (tester) async {
    final station = RadioStation.fake(id: 'station-1', name: 'Jazz FM');

    await pumpStations(tester, current: station, playing: true);

    expect(titleOf(tester, 'Jazz FM').style?.color, AppColors.highlight);
    expect(trailingIcon(tester).color, AppColors.highlight);
  });

  testWidgets('only the station on air is highlighted', (tester) async {
    await pumpStations(
      tester,
      current: RadioStation.fake(id: 'station-2', name: 'Rock FM'),
      playing: true,
      stations: [
        RadioStation.fake(id: 'station-1', name: 'Jazz FM'),
        RadioStation.fake(id: 'station-2', name: 'Rock FM'),
      ],
    );

    expect(titleOf(tester, 'Jazz FM').style, isNull);
    expect(titleOf(tester, 'Rock FM').style?.color, AppColors.highlight);
  });

  testWidgets('does not highlight anything when no station is on air', (
    tester,
  ) async {
    await pumpStations(tester, current: null);

    expect(titleOf(tester, 'Jazz FM').style, isNull);
    expect(trailingIcon(tester).color, Colors.white38);
    expect(overlayFinder(), findsNothing);
  });

  testWidgets('dims the thumbnail while the stream loads', (tester) async {
    final station = RadioStation.fake(id: 'station-1', name: 'Jazz FM');

    await pumpStations(tester, current: station, loading: true);

    expect(overlayFinder(), findsOneWidget);
    expect(animationFinder(), findsOneWidget);
  });

  testWidgets('shows the animation while the stream plays', (tester) async {
    final station = RadioStation.fake(id: 'station-1', name: 'Jazz FM');

    await pumpStations(tester, current: station, playing: true);

    expect(overlayFinder(), findsOneWidget);
    expect(animationFinder(), findsOneWidget);
  });

  testWidgets('keeps only the overlay when the stream is paused', (
    tester,
  ) async {
    final station = RadioStation.fake(id: 'station-1', name: 'Jazz FM');

    await pumpStations(tester, current: station);

    expect(overlayFinder(), findsOneWidget);
    expect(animationFinder(), findsNothing);
  });

  group('Radio media session integration', () {
    test('mediaItemForStation produces correct MediaItem', () {
      final station = RadioStation.fake(id: 'station-1', name: 'Jazz FM');
      final mediaItem = RadioPlayerProvider.mediaItemForStation(station);

      expect(mediaItem.id, 'radio-station-1');
      expect(mediaItem.title, 'Jazz FM');
      expect(mediaItem.artist, 'Radio');
      expect(mediaItem.duration, isNull);
    });

    test('mediaItemForStation includes art URI when logo is present', () {
      final station = RadioStation(
        id: 'station-1',
        name: 'Jazz FM',
        url: 'https://stream.example.com/live',
        logo: 'https://example.com/logo.png',
      );
      final mediaItem = RadioPlayerProvider.mediaItemForStation(station);

      expect(mediaItem.artUri, Uri.parse('https://example.com/logo.png'));
    });

    test('mediaItemForStation has no art URI when logo is null', () {
      final station = RadioStation.fake(id: 'station-1');
      final mediaItem = RadioPlayerProvider.mediaItemForStation(station);

      expect(mediaItem.artUri, isNull);
    });

    test('radioControls returns pause when playing', () {
      final controls = KoelAudioHandler.radioControls(playing: true);

      expect(controls, [MediaControl.pause]);
      expect(controls, isNot(contains(MediaControl.skipToNext)));
      expect(controls, isNot(contains(MediaControl.skipToPrevious)));
      expect(controls, isNot(contains(MediaControl.stop)));
    });

    test('radioControls returns play when paused', () {
      final controls = KoelAudioHandler.radioControls(playing: false);

      expect(controls, [MediaControl.play]);
      expect(controls, isNot(contains(MediaControl.pause)));
    });
  });

  group('Radio now-playing metadata', () {
    test('mediaItemForStation without streamTitle shows station name', () {
      final station = RadioStation.fake(id: 'station-1', name: 'Jazz FM');
      final mediaItem = RadioPlayerProvider.mediaItemForStation(station);

      expect(mediaItem.title, 'Jazz FM');
      expect(mediaItem.artist, 'Radio');
    });

    test('mediaItemForStation with streamTitle uses it as title', () {
      final station = RadioStation.fake(id: 'station-1', name: 'Jazz FM');
      final mediaItem = RadioPlayerProvider.mediaItemForStation(
        station,
        streamTitle: 'Miles Davis - So What',
      );

      expect(mediaItem.title, 'Miles Davis - So What');
      expect(mediaItem.artist, 'Jazz FM');
    });

    test(
      'mediaItemForStation with null streamTitle falls back to station name',
      () {
        final station = RadioStation.fake(id: 'station-1', name: 'Jazz FM');
        final mediaItem = RadioPlayerProvider.mediaItemForStation(
          station,
          streamTitle: null,
        );

        expect(mediaItem.title, 'Jazz FM');
        expect(mediaItem.artist, 'Radio');
      },
    );

    test(
      'mediaItemForStation preserves station ID and art with streamTitle',
      () {
        final station = RadioStation(
          id: 'station-1',
          name: 'Jazz FM',
          url: 'https://stream.example.com/live',
          logo: 'https://example.com/logo.png',
        );
        final mediaItem = RadioPlayerProvider.mediaItemForStation(
          station,
          streamTitle: 'Now Playing Track',
        );

        expect(mediaItem.id, 'radio-station-1');
        expect(mediaItem.artUri, Uri.parse('https://example.com/logo.png'));
      },
    );
  });
}
