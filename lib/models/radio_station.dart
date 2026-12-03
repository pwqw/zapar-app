import 'package:faker/faker.dart';

class RadioStation {
  final String id;
  String name;
  String url;
  String? logo;
  String? description;
  String? homepageUrl;

  /// Hosts the server declares for this stream. Empty when the server sends
  /// `null` or omits the field.
  List<String> streamOrigins;
  DateTime? createdAt;
  bool isPublic;

  /// Whether the current user is allowed to edit this radio station.
  /// Sourced from the koel >= 9.2.0 `permissions` object on the JSON
  /// resource. Defaults to `false` when the server didn't include
  /// permissions (older koel) so the UI hides the action by default.
  bool canEdit;

  /// Whether the current user is allowed to delete this radio station.
  /// See [canEdit] for sourcing.
  bool canDelete;

  /// Whether the current user has favorited this radio station.
  bool favorite;

  RadioStation({
    required this.id,
    required this.name,
    required this.url,
    this.logo,
    this.description,
    this.homepageUrl,
    List<String>? streamOrigins,
    this.createdAt,
    this.isPublic = false,
    this.canEdit = false,
    this.canDelete = false,
    this.favorite = false,
  }) : streamOrigins = streamOrigins ?? <String>[];

  factory RadioStation.fromJson(Map<String, dynamic> json) {
    final permissions = json['permissions'];
    final rawOrigins = json['stream_origins'];
    final rawCreatedAt = json['created_at'];
    final rawHomepageUrl = json['homepage_url'];

    return RadioStation(
      id: json['id'],
      name: json['name'],
      url: json['url'],
      logo: json['logo'],
      description: json['description'],
      homepageUrl: rawHomepageUrl is String ? rawHomepageUrl : null,
      streamOrigins:
          rawOrigins is List ? rawOrigins.whereType<String>().toList() : [],
      createdAt:
          rawCreatedAt is String ? DateTime.tryParse(rawCreatedAt) : null,
      isPublic: json['is_public'] ?? false,
      canEdit: permissions is Map ? permissions['edit'] == true : false,
      canDelete: permissions is Map ? permissions['delete'] == true : false,
      favorite: json['favorite'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'type': 'radio-stations',
        'id': id,
        'name': name,
        'url': url,
        'homepage_url': homepageUrl,
        'logo': logo,
        'description': description,
        'is_public': isPublic,
        'created_at': createdAt?.toIso8601String(),
        'stream_origins': streamOrigins,
        'favorite': favorite,
        'permissions': {
          'edit': canEdit,
          'delete': canDelete,
        },
      };

  RadioStation merge(RadioStation remote) {
    this
      ..name = remote.name
      ..url = remote.url
      ..logo = remote.logo
      ..description = remote.description
      ..homepageUrl = remote.homepageUrl
      ..streamOrigins = List<String>.from(remote.streamOrigins)
      ..createdAt = remote.createdAt
      ..isPublic = remote.isPublic
      ..canEdit = remote.canEdit
      ..canDelete = remote.canDelete
      ..favorite = remote.favorite;

    return this;
  }

  factory RadioStation.fake({
    String? id,
    String? name,
    String? url,
    bool canEdit = false,
    bool canDelete = false,
    bool favorite = false,
  }) {
    final faker = Faker();
    return RadioStation(
      id: id ?? faker.guid.guid(),
      name: name ?? '${faker.address.city()} FM',
      url: url ?? 'https://stream.example.com/live',
      canEdit: canEdit,
      canDelete: canDelete,
      favorite: favorite,
    );
  }
}
