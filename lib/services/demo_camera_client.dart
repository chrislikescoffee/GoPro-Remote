import 'dart:async';
import 'dart:ui';
import '../models/camera_mode.dart';
import '../models/camera_settings.dart';
import '../models/camera_status.dart';
import '../models/media_item.dart';
import 'camera_client.dart';

/// Full-fidelity Simulated GoPro Hero 5 Black for development & emulator testing.
class DemoCameraClient implements CameraClient {
  DemoCameraClient() {
    _mediaGroups = _buildSampleMedia();
  }

  @override
  bool get isDemo => true;

  @override
  String get cameraName => 'HERO5 Black (Demo)';

  CameraStatus _status = const CameraStatus(
    cameraName: 'HERO5 Black (Demo)',
    batteryPercent: 78,
    isRecording: false,
    recordingSeconds: 0,
    hilightsCount: 0,
    sdRemainingKB: 43201331, // ~41.2 GB
    remainingVideoSeconds: 6480, // 1h 48m
    remainingPhotos: 4210,
    sdCardInserted: true,
    subMode: Hero5SubMode.video,
    settings: Hero5Settings(),
  );

  late List<MediaGroup> _mediaGroups;
  DateTime? _recordingStartedAt;
  int _captureCounter = 143;

  @override
  Future<CameraStatus> fetchStatus() async {
    if (_status.isRecording && _recordingStartedAt != null) {
      final elapsed = DateTime.now().difference(_recordingStartedAt!).inSeconds;
      _status = _status.copyWith(recordingSeconds: elapsed);
    }
    return _status;
  }

  @override
  Future<void> setSubMode(Hero5SubMode subMode) async {
    if (_status.isRecording) return;
    _status = _status.copyWith(subMode: subMode);
  }

  @override
  Future<void> setSetting(int settingId, int optionId) async {
    if (_status.isRecording) return;
    final s = _status.settings;
    final updated = switch (settingId) {
      Hero5SettingCatalog.settingVideoResolution => s.copyWith(resolutionId: optionId),
      Hero5SettingCatalog.settingVideoFps => s.copyWith(fpsId: optionId),
      Hero5SettingCatalog.settingVideoFov => s.copyWith(videoFovId: optionId),
      Hero5SettingCatalog.settingPhotoFov => s.copyWith(photoFovId: optionId),
      Hero5SettingCatalog.settingMultiShotFov => s.copyWith(multiShotFovId: optionId),
      Hero5SettingCatalog.settingVideoTlInterval => s.copyWith(videoIntervalId: optionId),
      Hero5SettingCatalog.settingPhotoTlInterval => s.copyWith(photoIntervalId: optionId),
      _ => s,
    };
    _status = _status.copyWith(settings: updated);
  }

  @override
  Future<void> startShutter() async {
    final now = DateTime.now();
    if (!_status.subMode.isContinuous) {
      // Single-shot Photo or Burst immediately adds media to simulated SD card
      final numStr = (_captureCounter++).toString().padLeft(4, '0');
      if (_status.subMode == Hero5SubMode.burst) {
        final files = List.generate(
          6,
          (i) => MediaFile(
            id: '100GOPRO/G003${numStr}_${i + 1}.JPG',
            directory: '100GOPRO',
            filename: 'G0030${(100 + i)}.JPG',
            sizeBytes: 4900000,
            modifiedAt: now,
            type: MediaType.photo,
            isDemo: true,
            demoPalette: const [Color(0xFF0E7490), Color(0xFF22D3EE)],
            demoLabel: 'Burst Frame #${i + 1}',
          ),
        );
        _mediaGroups.insert(
          0,
          MediaGroup(
            id: 'demo_burst_$numStr',
            directory: '100GOPRO',
            coverFile: files.first,
            files: files,
            stackType: MediaStackType.burst,
            totalCountOverride: 30,
          ),
        );
        _status = _status.copyWith(
          remainingPhotos: (_status.remainingPhotos - 30).clamp(0, 99999),
        );
      } else {
        final file = MediaFile(
          id: '100GOPRO/GOPR$numStr.JPG',
          directory: '100GOPRO',
          filename: 'GOPR$numStr.JPG',
          sizeBytes: 5100000,
          modifiedAt: now,
          type: MediaType.photo,
          isDemo: true,
          demoPalette: const [Color(0xFF1D4ED8), Color(0xFF38BDF8)],
          demoLabel: '${_status.subMode.label} · 12MP',
        );
        _mediaGroups.insert(
          0,
          MediaGroup(
            id: file.id,
            directory: '100GOPRO',
            coverFile: file,
            files: [file],
            stackType: MediaStackType.none,
          ),
        );
        _status = _status.copyWith(
          remainingPhotos: (_status.remainingPhotos - 1).clamp(0, 99999),
        );
      }
      return;
    }

    _recordingStartedAt = now;
    _status = _status.copyWith(
      isRecording: true,
      recordingSeconds: 0,
      hilightsCount: 0,
    );
  }

  @override
  Future<void> stopShutter() async {
    if (!_status.isRecording) return;
    final elapsed = _recordingStartedAt != null
        ? DateTime.now().difference(_recordingStartedAt!).inSeconds.clamp(1, 36000)
        : 3;
    _recordingStartedAt = null;

    final numStr = (_captureCounter++).toString().padLeft(4, '0');
    final file = MediaFile(
      id: '100GOPRO/GOPR$numStr.MP4',
      directory: '100GOPRO',
      filename: 'GOPR$numStr.MP4',
      sizeBytes: elapsed * 7500000,
      modifiedAt: DateTime.now(),
      type: MediaType.video,
      durationSeconds: elapsed,
      hasLrv: true,
      isDemo: true,
      demoPalette: const [Color(0xFF0F4C75), Color(0xFF00D4FF)],
      demoLabel: '${_status.settings.resolution.shortLabel} · ${_status.settings.fps.shortLabel}',
    );
    _mediaGroups.insert(
      0,
      MediaGroup(
        id: file.id,
        directory: '100GOPRO',
        coverFile: file,
        files: [file],
        stackType: MediaStackType.none,
      ),
    );
    _status = _status.copyWith(
      isRecording: false,
      recordingSeconds: 0,
      hilightsCount: 0,
    );
  }

  @override
  Future<void> addHiLightTag() async {
    if (!_status.isRecording) return;
    _status = _status.copyWith(hilightsCount: _status.hilightsCount + 1);
  }

  @override
  Future<void> setLocate(bool enabled) async {}

  @override
  Future<void> sleep() async {
    _recordingStartedAt = null;
    _status = _status.copyWith(isRecording: false, recordingSeconds: 0);
  }

  @override
  Future<List<MediaGroup>> fetchMediaList() async {
    return List<MediaGroup>.unmodifiable(_mediaGroups);
  }

  @override
  Future<void> deleteFile(MediaFile file) async {
    final updated = <MediaGroup>[];
    for (final group in _mediaGroups) {
      final remaining = group.files.where((f) => f.id != file.id).toList();
      if (remaining.isEmpty) continue;
      updated.add(
        MediaGroup(
          id: group.id,
          directory: group.directory,
          coverFile: remaining.first,
          files: remaining,
          stackType: remaining.length > 1 ? group.stackType : MediaStackType.none,
        ),
      );
    }
    _mediaGroups = updated;
  }

  @override
  Future<List<DiagnosticProbeResult>> runDiagnostics() async {
    return const [
      DiagnosticProbeResult(
        label: 'Control Status (:80)',
        url: 'http://10.5.5.9/gp/gpControl/status',
        ok: true,
        summary: 'Simulated OK (Demo Mode)',
        latencyMs: 12,
        snippet: '{"status":{"8":0,"70":78}}',
      ),
      DiagnosticProbeResult(
        label: 'Media List (:80)',
        url: 'http://10.5.5.9/gp/gpMediaList',
        ok: true,
        summary: 'Simulated OK (6 demo groups)',
        latencyMs: 18,
        snippet: '{"media":[{"d":"100GOPRO","fs":[...]}]}',
      ),
    ];
  }

  @override
  void dispose() {}

  List<MediaGroup> _buildSampleMedia() {
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final threeDaysAgo = now.subtract(const Duration(days: 3));

    final coastVideo = MediaFile(
      id: '100GOPRO/GOPR0142.MP4',
      directory: '100GOPRO',
      filename: 'GOPR0142.MP4',
      sizeBytes: 1174405120,
      modifiedAt: now.subtract(const Duration(minutes: 18)),
      type: MediaType.video,
      durationSeconds: 134,
      hasLrv: true,
      isDemo: true,
      demoPalette: const [Color(0xFF0F4C75), Color(0xFF3282B8)],
      demoLabel: 'Coastal Ride · 4K30',
    );

    final chapters = [
      MediaFile(
        id: '100GOPRO/GOPR0141.MP4',
        directory: '100GOPRO',
        filename: 'GOPR0141.MP4',
        sizeBytes: 4173332480,
        modifiedAt: now.subtract(const Duration(hours: 1)),
        type: MediaType.video,
        durationSeconds: 530,
        hasLrv: true,
        isDemo: true,
        demoPalette: const [Color(0xFF1E3A2F), Color(0xFF3B7A57)],
        demoLabel: 'Chapter 1 · 08:50',
      ),
      MediaFile(
        id: '100GOPRO/GP010141.MP4',
        directory: '100GOPRO',
        filename: 'GP010141.MP4',
        sizeBytes: 4173332480,
        modifiedAt: now.subtract(const Duration(hours: 1)),
        type: MediaType.video,
        durationSeconds: 530,
        hasLrv: true,
        isDemo: true,
        demoPalette: const [Color(0xFF1E3A2F), Color(0xFF3B7A57)],
        demoLabel: 'Chapter 2 · 08:50',
      ),
      MediaFile(
        id: '100GOPRO/GP020141.MP4',
        directory: '100GOPRO',
        filename: 'GP020141.MP4',
        sizeBytes: 3607101440,
        modifiedAt: now.subtract(const Duration(hours: 1)),
        type: MediaType.video,
        durationSeconds: 398,
        hasLrv: true,
        isDemo: true,
        demoPalette: const [Color(0xFF1E3A2F), Color(0xFF3B7A57)],
        demoLabel: 'Chapter 3 · 06:38',
      ),
    ];

    final burstFiles = List.generate(
      6,
      (i) => MediaFile(
        id: '100GOPRO/G001013${8 + i}.JPG',
        directory: '100GOPRO',
        filename: 'G001013${8 + i}.JPG',
        sizeBytes: 4928307,
        modifiedAt: now.subtract(const Duration(hours: 2)),
        type: MediaType.photo,
        isDemo: true,
        demoPalette: const [Color(0xFF7C2D12), Color(0xFFEA580C)],
        demoLabel: 'Burst Frame #${i + 1}',
      ),
    );

    final nightPhoto = MediaFile(
      id: '100GOPRO/GOPR0135.JPG',
      directory: '100GOPRO',
      filename: 'GOPR0135.JPG',
      sizeBytes: 5033164,
      modifiedAt: yesterday,
      type: MediaType.photo,
      isDemo: true,
      demoPalette: const [Color(0xFF1E1B4B), Color(0xFF4338CA)],
      demoLabel: 'Night Sky · 12MP',
    );

    final tlFiles = List.generate(
      5,
      (i) => MediaFile(
        id: '100GOPRO/G00201${15 + i}.JPG',
        directory: '100GOPRO',
        filename: 'G00201${15 + i}.JPG',
        sizeBytes: 4823449,
        modifiedAt: yesterday.subtract(const Duration(hours: 2)),
        type: MediaType.photo,
        isDemo: true,
        demoPalette: const [Color(0xFF581C87), Color(0xFFDB2777)],
        demoLabel: 'Sunset Frame #${(i + 1) * 36}',
      ),
    );

    final surfVideo = MediaFile(
      id: '100GOPRO/GOPR0129.MP4',
      directory: '100GOPRO',
      filename: 'GOPR0129.MP4',
      sizeBytes: 298844160,
      modifiedAt: threeDaysAgo,
      type: MediaType.video,
      durationSeconds: 47,
      hasLrv: true,
      isDemo: true,
      demoPalette: const [Color(0xFF064E3B), Color(0xFF0D9488)],
      demoLabel: 'Surf Session · 1080p60',
    );

    return [
      MediaGroup(
        id: coastVideo.id,
        directory: coastVideo.directory,
        coverFile: coastVideo,
        files: [coastVideo],
        stackType: MediaStackType.none,
      ),
      MediaGroup(
        id: '100GOPRO/0141',
        directory: '100GOPRO',
        coverFile: chapters.first,
        files: chapters,
        stackType: MediaStackType.chapters,
      ),
      MediaGroup(
        id: '100GOPRO/burst_0138',
        directory: '100GOPRO',
        coverFile: burstFiles.first,
        files: burstFiles,
        stackType: MediaStackType.burst,
        totalCountOverride: 30,
      ),
      MediaGroup(
        id: nightPhoto.id,
        directory: nightPhoto.directory,
        coverFile: nightPhoto,
        files: [nightPhoto],
        stackType: MediaStackType.none,
      ),
      MediaGroup(
        id: '100GOPRO/tl_0115',
        directory: '100GOPRO',
        coverFile: tlFiles.first,
        files: tlFiles,
        stackType: MediaStackType.timeLapse,
        totalCountOverride: 180,
      ),
      MediaGroup(
        id: surfVideo.id,
        directory: surfVideo.directory,
        coverFile: surfVideo,
        files: [surfVideo],
        stackType: MediaStackType.none,
      ),
    ];
  }
}
