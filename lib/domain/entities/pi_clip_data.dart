class PiClipData {
  const PiClipData({
    required this.filename,
    required this.size,
    required this.createdAt,
    required this.modifiedAt,
  });

  factory PiClipData.fromJson(Map<String, dynamic> json) {
    final filename = json['filename'];
    final size = json['size'];
    final createdAt = json['created_at'];
    final modifiedAt = json['modified_at'];

    if (filename is! String ||
        size is! int ||
        createdAt is! num ||
        modifiedAt is! num) {
      throw const FormatException('Invalid Pi clip payload');
    }

    return PiClipData(
      filename: filename,
      size: size,
      createdAt: createdAt.toDouble(),
      modifiedAt: modifiedAt.toDouble(),
    );
  }

  final String filename;
  final int size;
  final double createdAt;
  final double modifiedAt;

  String get downloadPath => '/api/clips/$filename/download';
  String get streamPath => '/api/clips/$filename/stream';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PiClipData &&
          runtimeType == other.runtimeType &&
          filename == other.filename;

  @override
  int get hashCode => filename.hashCode;
}
