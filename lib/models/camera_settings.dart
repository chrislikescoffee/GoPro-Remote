import 'camera_mode.dart';

/// GoPro Hero 5 Black capture settings & exact `gpControl/setting/{id}/{value}` mappings.
class SettingOption {
  const SettingOption({
    required this.id,
    required this.label,
    required this.shortLabel,
  });

  final int id;
  final String label;
  final String shortLabel;
}

class Hero5SettingCatalog {
  // Video Resolution: setting/2/{id}
  static const int settingVideoResolution = 2;
  static const List<SettingOption> resolutions = [
    SettingOption(id: 1, label: '4K', shortLabel: '4K'),
    SettingOption(id: 4, label: '2.7K', shortLabel: '2.7K'),
    SettingOption(id: 7, label: '1440p', shortLabel: '1440p'),
    SettingOption(id: 9, label: '1080p', shortLabel: '1080p'),
    SettingOption(id: 12, label: '720p', shortLabel: '720p'),
  ];

  // Video FPS: setting/3/{id}
  static const int settingVideoFps = 3;
  static const List<SettingOption> fpsOptions = [
    SettingOption(id: 10, label: '24 fps', shortLabel: '24p'),
    SettingOption(id: 8, label: '30 fps', shortLabel: '30p'),
    SettingOption(id: 5, label: '60 fps', shortLabel: '60p'),
    SettingOption(id: 1, label: '120 fps', shortLabel: '120p'),
  ];

  // Video FOV: setting/4/{id}
  static const int settingVideoFov = 4;
  static const List<SettingOption> videoFovs = [
    SettingOption(id: 0, label: 'Wide', shortLabel: 'Wide'),
    SettingOption(id: 3, label: 'SuperView', shortLabel: 'SuperView'),
    SettingOption(id: 4, label: 'Linear', shortLabel: 'Linear'),
    SettingOption(id: 1, label: 'Medium', shortLabel: 'Medium'),
    SettingOption(id: 2, label: 'Narrow', shortLabel: 'Narrow'),
  ];

  // Photo FOV: setting/17/{id} | MultiShot FOV: setting/28/{id}
  static const int settingPhotoFov = 17;
  static const int settingMultiShotFov = 28;
  static const List<SettingOption> photoFovs = [
    SettingOption(id: 0, label: '12MP Wide', shortLabel: 'Wide'),
    SettingOption(id: 10, label: '12MP Linear', shortLabel: 'Linear'),
    SettingOption(id: 8, label: '12MP Medium', shortLabel: 'Medium'),
    SettingOption(id: 9, label: '12MP Narrow', shortLabel: 'Narrow'),
  ];

  // Video Time Lapse Interval: setting/5/{id}
  static const int settingVideoTlInterval = 5;
  static const List<SettingOption> videoTlIntervals = [
    SettingOption(id: 0, label: 'Every 0.5s', shortLabel: '0.5s'),
    SettingOption(id: 1, label: 'Every 1s', shortLabel: '1s'),
    SettingOption(id: 2, label: 'Every 2s', shortLabel: '2s'),
    SettingOption(id: 3, label: 'Every 5s', shortLabel: '5s'),
    SettingOption(id: 4, label: 'Every 10s', shortLabel: '10s'),
    SettingOption(id: 5, label: 'Every 30s', shortLabel: '30s'),
    SettingOption(id: 6, label: 'Every 60s', shortLabel: '60s'),
  ];

  // MultiShot Time Lapse Photo Interval: setting/30/{id}
  static const int settingPhotoTlInterval = 30;
  static const List<SettingOption> photoTlIntervals = [
    SettingOption(id: 0, label: 'Every 0.5s', shortLabel: '0.5s'),
    SettingOption(id: 1, label: 'Every 1s', shortLabel: '1s'),
    SettingOption(id: 2, label: 'Every 2s', shortLabel: '2s'),
    SettingOption(id: 5, label: 'Every 5s', shortLabel: '5s'),
    SettingOption(id: 10, label: 'Every 10s', shortLabel: '10s'),
    SettingOption(id: 30, label: 'Every 30s', shortLabel: '30s'),
    SettingOption(id: 60, label: 'Every 60s', shortLabel: '60s'),
  ];

  static int fovSettingIdFor(Hero5SubMode subMode) {
    switch (subMode.primaryMode) {
      case Hero5PrimaryMode.video:
        return settingVideoFov;
      case Hero5PrimaryMode.photo:
        return settingPhotoFov;
      case Hero5PrimaryMode.multiShot:
        return settingMultiShotFov;
    }
  }

  static List<SettingOption> fovOptionsFor(Hero5SubMode subMode) {
    return subMode.isVideoMode ? videoFovs : photoFovs;
  }

  static int intervalSettingIdFor(Hero5SubMode subMode) {
    return subMode.isVideoMode ? settingVideoTlInterval : settingPhotoTlInterval;
  }

  static List<SettingOption> intervalOptionsFor(Hero5SubMode subMode) {
    return subMode.isVideoMode ? videoTlIntervals : photoTlIntervals;
  }

  static SettingOption findOrFirst(List<SettingOption> list, int id) {
    return list.firstWhere((o) => o.id == id, orElse: () => list.first);
  }
}

class Hero5Settings {
  const Hero5Settings({
    this.resolutionId = 1, // 4K
    this.fpsId = 8, // 30 fps
    this.videoFovId = 0, // Wide
    this.photoFovId = 0, // 12MP Wide
    this.multiShotFovId = 0, // 12MP Wide
    this.videoIntervalId = 2, // 2s
    this.photoIntervalId = 2, // 2s
  });

  final int resolutionId;
  final int fpsId;
  final int videoFovId;
  final int photoFovId;
  final int multiShotFovId;
  final int videoIntervalId;
  final int photoIntervalId;

  SettingOption get resolution =>
      Hero5SettingCatalog.findOrFirst(Hero5SettingCatalog.resolutions, resolutionId);

  SettingOption get fps =>
      Hero5SettingCatalog.findOrFirst(Hero5SettingCatalog.fpsOptions, fpsId);

  SettingOption fovFor(Hero5SubMode subMode) {
    final opts = Hero5SettingCatalog.fovOptionsFor(subMode);
    final id = switch (subMode.primaryMode) {
      Hero5PrimaryMode.video => videoFovId,
      Hero5PrimaryMode.photo => photoFovId,
      Hero5PrimaryMode.multiShot => multiShotFovId,
    };
    return Hero5SettingCatalog.findOrFirst(opts, id);
  }

  SettingOption intervalFor(Hero5SubMode subMode) {
    final opts = Hero5SettingCatalog.intervalOptionsFor(subMode);
    final id = subMode.isVideoMode ? videoIntervalId : photoIntervalId;
    return Hero5SettingCatalog.findOrFirst(opts, id);
  }

  Hero5Settings copyWith({
    int? resolutionId,
    int? fpsId,
    int? videoFovId,
    int? photoFovId,
    int? multiShotFovId,
    int? videoIntervalId,
    int? photoIntervalId,
  }) {
    return Hero5Settings(
      resolutionId: resolutionId ?? this.resolutionId,
      fpsId: fpsId ?? this.fpsId,
      videoFovId: videoFovId ?? this.videoFovId,
      photoFovId: photoFovId ?? this.photoFovId,
      multiShotFovId: multiShotFovId ?? this.multiShotFovId,
      videoIntervalId: videoIntervalId ?? this.videoIntervalId,
      photoIntervalId: photoIntervalId ?? this.photoIntervalId,
    );
  }

  factory Hero5Settings.fromGpControlSettings(Map<String, dynamic> map) {
    int readInt(String key, int fallback) {
      final raw = map[key];
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return int.tryParse(raw?.toString() ?? '') ?? fallback;
    }

    return Hero5Settings(
      resolutionId: readInt('2', 1),
      fpsId: readInt('3', 8),
      videoFovId: readInt('4', 0),
      photoFovId: readInt('17', 0),
      multiShotFovId: readInt('28', 0),
      videoIntervalId: readInt('5', 2),
      photoIntervalId: readInt('30', 2),
    );
  }
}

/// Quick presets for Delayed Start (plus custom seconds entry).
class DelayPresets {
  static const List<int> quickSeconds = [0, 3, 5, 10, 30];

  static String formatShort(int seconds) {
    if (seconds <= 0) return 'Off';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    if (m > 0 && s == 0) return '${m}m';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }

  static String formatCountdownClock(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final m = safe ~/ 60;
    final s = safe % 60;
    if (m > 0) {
      return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '$safe';
  }
}
