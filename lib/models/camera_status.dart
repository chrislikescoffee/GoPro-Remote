import 'camera_mode.dart';
import 'camera_settings.dart';

class CameraStatus {
  const CameraStatus({
    this.cameraName = 'HERO5 Black',
    this.batteryPercent = 100,
    this.isRecording = false,
    this.recordingSeconds = 0,
    this.hilightsCount = 0,
    this.sdRemainingKB = 0,
    this.remainingVideoSeconds = 0,
    this.remainingPhotos = 0,
    this.sdCardInserted = true,
    this.subMode = Hero5SubMode.video,
    this.settings = const Hero5Settings(),
  });

  final String cameraName;
  final int batteryPercent;
  final bool isRecording;
  final int recordingSeconds;
  final int hilightsCount;
  final int sdRemainingKB;
  final int remainingVideoSeconds;
  final int remainingPhotos;
  final bool sdCardInserted;
  final Hero5SubMode subMode;
  final Hero5Settings settings;

  double get sdFreeGB => sdRemainingKB / (1024 * 1024);

  String get formattedVideoRemaining {
    final h = remainingVideoSeconds ~/ 3600;
    final m = (remainingVideoSeconds % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String get formattedRecordingTimer {
    final h = (recordingSeconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((recordingSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (recordingSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  CameraStatus copyWith({
    String? cameraName,
    int? batteryPercent,
    bool? isRecording,
    int? recordingSeconds,
    int? hilightsCount,
    int? sdRemainingKB,
    int? remainingVideoSeconds,
    int? remainingPhotos,
    bool? sdCardInserted,
    Hero5SubMode? subMode,
    Hero5Settings? settings,
  }) {
    return CameraStatus(
      cameraName: cameraName ?? this.cameraName,
      batteryPercent: batteryPercent ?? this.batteryPercent,
      isRecording: isRecording ?? this.isRecording,
      recordingSeconds: recordingSeconds ?? this.recordingSeconds,
      hilightsCount: hilightsCount ?? this.hilightsCount,
      sdRemainingKB: sdRemainingKB ?? this.sdRemainingKB,
      remainingVideoSeconds: remainingVideoSeconds ?? this.remainingVideoSeconds,
      remainingPhotos: remainingPhotos ?? this.remainingPhotos,
      sdCardInserted: sdCardInserted ?? this.sdCardInserted,
      subMode: subMode ?? this.subMode,
      settings: settings ?? this.settings,
    );
  }

  /// Parses Hero 5 Black `http://10.5.5.9/gp/gpControl/status` JSON payload.
  factory CameraStatus.fromGpControlJson(
    Map<String, dynamic> json, {
    String cameraName = 'HERO5 Black',
    int existingHilights = 0,
  }) {
    final statusMap = (json['status'] as Map<String, dynamic>?) ?? const {};
    final settingsMap = (json['settings'] as Map<String, dynamic>?) ?? const {};

    int readInt(String key, int fallback) {
      final raw = statusMap[key];
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return int.tryParse(raw?.toString() ?? '') ?? fallback;
    }

    final recording = readInt('8', 0) == 1;
    final modeId = readInt('43', 0);
    final subModeId = readInt('44', 0);
    final sdStatus = readInt('33', 0); // 0 = OK, 2 = No SD
    final batteryPct = readInt('70', -1);
    final batteryBars = readInt('2', 3); // fallback coarse bar level 0..3
    final resolvedBattery = batteryPct >= 0 && batteryPct <= 100
        ? batteryPct
        : (batteryBars.clamp(0, 4) * 25);

    return CameraStatus(
      cameraName: cameraName,
      batteryPercent: resolvedBattery,
      isRecording: recording,
      recordingSeconds: readInt('13', 0),
      hilightsCount: recording ? existingHilights : 0,
      sdRemainingKB: readInt('54', 0),
      remainingVideoSeconds: readInt('35', 0),
      remainingPhotos: readInt('34', 0),
      sdCardInserted: sdStatus != 2,
      subMode: Hero5SubMode.fromIds(modeId, subModeId),
      settings: Hero5Settings.fromGpControlSettings(settingsMap),
    );
  }
}
