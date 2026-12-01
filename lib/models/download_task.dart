class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.filename,
    required this.url,
    required this.isVideo,
    this.progress = 0,
  });

  final String id;
  final String filename;
  final String url;
  final bool isVideo;
  final int progress;

  DownloadTask copyWith({int? progress}) {
    return DownloadTask(
      id: id,
      filename: filename,
      url: url,
      isVideo: isVideo,
      progress: progress ?? this.progress,
    );
  }
}
