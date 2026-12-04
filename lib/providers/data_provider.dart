import 'package:app/app_state.dart';
import 'package:app/providers/providers.dart';
import 'package:app/utils/api_request.dart';
import 'package:app/values/values.dart';
import 'package:flutter/foundation.dart';
import 'package:version/version.dart';

class AssignableRole {
  final String id;
  final String label;

  const AssignableRole({required this.id, required this.label});

  factory AssignableRole.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final label = json['label'];

    return AssignableRole(
      id: id is String ? id : id?.toString() ?? '',
      label: label is String && label.trim().isNotEmpty
          ? label
          : id?.toString() ?? '',
    );
  }
}

class DataProvider with ChangeNotifier {
  final PlaylistProvider _playlistProvider;
  final PlaylistFolderProvider _playlistFolderProvider;
  final PlayableProvider _playableProvider;

  bool _allowsDownload = false;
  bool _plusActive = false;
  Map<String, bool> _uiFlags = const {};
  List<AssignableRole> _assignableRoles = const [];

  DataProvider({
    required playlistProvider,
    required playlistFolderProvider,
    required playableProvider,
  }) : _playlistProvider = playlistProvider,
       _playlistFolderProvider = playlistFolderProvider,
       _playableProvider = playableProvider;

  /// Installation policy for downloads, never a per-account right.
  bool get allowsDownload => _allowsDownload;

  /// Whether the server holds an active Plus license.
  bool get isPlusActive => _plusActive;

  /// Whether any commercial Plus surface is enabled. The app still never
  /// renders an upsell: this flag only records what the server exposes.
  bool get showsPlusSurface => _uiFlags.entries.any(
    (entry) => entry.key.startsWith('plus_') && entry.value,
  );

  Map<String, bool> get uiFlags => Map<String, bool>.unmodifiable(_uiFlags);

  /// Roles the current user may assign; empty when the user cannot manage
  /// users.
  List<AssignableRole> get assignableRoles =>
      List<AssignableRole>.unmodifiable(_assignableRoles);

  Future<void> init() async {
    final Map<String, dynamic> data = await get('data');

    AppState.set([
      'app',
      'useLastFm',
    ], _flag(data, 'uses_last_fm', 'use_last_fm'));
    AppState.set(['app', 'songCount'], data['song_count']);
    AppState.set(['app', 'cdnUrl'], data['cdn_url']);
    // Zapar divergence from upstream: `supports_transcoding` is intentionally
    // not read. Playback always requests the stored file (see `Song.sourceUrl`).

    _allowsDownload = data['allows_download'] == true;

    final plus = data['koel_plus'];
    _plusActive = plus is Map && plus['active'] == true;

    final ui = data['ui'];
    _uiFlags = ui is Map
        ? {
            for (final entry in ui.entries)
              if (entry.key is String &&
                  entry.key.toString().startsWith('plus_'))
                entry.key.toString(): entry.value == true,
          }
        : const {};

    final roles = data['assignable_roles'];
    _assignableRoles = roles is List
        ? roles
              .whereType<Map>()
              .map(
                (role) =>
                    AssignableRole.fromJson(Map<String, dynamic>.from(role)),
              )
              .where((role) => role.id.isNotEmpty)
              .toList()
        : const [];

    // Since the API version starts with v, we need to remove it before parsing
    AppState.set([
      'app',
      'apiVersion',
    ], Version.parse(data['current_version'].toString().substring(1)));

    if (data.containsKey('queue_state')) {
      AppState.set([
        'app',
        'queueState',
      ], QueueState.parse(data['queue_state'], _playableProvider));
    } else {
      AppState.set(['app', 'queueState'], QueueState.empty());
    }

    await _playlistProvider.init(data['playlists'] ?? const []);

    if (data.containsKey('playlist_folders')) {
      _playlistFolderProvider.init(data['playlist_folders']);
    }

    notifyListeners();
  }

  bool _flag(Map<String, dynamic> data, String key, String legacyKey) {
    final value = data[key] ?? data[legacyKey];

    return value == true;
  }

  @visibleForTesting
  void setFlagsForTesting({
    bool? allowsDownload,
    bool? plusActive,
    Map<String, bool>? uiFlags,
    List<AssignableRole>? assignableRoles,
  }) {
    if (allowsDownload != null) _allowsDownload = allowsDownload;
    if (plusActive != null) _plusActive = plusActive;
    if (uiFlags != null) _uiFlags = Map<String, bool>.from(uiFlags);
    if (assignableRoles != null) {
      _assignableRoles = List<AssignableRole>.from(assignableRoles);
    }
    notifyListeners();
  }
}
