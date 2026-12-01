import '../models/camera_mode.dart';
import '../models/camera_status.dart';
import '../models/media_item.dart';

class DiagnosticProbeResult {
  const DiagnosticProbeResult({
    required this.label,
    required this.url,
    required this.ok,
    required this.summary,
    this.latencyMs = 0,
    this.snippet = '',
  });

  final String label;
  final String url;
  final bool ok;
  final String summary;
  final int latencyMs;
  final String snippet;
}

/// Unified Hero 5 Black camera control & media contract.
/// Implemented by both [Hero5HttpClient] (real hardware) and [DemoCameraClient] (simulator).
abstract class CameraClient {
  bool get isDemo;
  String get cameraName;

  Future<CameraStatus> fetchStatus();
  Future<void> setSubMode(Hero5SubMode subMode);
  Future<void> setSetting(int settingId, int optionId);
  Future<void> startShutter();
  Future<void> stopShutter();
  Future<void> addHiLightTag();
  Future<void> setLocate(bool enabled);
  Future<void> sleep();

  Future<List<MediaGroup>> fetchMediaList();
  Future<void> deleteFile(MediaFile file);
  Future<List<DiagnosticProbeResult>> runDiagnostics();
  void dispose();
}
