import 'package:app/mixins/stream_subscriber.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/auth_provider.dart';
import 'package:app/utils/api_request.dart';
import 'package:flutter/foundation.dart';

class MySongsProvider with ChangeNotifier, StreamSubscriber {
  /// The alias accepted by both `/my-songs` and `/my-songs/queue`; the server
  /// normalizes it to `songs.title_sort`. A raw `title_sort` is not in the
  /// normalize map and would reach the query builder as an invalid column.
  static const defaultSort = 'title';
  static const defaultOrder = 'asc';

  var songs = <Song>[];
  var loading = false;
  var loadingMore = false;
  var hasMore = true;
  var loaded = false;
  String? error;
  MySongsSummary? summary;
  String? nextCursor;

  var _generation = 0;
  var _disposed = false;

  MySongsProvider() {
    subscribe(AuthProvider.userLoggedOutStream.listen((_) => reset()));
  }

  Future<void> load() async {
    if (loading || loadingMore) return;

    final generation = _generation;

    loading = true;
    error = null;
    _notify();

    try {
      final responses = await Future.wait<dynamic>([
        get(_listPath()),
        get('my-songs/summary'),
      ]);

      if (generation != _generation) return;

      final parsed = _parseList(responses[0]);
      songs = _dedupe(parsed, seed: <String>{});
      summary = MySongsSummary.fromJson(_asMap(responses[1]));
      nextCursor = _cursorFrom(responses[0]);
      hasMore = nextCursor != null;
      loaded = true;
    } catch (exception) {
      if (generation == _generation) error = exception.toString();
    } finally {
      if (generation == _generation) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> loadMore() async {
    final cursor = nextCursor;

    if (loading || loadingMore || !hasMore || cursor == null) return;

    final generation = _generation;

    loadingMore = true;
    error = null;
    _notify();

    try {
      final response = await get(_listPath(cursor: cursor));

      if (generation != _generation) return;

      final parsed = _parseList(response);
      final seen = songs.map((song) => song.id).toSet();

      songs = [...songs, ..._dedupe(parsed, seed: seen)];
      nextCursor = _cursorFrom(response);
      hasMore = nextCursor != null;
    } catch (exception) {
      if (generation == _generation) error = exception.toString();
    } finally {
      if (generation == _generation) {
        loadingMore = false;
        _notify();
      }
    }
  }

  Future<List<Song>> queue({
    String sort = defaultSort,
    String order = defaultOrder,
    int limit = 500,
  }) async {
    final params = <String>[
      if (order != 'rand') 'sort=${Uri.encodeQueryComponent(sort)}',
      'order=${Uri.encodeQueryComponent(order)}',
      'limit=$limit',
    ];

    final response = await get('my-songs/queue?${params.join('&')}');

    return _parseList(response);
  }

  void reset() {
    _generation++;
    songs = [];
    loading = false;
    loadingMore = false;
    hasMore = true;
    loaded = false;
    error = null;
    summary = null;
    nextCursor = null;

    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  String _listPath({String cursor = ''}) {
    return 'my-songs?cursor=${Uri.encodeQueryComponent(cursor)}'
        '&sort=$defaultSort'
        '&order=$defaultOrder';
  }

  String? _cursorFrom(dynamic response) {
    final meta = _asMap(response)?['meta'];

    if (meta is! Map) return null;

    final cursor = meta['next_cursor'];
    if (cursor == null) return null;

    final value = cursor.toString();
    return value.isEmpty ? null : value;
  }

  List<Song> _parseList(dynamic response) {
    final data = response is Map ? response['data'] : response;

    if (data is! List) return [];

    final seen = <String>{};
    final items = <Song>[];

    for (final entry in data) {
      if (entry is! Map) continue;

      final song = Song.fromJson(Map<String, dynamic>.from(entry));
      if (seen.add(song.id)) items.add(song);
    }

    return items;
  }

  List<Song> _dedupe(List<Song> items, {required Set<String> seed}) {
    final seen = {...seed};
    return items.where((song) => seen.add(song.id)).toList();
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    return value is Map ? Map<String, dynamic>.from(value) : null;
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unsubscribeAll();
    super.dispose();
  }
}
