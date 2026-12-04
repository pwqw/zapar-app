import 'package:app/app_state.dart';
import 'package:app/providers/data_provider.dart';
import 'package:app/providers/playable_provider.dart';
import 'package:app/providers/playlist_folder_provider.dart';
import 'package:app/providers/playlist_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/api_test_setup.dart';

DataProvider buildProvider() => DataProvider(
  playlistProvider: PlaylistProvider(),
  playlistFolderProvider: PlaylistFolderProvider(),
  playableProvider: PlayableProvider(),
);

Map<String, dynamic> basePayload() => {
  'current_version': 'v9.2.0',
  'playlists': [],
  'playlist_folders': [],
};

void main() {
  setUpAll(initApiTestEnvironment);
  setUp(() {
    setUpApiTest();
    AppState.clear();
  });
  tearDown(tearDownApiTest);

  test('starts with safe defaults before the payload loads', () {
    final provider = buildProvider();

    expect(provider.allowsDownload, isFalse);
    expect(provider.isPlusActive, isFalse);
    expect(provider.showsPlusSurface, isFalse);
    expect(provider.assignableRoles, isEmpty);
  });

  test('reads the download, Plus and role flags from a real payload', () async {
    CapturingClient()
      ..willReturn(
        json: {
          ...basePayload(),
          'allows_download': true,
          'koel_plus': {'active': true, 'forced': false},
          'ui': {
            'plus_upgrade': false,
            'plus_edition': true,
            'not_a_plus_flag': true,
          },
          'assignable_roles': [
            {'id': 'guest', 'label': 'Guest', 'level': 0},
            {'id': 'user', 'label': 'User', 'level': 1},
          ],
        },
      )
      ..install();

    final provider = buildProvider();
    await provider.init();

    expect(provider.allowsDownload, isTrue);
    expect(provider.isPlusActive, isTrue);
    expect(provider.showsPlusSurface, isTrue);
    expect(provider.uiFlags.keys, ['plus_upgrade', 'plus_edition']);
    expect(provider.assignableRoles.map((role) => role.id), ['guest', 'user']);
    expect(provider.assignableRoles.first.label, 'Guest');
  });

  test('defaults every flag to false when the payload omits it', () async {
    CapturingClient()
      ..willReturn(json: basePayload())
      ..install();

    final provider = buildProvider();
    await provider.init();

    expect(provider.allowsDownload, isFalse);
    expect(provider.isPlusActive, isFalse);
    expect(provider.showsPlusSurface, isFalse);
    expect(provider.uiFlags, isEmpty);
    expect(provider.assignableRoles, isEmpty);
  });

  test('prefers uses_last_fm over the legacy key', () async {
    CapturingClient()
      ..willReturn(
        json: {...basePayload(), 'uses_last_fm': true, 'use_last_fm': false},
      )
      ..install();

    await buildProvider().init();

    expect(AppState.get(['app', 'useLastFm']), isTrue);
  });

  test('still reads the legacy use_last_fm key', () async {
    CapturingClient()
      ..willReturn(json: {...basePayload(), 'use_last_fm': true})
      ..install();

    await buildProvider().init();

    expect(AppState.get(['app', 'useLastFm']), isTrue);
  });

  test('never records a transcoding preference', () async {
    final payloads = [
      {...basePayload(), 'supports_transcoding': true},
      {...basePayload(), 'supports_transcoding': false},
      {...basePayload(), 'transcoding': true},
    ];

    for (final payload in payloads) {
      AppState.clear();
      CapturingClient()
        ..willReturn(json: payload)
        ..install();

      await buildProvider().init();

      expect(AppState.get(['app', 'transcoding']), isNull);
    }
  });

  test(
    'does not treat a malformed roles payload as assignable roles',
    () async {
      CapturingClient()
        ..willReturn(
          json: {
            ...basePayload(),
            'assignable_roles': 'admin',
            'ui': 'plus_upgrade',
            'koel_plus': 'active',
          },
        )
        ..install();

      final provider = buildProvider();
      await provider.init();

      expect(provider.assignableRoles, isEmpty);
      expect(provider.uiFlags, isEmpty);
      expect(provider.isPlusActive, isFalse);
    },
  );
}
