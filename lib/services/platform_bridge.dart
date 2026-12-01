import 'dart:async';
import 'package:flutter/services.dart';

class BleWifiCredentials {
  const BleWifiCredentials({required this.ssid, required this.password});
  final String ssid;
  final String password;
}

/// Platform-agnostic bridge so all GoPro Dart logic stays iOS-ready.
abstract class PlatformBridge {
  Stream<Map<String, dynamic>> get events;

  Future<bool> requestPermissions();
  Future<bool> startBleScan();
  Future<void> stopBleScan();
  Future<BleWifiCredentials> wakeAndReadWifiCredentials(String bleAddress);
  Future<void> connectToWifiAp(String ssid, String password);
  Future<bool> bindExistingWifi();
  Future<void> unbindWifi();

  Future<void> enqueueDownload({
    required String id,
    required String url,
    required String filename,
    required bool isVideo,
    required bool isDemo,
  });
  Future<void> cancelDownloads();

  Future<void> startCountdown({
    required int delaySeconds,
    required bool muteCues,
    required bool cameraWarningBeep,
    required bool isDemo,
    required String modeLabel,
  });
  Future<void> cancelCountdown();

  Future<int?> startLivePreview();
  Future<void> stopLivePreview({bool sendCameraStop = true});
  Future<Map<String, dynamic>> getPreviewDiagnostics();
}

/// Android 10+ (API 29+) implementation backed by Kotlin MethodChannel & EventChannel.
class AndroidPlatformBridge implements PlatformBridge {
  static const _method = MethodChannel('com.hero5remote/native');
  static const _event = EventChannel('com.hero5remote/events');

  Stream<Map<String, dynamic>>? _cachedStream;

  @override
  Stream<Map<String, dynamic>> get events {
    _cachedStream ??= _event.receiveBroadcastStream().map((event) {
      if (event is Map) {
        return event.map((k, v) => MapEntry(k.toString(), v));
      }
      return <String, dynamic>{};
    }).asBroadcastStream();
    return _cachedStream!;
  }

  @override
  Future<bool> requestPermissions() async {
    final granted = await _method.invokeMethod<bool>('requestPermissions');
    return granted ?? false;
  }

  @override
  Future<bool> startBleScan() async {
    final ok = await _method.invokeMethod<bool>('startBleScan');
    return ok ?? false;
  }

  @override
  Future<void> stopBleScan() async {
    await _method.invokeMethod<void>('stopBleScan');
  }

  @override
  Future<BleWifiCredentials> wakeAndReadWifiCredentials(String bleAddress) async {
    final res = await _method.invokeMethod<Map<Object?, Object?>>(
      'wakeAndReadWifiCredentials',
      {'address': bleAddress},
    );
    return BleWifiCredentials(
      ssid: res?['ssid']?.toString() ?? '',
      password: res?['password']?.toString() ?? '',
    );
  }

  @override
  Future<void> connectToWifiAp(String ssid, String password) async {
    await _method.invokeMethod<void>(
      'connectToWifiAp',
      {'ssid': ssid, 'password': password},
    );
  }

  @override
  Future<bool> bindExistingWifi() async {
    final ok = await _method.invokeMethod<bool>('bindExistingWifi');
    return ok ?? false;
  }

  @override
  Future<void> unbindWifi() async {
    await _method.invokeMethod<void>('unbindWifi');
  }

  @override
  Future<void> enqueueDownload({
    required String id,
    required String url,
    required String filename,
    required bool isVideo,
    required bool isDemo,
  }) async {
    await _method.invokeMethod<void>('enqueueDownload', {
      'id': id,
      'url': url,
      'filename': filename,
      'isVideo': isVideo,
      'isDemo': isDemo,
    });
  }

  @override
  Future<void> cancelDownloads() async {
    await _method.invokeMethod<void>('cancelDownloads');
  }

  @override
  Future<void> startCountdown({
    required int delaySeconds,
    required bool muteCues,
    required bool cameraWarningBeep,
    required bool isDemo,
    required String modeLabel,
  }) async {
    await _method.invokeMethod<void>('startCountdown', {
      'delaySeconds': delaySeconds,
      'muteCues': muteCues,
      'cameraWarningBeep': cameraWarningBeep,
      'isDemo': isDemo,
      'modeLabel': modeLabel,
    });
  }

  @override
  Future<void> cancelCountdown() async {
    await _method.invokeMethod<void>('cancelCountdown');
  }

  @override
  Future<int?> startLivePreview() async {
    final id = await _method.invokeMethod<int>('startLivePreview');
    return id;
  }

  @override
  Future<void> stopLivePreview({bool sendCameraStop = true}) async {
    await _method.invokeMethod<void>(
      'stopLivePreview',
      {'sendCameraStop': sendCameraStop},
    );
  }

  @override
  Future<Map<String, dynamic>> getPreviewDiagnostics() async {
    final res = await _method.invokeMethod<Map<Object?, Object?>>('getPreviewDiagnostics');
    if (res == null) return const {};
    return res.map((k, v) => MapEntry(k.toString(), v));
  }
}
