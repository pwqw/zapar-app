import 'package:app/models/user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> baseJson({dynamic preferences}) => {
    'id': 'user-1',
    'name': 'Jane',
    'email': 'jane@koel.test',
    if (preferences != null) 'preferences': preferences,
  };

  test('parses home_blocks_order from preferences', () {
    final user = User.fromJson(
      baseJson(
        preferences: {
          'home_blocks_order': ['random-songs', 'most-played-albums'],
        },
      ),
    );

    expect(user.homeBlocksOrder, ['random-songs', 'most-played-albums']);
  });

  test('defaults home_blocks_order to empty when absent (older API)', () {
    expect(User.fromJson(baseJson()).homeBlocksOrder, isEmpty);
    expect(
      User.fromJson(
        baseJson(preferences: {'something_else': true}),
      ).homeBlocksOrder,
      isEmpty,
    );
  });

  test('keeps only string entries in home_blocks_order', () {
    final user = User.fromJson(
      baseJson(
        preferences: {
          'home_blocks_order': ['random-songs', 42, null, 'top-albums'],
        },
      ),
    );

    expect(user.homeBlocksOrder, ['random-songs', 'top-albums']);
  });

  test('parses the anonymous flag, role and verified state', () {
    final user = User.fromJson({
      ...baseJson(),
      'is_anonymous': true,
      'role': 'manager',
      'verified': true,
    });

    expect(user.isAnonymous, isTrue);
    expect(user.role, 'manager');
    expect(user.verified, isTrue);
    expect(user.canMutate, isFalse);
  });

  test('defaults the session fields when absent or malformed', () {
    final user = User.fromJson({
      ...baseJson(),
      'is_anonymous': null,
      'role': 42,
      'verified': 'yes',
    });

    expect(user.isAnonymous, isFalse);
    expect(user.role, 'user');
    expect(user.verified, isFalse);
    expect(user.canMutate, isTrue);
  });

  test('tolerates a missing name and email', () {
    final user = User.fromJson({'id': 3, 'is_anonymous': true});

    expect(user.name, '');
    expect(user.email, '');
  });

  test('maps every server ability to its typed helper', () {
    final user = User.fromJson({
      ...baseJson(),
      'role': 'admin',
      'verified': true,
      'abilities': [
        'manage settings',
        'manage users',
        'manage songs',
        'manage radio stations',
        'manage podcasts',
      ],
    });

    expect(user.isVerified, isTrue);
    expect(user.isAdmin, isTrue);
    expect(user.isManager, isFalse);
    expect(user.isGuest, isFalse);
    expect(user.canManageSettings, isTrue);
    expect(user.canManageUsers, isTrue);
    expect(user.canManageSongs, isTrue);
    expect(user.canManageRadioStations, isTrue);
    expect(user.canManagePodcasts, isTrue);
  });

  test('a user role without manage settings keeps only its abilities', () {
    final user = User.fromJson({
      ...baseJson(),
      'role': 'user',
      'abilities': ['manage songs', 'manage radio stations'],
    });

    expect(user.isAdmin, isFalse);
    expect(user.isManager, isFalse);
    expect(user.isGuest, isFalse);
    expect(user.canManageSongs, isTrue);
    expect(user.canManageRadioStations, isTrue);
    expect(user.canManageUsers, isFalse);
    expect(user.canManageSettings, isFalse);
    expect(user.canManagePodcasts, isFalse);
  });

  test('guest and anonymous sessions have no abilities helper', () {
    final guest = User.fromJson({...baseJson(), 'role': 'guest'});
    final anonymous = User.fromJson({
      ...baseJson(),
      'is_anonymous': true,
      'abilities': ['manage songs'],
    });

    expect(guest.isGuest, isTrue);
    expect(guest.canManageSongs, isFalse);
    expect(guest.isVerified, isFalse);
    expect(anonymous.canManageSongs, isTrue);
    expect(anonymous.isVerified, isFalse);
  });

  test('keeps only trimmed non-empty abilities and defaults to empty', () {
    final user = User.fromJson({
      ...baseJson(),
      'abilities': [' manage songs ', 42, null, ''],
    });

    expect(user.abilities, ['manage songs']);
    expect(User.fromJson(baseJson()).abilities, isEmpty);
  });
}
