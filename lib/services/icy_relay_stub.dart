class IcyRelay {
  IcyRelay({
    Duration connectTimeout = const Duration(seconds: 10),
    int maxConnections = 2,
  });

  /// Starts (or restarts) the relay for [origin] and returns the loopback URL,
  /// or null when the relay cannot serve that origin.
  Future<Uri?> start(Uri origin) async => null;

  Future<void> stop() async {}
}
