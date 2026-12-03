import 'package:app/constants/constants.dart';
import 'package:app/models/branding_identity.dart';
import 'package:app/utils/api_request.dart' as api;
import 'package:flutter/foundation.dart';

class BrandingProvider extends ChangeNotifier {
  BrandingIdentity? _identity;
  bool _loading = false;
  bool _loaded = false;

  BrandingIdentity? get identity => _identity;

  bool get isLoaded => _identity != null;

  String get displayName {
    final name = _identity?.name;
    return name == null || name.isEmpty ? AppStrings.appName : name;
  }

  String? get description => _identity?.description;

  String? get logoUrl => _identity?.logo;

  Future<void> load() async {
    if (_loading || _loaded) return;

    _loading = true;
    try {
      final data = await api.get('settings/branding-identity');
      _identity = data is Map<String, dynamic>
          ? BrandingIdentity.fromJson(data)
          : null;
      _loaded = _identity != null;
    } catch (_) {
      _identity = null;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
