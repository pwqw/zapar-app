import 'package:app/mixins/stream_subscriber.dart';
import 'package:app/models/models.dart';
import 'package:app/providers/auth_provider.dart';
import 'package:app/utils/api_request.dart' as api;
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter/foundation.dart';

class ConsentProvider extends ChangeNotifier with StreamSubscriber {
  ConsentConfig? _config;
  ConsentStatus? _status;
  bool _checking = false;
  bool _disposed = false;
  bool _gateVisible = false;
  String? _error;
  Future<void>? _inFlight;

  ConsentProvider() {
    subscribe(AuthProvider.userLoggedInStream.listen((_) => load()));
    subscribe(AuthProvider.userLoggedOutStream.listen((_) => clear()));
  }

  ConsentConfig? get config => _config;

  ConsentStatus? get status => _status;

  bool get isPending => _status?.pending ?? false;

  bool get checking => _checking;

  String? get error => _error;

  bool get gateVisible => _gateVisible;

  Future<void> load() {
    final inFlight = _inFlight;
    if (inFlight != null) return inFlight;

    final future = _load();
    _inFlight = future;

    return future.whenComplete(() => _inFlight = null);
  }

  Future<void> refresh() => load();

  Future<bool> accept() async {
    final configuration = _config;
    if (configuration == null || !configuration.configured) {
      _error = 'consent_not_configured';
      _notify();
      return false;
    }

    try {
      await api.post(
        'consent/accept',
        data: const <String, bool>{'terms': true, 'privacy': true},
      );
      _status =
          (_status ??
                  ConsentStatus(
                    version: configuration.version,
                    fingerprint: configuration.fingerprint,
                  ))
              .accepted();
      _error = null;
      _notify();
      return true;
    } catch (_) {
      _error = 'consent_accept_failed';
      _notify();
      return false;
    }
  }

  bool showGate() {
    if (_gateVisible) return false;

    _gateVisible = true;
    return true;
  }

  void hideGate() => _gateVisible = false;

  void clear() {
    _config = null;
    _status = null;
    _error = null;
    _gateVisible = false;
    _notify();
  }

  Future<void> _load() async {
    _checking = true;
    _error = null;
    _notify();

    try {
      final response = await api.get('consent/config');
      if (response is Map<String, dynamic>) {
        _config = ConsentConfig.fromJson(response);
      }
    } catch (_) {
      _error = 'consent_load_failed';
    }

    if (preferences.apiToken != null) {
      try {
        final response = await api.get('consent/status');
        if (response is Map<String, dynamic>) {
          _status = ConsentStatus.fromJson(response);
        }
      } catch (_) {
        _error ??= 'consent_load_failed';
      }
    }

    _checking = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unsubscribeAll();
    super.dispose();
  }
}
