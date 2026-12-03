import 'package:app/models/welcome_message.dart';
import 'package:app/utils/api_request.dart' as api;
import 'package:flutter/foundation.dart';

class WelcomeMessageProvider extends ChangeNotifier {
  WelcomeMessage? _message;
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  Future<void>? _inFlight;
  var _generation = 0;
  var _disposed = false;

  WelcomeMessage? get message => _message;

  bool get loading => _loading;

  String? get error => _error;

  bool get isLoaded => _loaded;

  Future<void> load({bool force = false}) {
    if (_loaded && !force) return Future<void>.value();

    final pending = _inFlight;
    if (pending != null) return pending;

    late final Future<void> future;
    future = _fetch().whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
    _inFlight = future;

    return future;
  }

  void clear() {
    _generation++;
    _message = null;
    _loading = false;
    _loaded = false;
    _error = null;
    _inFlight = null;
    _notify();
  }

  Future<void> _fetch() async {
    final generation = _generation;

    _loading = true;
    _error = null;
    _notify();

    try {
      final data = await api.get('welcome-message', authenticated: false);
      if (generation != _generation) return;

      if (data is! Map) {
        _error = 'Unexpected welcome message payload';
        return;
      }

      _message = WelcomeMessage.fromJson(data);
      _loaded = true;
    } catch (exception) {
      if (generation == _generation) _error = exception.toString();
    } finally {
      if (generation == _generation) {
        _loading = false;
        _notify();
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
