/// Thrown when the download endpoint answers with anything but `200 OK`.
class DownloadException implements Exception {
  final int statusCode;

  const DownloadException({required this.statusCode});

  @override
  String toString() => 'DownloadException: status code $statusCode';
}
