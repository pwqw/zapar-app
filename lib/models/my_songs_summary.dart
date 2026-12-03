class MySongsSummary {
  final int songCount;
  final int songLength;

  const MySongsSummary({
    this.songCount = 0,
    this.songLength = 0,
  });

  Duration get duration => Duration(seconds: songLength);

  factory MySongsSummary.fromJson(Map<String, dynamic>? json) {
    return MySongsSummary(
      songCount: _intValue(json?['song_count']),
      songLength: _intValue(json?['song_length']),
    );
  }

  static int _intValue(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
