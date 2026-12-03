import 'package:app/models/song.dart';
import 'package:app/providers/auth_provider.dart';
import 'package:app/providers/my_songs_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/api_test_setup.dart';

void main() {
  late MySongsProvider provider;
  late CapturingClient client;

  List<Map<String, dynamic>> songs(int count, {List<String>? ids}) =>
      List.generate(count, (index) => Song.fake(id: ids?[index]).toJson());

  setUpAll(() async => await initApiTestEnvironment());

  setUp(() {
    provider = MySongsProvider();
    client = CapturingClient();
    client.install();
    setUpApiTest();
  });

  tearDown(tearDownApiTest);

  test(
    'load sends cursor= on the first page and parses data and meta',
    () async {
      final items = songs(3);
      client.willReturn(
        json: {
          'data': items,
          'links': {'next': null},
          'meta': {'next_cursor': 'cursor-2'},
          'song_count': 3,
          'song_length': 3600,
        },
      );

      await provider.load();

      expect(
        provider.songs.map((song) => song.id),
        items.map((it) => it['id']),
      );
      expect(provider.summary?.songCount, 3);
      expect(provider.summary?.songLength, 3600);
      expect(provider.nextCursor, 'cursor-2');
      expect(provider.hasMore, isTrue);
      expect(provider.loaded, isTrue);
      expect(provider.error, isNull);

      final listRequest = client.requests.firstWhere(
        (request) => request.url.contains('/my-songs?'),
      );
      final query = Uri.parse(listRequest.url).queryParameters;

      expect(listRequest.url, contains('cursor=&sort=title&order=asc'));
      expect(query['cursor'], '');
      expect(query['sort'], 'title');
      expect(query['order'], 'asc');
    },
  );

  test('load fetches the summary in parallel with the first page', () async {
    client.willReturn(
      json: {
        'data': songs(1),
        'meta': {'next_cursor': null},
        'song_count': 1,
        'song_length': 30,
      },
    );

    await provider.load();

    expect(client.requests, hasLength(2));
    expect(
      client.requests.map((request) => Uri.parse(request.url).path),
      containsAll(['/api/my-songs', '/api/my-songs/summary']),
    );
    expect(provider.summary?.songCount, 1);
  });

  test('load deduplicates songs by id', () async {
    final item = Song.fake(id: 'song-1').toJson();
    client.willReturn(
      json: {
        'data': [item, item],
        'meta': {'next_cursor': null},
      },
    );

    await provider.load();

    expect(provider.songs, hasLength(1));
    expect(provider.songs.single.id, 'song-1');
  });

  test('load keeps an empty summary when the payload omits it', () async {
    client.willReturn(
      json: {
        'data': songs(1),
        'meta': {'next_cursor': null},
      },
    );

    await provider.load();

    expect(provider.summary?.songCount, 0);
    expect(provider.summary?.songLength, 0);
  });

  test('loadMore uses next_cursor and appends without duplicates', () async {
    client.willReturn(
      json: {
        'data': songs(2, ids: ['song-1', 'song-2']),
        'meta': {'next_cursor': 'cursor-2'},
      },
    );
    await provider.load();

    final duplicate = provider.songs.first.toJson();
    client.willReturn(
      json: {
        'data': [duplicate, Song.fake(id: 'song-3').toJson()],
        'meta': {'next_cursor': null},
      },
    );

    await provider.loadMore();

    expect(provider.songs.map((song) => song.id), [
      'song-1',
      'song-2',
      'song-3',
    ]);
    expect(provider.nextCursor, isNull);
    expect(provider.hasMore, isFalse);

    final moreRequest = client.requests.last;
    expect(moreRequest.url, contains('cursor=cursor-2'));
    expect(Uri.parse(moreRequest.url).queryParameters['cursor'], 'cursor-2');
  });

  test('loadMore keeps the list and exposes the error when it fails', () async {
    client.willReturn(
      json: {
        'data': songs(2, ids: ['song-1', 'song-2']),
        'meta': {'next_cursor': 'cursor-2'},
      },
    );
    await provider.load();
    final before = provider.songs.map((song) => song.id).toList();

    client.willReturnRaw(status: 500, body: 'nope');
    await provider.loadMore();

    expect(provider.songs.map((song) => song.id), before);
    expect(provider.error, isNotNull);
    expect(provider.loadingMore, isFalse);
    expect(provider.nextCursor, 'cursor-2');
  });

  test('loadMore is a no-op without a cursor', () async {
    client.willReturn(
      json: {
        'data': songs(1),
        'meta': {'next_cursor': null},
      },
    );
    await provider.load();
    final requestCount = client.requests.length;

    await provider.loadMore();

    expect(client.requests, hasLength(requestCount));
  });

  test('queue sends the exact params and does not mutate songs', () async {
    provider.songs = [Song.fake(id: 'local-song')];
    client.willReturn(json: songs(2, ids: ['song-1', 'song-2']));

    final queued = await provider.queue();

    expect(queued.map((song) => song.id), ['song-1', 'song-2']);
    expect(provider.songs.map((song) => song.id), ['local-song']);

    final request = client.requests.single;
    expect(
      request.url,
      endsWith('/my-songs/queue?sort=title&order=asc&limit=500'),
    );
    expect(Uri.parse(request.url).path, '/api/my-songs/queue');
    expect(Uri.parse(request.url).queryParameters, {
      'sort': 'title',
      'order': 'asc',
      'limit': '500',
    });
  });

  test('queue can ask for a random order without a sort', () async {
    client.willReturn(json: songs(1));

    await provider.queue(order: 'rand', limit: 10);

    expect(Uri.parse(client.requests.single.url).queryParameters, {
      'order': 'rand',
      'limit': '10',
    });
  });

  test('reset clears every field on logout', () async {
    final auth = AuthProvider();
    client.willReturn(
      json: {
        'data': songs(1),
        'meta': {'next_cursor': 'cursor-2'},
        'song_count': 1,
        'song_length': 30,
      },
    );
    await provider.load();

    auth.clearSession();
    await Future<void>.delayed(Duration.zero);

    expect(provider.songs, isEmpty);
    expect(provider.summary, isNull);
    expect(provider.nextCursor, isNull);
    expect(provider.hasMore, isTrue);
    expect(provider.loaded, isFalse);
    expect(provider.error, isNull);
  });
}
