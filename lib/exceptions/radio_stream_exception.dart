/// Thrown when a radio station does not point at an absolute `http(s)` stream.
/// The URL is deliberately left out of the message so it never reaches logs.
class RadioStreamException implements Exception {
  const RadioStreamException();

  @override
  String toString() => 'RadioStreamException';
}
