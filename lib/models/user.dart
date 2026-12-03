import 'package:app/utils/crypto.dart';
import 'package:cached_network_image/cached_network_image.dart';

class User {
  dynamic id; // This might be a UUID string in the near future
  String name;
  String email;

  /// The localized display name lives in [name]; this flag is the server's
  /// account-less session marker, never a local inference.
  final bool isAnonymous;

  /// `admin`, `manager`, `user` or `guest`.
  final String role;

  /// Whether the account is verified; only verified accounts publish.
  final bool verified;

  /// The user's preferred order of Home screen blocks, by block id. Empty
  /// when the server doesn't expose the preference (older API) or the user
  /// never reordered the blocks.
  final List<String> homeBlocksOrder;

  User({
    required this.id,
    required this.name,
    required this.email,
    this.isAnonymous = false,
    this.role = 'user',
    this.verified = false,
    this.homeBlocksOrder = const [],
  });

  bool get canMutate => !isAnonymous;

  CachedNetworkImageProvider get avatar {
    String hash = md5(name.trim().toLowerCase());

    return CachedNetworkImageProvider(
      'https://www.gravatar.com/avatar/$hash?s=512&d=robohash',
    );
  }

  factory User.fromJson(Map<String, dynamic> json) {
    final preferences = json['preferences'];
    final order = preferences is Map ? preferences['home_blocks_order'] : null;
    final role = json['role'];

    return User(
      id: json['id'],
      name: json['name'] is String ? json['name'] as String : '',
      email: json['email'] is String ? json['email'] as String : '',
      isAnonymous: json['is_anonymous'] == true,
      role: role is String && role.trim().isNotEmpty ? role.trim() : 'user',
      verified: json['verified'] == true,
      homeBlocksOrder: order is List
          ? order.whereType<String>().toList()
          : const [],
    );
  }
}
