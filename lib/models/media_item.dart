import 'dart:ui';

enum MediaType { video, photo }

enum MediaStackType { none, chapters, burst, timeLapse }

/// Represents a single file stored on the GoPro Hero 5 Black SD card.
class MediaFile {
  const MediaFile({
    required this.id,
    required this.directory,
    required this.filename,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.type,
    this.baseOrigin = 'http://10.5.5.9',
    this.durationSeconds,
    this.hasLrv = false,
    this.isDemo = false,
    this.demoPalette,
    this.demoLabel,
  });

  final String id; // e.g. "100GOPRO/GOPR0001.MP4"
  final String directory;
  final String filename;
  final int sizeBytes;
  final DateTime modifiedAt;
  final MediaType type;
  final String baseOrigin;
  final int? durationSeconds;
  final bool hasLrv;
  final bool isDemo;
  final List<Color>? demoPalette;
  final String? demoLabel;

  String get relativePath => '/$directory/$filename';

  String get fullResUrl => '$baseOrigin/videos/DCIM/$directory/$filename';

  String get thumbnailUrl =>
      '$baseOrigin/gp/gpMediaMetadata?p=/$directory/$filename';

  /// Derives GoPro Hero 5 `.LRV` low-res proxy path for smooth streaming playback.
  /// Hero 5 naming: GOPR0142.MP4 -> GOPR0142.LRV, GP010142.MP4 -> GP010142.LRV.
  String get playbackUrl {
    if (type != MediaType.video) return fullResUrl;
    if (!hasLrv) return fullResUrl;
    final lower = filename.toLowerCase();
    if (lower.endsWith('.mp4')) {
      final lrvName = '${filename.substring(0, filename.length - 4)}.LRV';
      return '$baseOrigin/videos/DCIM/$directory/$lrvName';
    }
    return fullResUrl;
  }

  String get formattedSize {
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
    return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
  }

  String? get formattedDuration {
    final d = durationSeconds;
    if (d == null) return null;
    final m = (d ~/ 60).toString().padLeft(2, '0');
    final s = (d % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

/// A gallery entry: either a standalone photo/video or a grouped stack
/// (Burst, Time Lapse photo sequence, or multi-chapter long video).
class MediaGroup {
  const MediaGroup({
    required this.id,
    required this.directory,
    required this.coverFile,
    required this.files,
    required this.stackType,
    this.totalCountOverride,
  });

  final String id;
  final String directory;
  final MediaFile coverFile;
  final List<MediaFile> files;
  final MediaStackType stackType;
  final int? totalCountOverride;

  bool get isStack => stackType != MediaStackType.none && files.length > 1;
  MediaType get type => coverFile.type;
  DateTime get modifiedAt => coverFile.modifiedAt;
  int get itemCount => totalCountOverride ?? files.length;

  int get totalSizeBytes =>
      files.fold<int>(0, (sum, file) => sum + file.sizeBytes);

  String get formattedSize {
    final mb = totalSizeBytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
    return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
  }

  String? get countBadge {
    if (!isStack) return null;
    return switch (stackType) {
      MediaStackType.chapters => '$itemCount clips',
      MediaStackType.burst => '$itemCount photos',
      MediaStackType.timeLapse => '$itemCount photos',
      MediaStackType.none => null,
    };
  }

  String get dateGroupLabel {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final fileDay = DateTime(modifiedAt.year, modifiedAt.month, modifiedAt.day);
    final diff = today.difference(fileDay).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[modifiedAt.month - 1]} ${modifiedAt.day}';
  }

  /// Parses GoPro Hero 5 Black `http://10.5.5.9/gp/gpMediaList` JSON into grouped cards.
  static List<MediaGroup> parseGpMediaList(
    Map<String, dynamic> json, {
    String baseOrigin = 'http://10.5.5.9',
  }) {
    final mediaDirs = (json['media'] as List<dynamic>?) ?? const [];
    final groups = <MediaGroup>[];

    for (final dirEntry in mediaDirs) {
      if (dirEntry is! Map<String, dynamic>) continue;
      final dirName = dirEntry['d']?.toString() ?? '100GOPRO';
      final rawFiles = (dirEntry['fs'] as List<dynamic>?) ?? const [];

      // Group chaptered videos (GOPRxxxx.MP4 + GP01xxxx.MP4 + GP02xxxx.MP4)
      final chapterBuckets = <String, List<MediaFile>>{};

      for (final raw in rawFiles) {
        if (raw is! Map<String, dynamic>) continue;
        final name = raw['n']?.toString() ?? '';
        if (name.isEmpty) continue;
        final upper = name.toUpperCase();
        final isVideo = upper.endsWith('.MP4');
        final isPhoto = upper.endsWith('.JPG') || upper.endsWith('.JPEG');
        if (!isVideo && !isPhoto) continue;

        final sizeBytes = int.tryParse(raw['s']?.toString() ?? '') ?? 0;
        final modEpoch = int.tryParse(raw['mod']?.toString() ?? '') ?? 0;
        final modDate = modEpoch > 0
            ? DateTime.fromMillisecondsSinceEpoch(modEpoch * 1000)
            : DateTime.now();

        // Check if this entry is a Hero 5 Burst / Time Lapse grouped photo sequence (`g`, `b`, `l`)
        final groupId = raw['g']?.toString();
        final beginNum = int.tryParse(raw['b']?.toString() ?? '');
        final lastNum = int.tryParse(raw['l']?.toString() ?? '');

        if (isPhoto && groupId != null && beginNum != null && lastNum != null && lastNum > beginNum) {
          final prefix = name.length >= 4 ? name.substring(0, 4) : 'G001';
          final seqFiles = <MediaFile>[];
          final totalInSeq = (lastNum - beginNum) + 1;
          final perPhotoSize = totalInSeq > 0 ? (sizeBytes ~/ totalInSeq) : sizeBytes;
          for (var n = beginNum; n <= lastNum; n++) {
            final numStr = n.toString().padLeft(4, '0');
            final seqName = '$prefix$numStr.JPG';
            seqFiles.add(
              MediaFile(
                id: '$dirName/$seqName',
                directory: dirName,
                filename: seqName,
                sizeBytes: perPhotoSize > 0 ? perPhotoSize : 4500000,
                modifiedAt: modDate,
                type: MediaType.photo,
                baseOrigin: baseOrigin,
              ),
            );
          }
          final stackType = totalInSeq <= 35 ? MediaStackType.burst : MediaStackType.timeLapse;
          groups.add(
            MediaGroup(
              id: '$dirName/${groupId}_$name',
              directory: dirName,
              coverFile: seqFiles.first,
              files: seqFiles,
              stackType: stackType,
            ),
          );
          continue;
        }

        final file = MediaFile(
          id: '$dirName/$name',
          directory: dirName,
          filename: name,
          sizeBytes: sizeBytes,
          modifiedAt: modDate,
          type: isVideo ? MediaType.video : MediaType.photo,
          baseOrigin: baseOrigin,
          hasLrv: isVideo,
        );

        // Chaptered video detection: GOPR0141.MP4 & GP010141.MP4 share suffix "0141"
        if (isVideo && upper.length >= 8 && (upper.startsWith('GOPR') || upper.startsWith('GP'))) {
          final clipNumber = upper.substring(4, 8);
          chapterBuckets.putIfAbsent('$dirName/$clipNumber', () => []).add(file);
        } else {
          groups.add(
            MediaGroup(
              id: file.id,
              directory: dirName,
              coverFile: file,
              files: [file],
              stackType: MediaStackType.none,
            ),
          );
        }
      }

      for (final entry in chapterBuckets.entries) {
        final list = entry.value;
        list.sort((a, b) => a.filename.compareTo(b.filename));
        // Ensure GOPRxxxx comes first ahead of GP01xxxx, GP02xxxx
        list.sort((a, b) {
          final aIsFirst = a.filename.toUpperCase().startsWith('GOPR') ? 0 : 1;
          final bIsFirst = b.filename.toUpperCase().startsWith('GOPR') ? 0 : 1;
          if (aIsFirst != bIsFirst) return aIsFirst.compareTo(bIsFirst);
          return a.filename.compareTo(b.filename);
        });
        groups.add(
          MediaGroup(
            id: entry.key,
            directory: list.first.directory,
            coverFile: list.first,
            files: list,
            stackType: list.length > 1 ? MediaStackType.chapters : MediaStackType.none,
          ),
        );
      }
    }

    groups.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return groups;
  }
}
