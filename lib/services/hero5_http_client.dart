import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/camera_mode.dart';
import '../models/camera_status.dart';
import '../models/media_item.dart';
import 'camera_client.dart';

/// Real GoPro Hero 5 Black Wi-Fi HTTP API client (`http://10.5.5.9`).
class Hero5HttpClient implements CameraClient {
  Hero5HttpClient({
    required this.cameraName,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  static const _controlBase = 'http://10.5.5.9/gp/gpControl';
  static const _primaryMediaOrigin = 'http://10.5.5.9';
  static const _fallbackMediaOrigin = 'http://10.5.5.9:8080';
  static const _controlTimeout = Duration(seconds: 6);
  static const _mediaListTimeout = Duration(seconds: 15);

  final http.Client _http;
  int _sessionHilights = 0;
  String _resolvedMediaOrigin = _primaryMediaOrigin;

  @override
  final String cameraName;

  @override
  bool get isDemo => false;

  Future<http.Response> _get(String url, {Duration timeout = _controlTimeout}) async {
    final res = await _http.get(Uri.parse(url)).timeout(timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HERO5 returned HTTP ${res.statusCode} for $url');
    }
    return res;
  }

  @override
  Future<CameraStatus> fetchStatus() async {
    final res = await _get('$_controlBase/status');
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final status = CameraStatus.fromGpControlJson(
      json,
      cameraName: cameraName,
      existingHilights: _sessionHilights,
    );
    if (!status.isRecording) {
      _sessionHilights = 0;
    }
    return status;
  }

  @override
  Future<void> setSubMode(Hero5SubMode subMode) async {
    await _get(
      '$_controlBase/command/sub_mode?mode=${subMode.primaryMode.id}&sub_mode=${subMode.subModeId}',
    );
  }

  @override
  Future<void> setSetting(int settingId, int optionId) async {
    await _get('$_controlBase/setting/$settingId/$optionId');
  }

  @override
  Future<void> startShutter() async {
    _sessionHilights = 0;
    await _get('$_controlBase/command/shutter?p=1');
  }

  @override
  Future<void> stopShutter() async {
    await _get('$_controlBase/command/shutter?p=0');
    _sessionHilights = 0;
  }

  @override
  Future<void> addHiLightTag() async {
    await _get('$_controlBase/command/storage/tag_moment');
    _sessionHilights += 1;
  }

  @override
  Future<void> setLocate(bool enabled) async {
    await _get('$_controlBase/command/system/locate?p=${enabled ? 1 : 0}');
  }

  @override
  Future<void> sleep() async {
    await _get('$_controlBase/command/system/sleep');
  }

  @override
  Future<List<MediaGroup>> fetchMediaList() async {
    final origins = _resolvedMediaOrigin == _primaryMediaOrigin
        ? const [_primaryMediaOrigin, _fallbackMediaOrigin]
        : const [_fallbackMediaOrigin, _primaryMediaOrigin];

    final errors = <String>[];
    for (final origin in origins) {
      final url = '$origin/gp/gpMediaList';
      try {
        final res = await _get(url, timeout: _mediaListTimeout);
        final decoded = jsonDecode(res.body);
        if (decoded is! Map<String, dynamic> || !decoded.containsKey('media')) {
          final preview = res.body.length > 80 ? res.body.substring(0, 80) : res.body;
          errors.add('$origin → HTTP ${res.statusCode} missing "media" key ($preview)');
          continue;
        }
        _resolvedMediaOrigin = origin;
        return MediaGroup.parseGpMediaList(decoded, baseOrigin: origin);
      } catch (e) {
        errors.add('$origin → ${e.toString().replaceFirst('Exception: ', '')}');
      }
    }

    throw Exception(errors.join(' | '));
  }

  @override
  Future<void> deleteFile(MediaFile file) async {
    final encodedPath = Uri.encodeQueryComponent(file.relativePath);
    await _get('$_controlBase/command/storage/delete?p=$encodedPath');
  }

  @override
  Future<List<DiagnosticProbeResult>> runDiagnostics() async {
    final targets = [
      ('Control Status (:80)', '$_controlBase/status'),
      ('Media List (:80)', '$_primaryMediaOrigin/gp/gpMediaList'),
      ('Media List (:8080)', '$_fallbackMediaOrigin/gp/gpMediaList'),
    ];
    final results = <DiagnosticProbeResult>[];
    for (final (label, url) in targets) {
      final sw = Stopwatch()..start();
      try {
        final res = await _http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
        sw.stop();
        final compactBody = res.body.replaceAll(RegExp(r'\s+'), ' ').trim();
        final snippet = compactBody.length > 180
            ? '${compactBody.substring(0, 180)}…'
            : compactBody;
        final ok = res.statusCode >= 200 && res.statusCode < 300;
        results.add(
          DiagnosticProbeResult(
            label: label,
            url: url,
            ok: ok,
            summary: 'HTTP ${res.statusCode} (${res.bodyBytes.length} B)',
            latencyMs: sw.elapsedMilliseconds,
            snippet: snippet,
          ),
        );
      } catch (e) {
        sw.stop();
        results.add(
          DiagnosticProbeResult(
            label: label,
            url: url,
            ok: false,
            summary: e.toString().replaceFirst('Exception: ', ''),
            latencyMs: sw.elapsedMilliseconds,
          ),
        );
      }
    }
    return results;
  }

  @override
  void dispose() {
    _http.close();
  }
}
