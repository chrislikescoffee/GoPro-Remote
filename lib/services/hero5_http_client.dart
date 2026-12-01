import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/camera_mode.dart';
import '../models/camera_status.dart';
import '../models/media_item.dart';
import 'camera_client.dart';

/// Real GoPro Hero 5 Black Wi-Fi HTTP API client (`10.5.5.9` + `10.5.5.9:8080`).
class Hero5HttpClient implements CameraClient {
  Hero5HttpClient({
    required this.cameraName,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  static const _controlBase = 'http://10.5.5.9/gp/gpControl';
  static const _mediaListUrl = 'http://10.5.5.9:8080/gp/gpMediaList';
  static const _timeout = Duration(seconds: 6);

  final http.Client _http;
  int _sessionHilights = 0;

  @override
  final String cameraName;

  @override
  bool get isDemo => false;

  Future<http.Response> _get(String url) async {
    final res = await _http.get(Uri.parse(url)).timeout(_timeout);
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
    final res = await _get(_mediaListUrl);
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    return MediaGroup.parseGpMediaList(json);
  }

  @override
  Future<void> deleteFile(MediaFile file) async {
    final encodedPath = Uri.encodeQueryComponent(file.relativePath);
    await _get('$_controlBase/command/storage/delete?p=$encodedPath');
  }

  @override
  void dispose() {
    _http.close();
  }
}
