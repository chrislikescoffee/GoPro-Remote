/// Exact GoPro Hero 5 Black primary modes & sub-modes (`gp/gpControl/command/sub_mode`).
enum Hero5PrimaryMode {
  video(0, 'Video'),
  photo(1, 'Photo'),
  multiShot(2, 'Multi-Shot');

  const Hero5PrimaryMode(this.id, this.label);
  final int id;
  final String label;

  static Hero5PrimaryMode fromId(int id) {
    return Hero5PrimaryMode.values.firstWhere(
      (m) => m.id == id,
      orElse: () => Hero5PrimaryMode.video,
    );
  }
}

enum Hero5SubMode {
  video(Hero5PrimaryMode.video, 0, 'Video', isContinuous: true, hasInterval: false),
  timeLapseVideo(Hero5PrimaryMode.video, 1, 'Time Lapse Video', isContinuous: true, hasInterval: true),
  videoPhoto(Hero5PrimaryMode.video, 2, 'Video+Photo', isContinuous: true, hasInterval: true),
  looping(Hero5PrimaryMode.video, 3, 'Looping', isContinuous: true, hasInterval: false),
  photo(Hero5PrimaryMode.photo, 1, 'Photo', isContinuous: false, hasInterval: false),
  nightPhoto(Hero5PrimaryMode.photo, 2, 'Night Photo', isContinuous: false, hasInterval: false),
  burst(Hero5PrimaryMode.multiShot, 0, 'Burst', isContinuous: false, hasInterval: false),
  timeLapsePhoto(Hero5PrimaryMode.multiShot, 1, 'Time Lapse Photo', isContinuous: true, hasInterval: true),
  nightLapse(Hero5PrimaryMode.multiShot, 2, 'Night Lapse', isContinuous: true, hasInterval: true);

  const Hero5SubMode(
    this.primaryMode,
    this.subModeId,
    this.label, {
    required this.isContinuous,
    required this.hasInterval,
  });

  final Hero5PrimaryMode primaryMode;
  final int subModeId;
  final String label;

  /// True for modes that start & stop recording (vs single-shot capture).
  final bool isContinuous;

  /// True for modes that expose an interval setting.
  final bool hasInterval;

  bool get isVideoMode => primaryMode == Hero5PrimaryMode.video;
  bool get isPhotoOnly => primaryMode == Hero5PrimaryMode.photo || this == Hero5SubMode.burst;

  static Hero5SubMode fromIds(int modeId, int subModeId) {
    for (final s in Hero5SubMode.values) {
      if (s.primaryMode.id == modeId && s.subModeId == subModeId) {
        return s;
      }
    }
    // Photo mode sometimes reports sub_mode 0 on older Hero 5 firmware
    if (modeId == 1 && subModeId == 0) return Hero5SubMode.photo;
    return Hero5SubMode.video;
  }
}
