import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/camera_mode.dart';
import '../models/camera_status.dart';
import '../models/download_task.dart';
import '../models/media_item.dart';
import '../models/remembered_camera.dart';
import '../services/camera_client.dart';
import '../services/demo_camera_client.dart';
import '../services/hero5_http_client.dart';
import '../services/platform_bridge.dart';
import '../services/preview_stream_service.dart';
import '../services/storage_service.dart';

enum ConnectionPhase { disconnected, connecting, connected }

enum MediaFilter { all, video, photo }

class Hero5Controller extends ChangeNotifier {
  Hero5Controller({
    PlatformBridge? bridge,
    StorageService? storage,
    PreviewStreamService? previewStream,
  })  : _bridge = bridge ?? AndroidPlatformBridge(),
        _storage = storage ?? StorageService() {
    this.previewStream = previewStream ?? AndroidPreviewStreamService(_bridge);
  }

  final PlatformBridge _bridge;
  final StorageService _storage;
  late final PreviewStreamService previewStream;

  CameraClient? _client;
  StreamSubscription<Map<String, dynamic>>? _nativeEventSub;
  StreamSubscription<PreviewStreamState>? _previewStateSub;
  Timer? _pollTimer;
  Timer? _fallbackCountdownTimer;
  Timer? _locateOffTimer;
  int _consecutivePollFailures = 0;

  bool _previewEnabled = true;
  bool _wasRecordingLastPoll = false;
  bool _pausePolling = false;
  bool _fallbackLocateActive = false;

  // App-level preferences
  ThemeMode _themeMode = ThemeMode.dark;
  bool _muteCountdownCues = false;
  bool _cameraWarningBeep = false;
  RememberedCamera? _rememberedCamera;
  final Set<String> _savedMediaIds = {};

  // Connection & BLE discovery state
  ConnectionPhase _connectionPhase = ConnectionPhase.disconnected;
  String _connectionStepMessage = '';
  String? _lastErrorMessage;
  bool _isScanningBle = false;
  final List<DiscoveredBleCamera> _discoveredCameras = [];

  // Navigation
  int _activeTabIndex = 0; // 0 = CAMERA, 1 = MEDIA

  // Live Camera Telemetry
  CameraStatus _status = const CameraStatus();
  bool _locateActive = false;

  // Delayed Start state
  int _armedDelaySeconds = 0; // 0 = Off; auto-resets to 0 after triggering
  int _countdownRemainingSeconds = 0;
  bool _isCountingDown = false;

  // Media Gallery & Downloads
  List<MediaGroup> _mediaGroups = const [];
  bool _isLoadingMedia = false;
  String? _mediaError;
  MediaFilter _mediaFilter = MediaFilter.all;
  bool _selectMode = false;
  final Set<String> _selectedGroupIds = {};
  final List<DownloadTask> _downloadQueue = [];

  // Transient UI feedback messages
  String? _bannerNotice;
  String? _alertDialogTitle;
  String? _alertDialogMessage;

  // Getters
  ThemeMode get themeMode => _themeMode;
  bool get muteCountdownCues => _muteCountdownCues;
  bool get cameraWarningBeep => _cameraWarningBeep;
  RememberedCamera? get rememberedCamera => _rememberedCamera;
  bool get isDemoMode => _client?.isDemo ?? false;

  ConnectionPhase get connectionPhase => _connectionPhase;
  bool get isConnected => _connectionPhase == ConnectionPhase.connected;
  bool get isConnecting => _connectionPhase == ConnectionPhase.connecting;
  String get connectionStepMessage => _connectionStepMessage;
  String? get lastErrorMessage => _lastErrorMessage;
  bool get isScanningBle => _isScanningBle;
  List<DiscoveredBleCamera> get discoveredCameras => List.unmodifiable(_discoveredCameras);

  int get activeTabIndex => _activeTabIndex;
  CameraStatus get status => _status;
  bool get locateActive => _locateActive;
  bool get previewEnabled => _previewEnabled;
  PreviewStreamState get previewState => previewStream.currentState;
  int? get previewTextureId => previewStream.textureId;
  double get previewAspectRatio => previewStream.aspectRatio;
  String? get previewErrorMessage => previewStream.errorMessage;

  /// HERO5 Black hardware pauses UDP live preview when recording 4K or >=120fps.
  bool get _isHighResRecording {
    if (!_status.isRecording) return false;
    final resId = _status.settings.resolutionId;
    final fpsId = _status.settings.fpsId;
    return resId == 1 /* 4K */ || fpsId == 1 /* 120fps */;
  }

  int get armedDelaySeconds => _armedDelaySeconds;
  int get countdownRemainingSeconds => _countdownRemainingSeconds;
  bool get isCountingDown => _isCountingDown;

  /// Mode and capture settings lock while recording OR actively counting down.
  bool get controlsLocked => _status.isRecording || _isCountingDown;

  List<MediaGroup> get mediaGroups => _mediaGroups;
  bool get isLoadingMedia => _isLoadingMedia;
  String? get mediaError => _mediaError;
  MediaFilter get mediaFilter => _mediaFilter;
  bool get selectMode => _selectMode;
  Set<String> get selectedGroupIds => Set.unmodifiable(_selectedGroupIds);
  List<DownloadTask> get downloadQueue => List.unmodifiable(_downloadQueue);
  Set<String> get savedMediaIds => Set.unmodifiable(_savedMediaIds);

  String? get bannerNotice => _bannerNotice;
  String? get alertDialogTitle => _alertDialogTitle;
  String? get alertDialogMessage => _alertDialogMessage;

  List<MediaGroup> get filteredMediaGroups {
    return _mediaGroups.where((g) {
      return switch (_mediaFilter) {
        MediaFilter.all => true,
        MediaFilter.video => g.type == MediaType.video,
        MediaFilter.photo => g.type == MediaType.photo,
      };
    }).toList();
  }

  bool isFileSaved(MediaFile file) => _savedMediaIds.contains(file.id);

  bool isGroupSaved(MediaGroup group) =>
      group.files.isNotEmpty && group.files.every((f) => _savedMediaIds.contains(f.id));

  Future<void> initialize() async {
    _themeMode = await _storage.loadThemeMode();
    _muteCountdownCues = await _storage.loadMuteCountdownCues();
    _cameraWarningBeep = await _storage.loadCameraWarningBeep();
    _rememberedCamera = await _storage.loadRememberedCamera();
    _savedMediaIds
      ..clear()
      ..addAll(await _storage.loadSavedMediaIds());

    try {
      _nativeEventSub = _bridge.events.listen(_handleNativeEvent, onError: (_) {});
    } catch (_) {
      // Safe fallback in non-Android / unit test environments
    }
    _previewStateSub = previewStream.stateStream.listen((_) => notifyListeners());
    notifyListeners();
  }

  void clearBannerNotice() {
    _bannerNotice = null;
    notifyListeners();
  }

  void clearAlertDialog() {
    _alertDialogTitle = null;
    _alertDialogMessage = null;
    notifyListeners();
  }

  void _emitNotice(String message) {
    _bannerNotice = message;
    notifyListeners();
  }

  void _emitAlert(String title, String message) {
    _alertDialogTitle = title;
    _alertDialogMessage = message;
    notifyListeners();
  }

  void setActiveTab(int index) {
    if (_activeTabIndex == index) return;
    _activeTabIndex = index;
    if (index == 1) {
      // Stop live preview first, give HERO5 a short beat to free Wi-Fi/HTTP, then load Media
      unawaited(_enterMediaTab());
    } else if (index == 0 && isConnected && _previewEnabled) {
      unawaited(previewStream.startPreview(isDemo: isDemoMode));
    }
    notifyListeners();
  }

  Future<void> _enterMediaTab() async {
    await previewStream.stopPreview(sendCameraStop: true);
    if (!isDemoMode) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    if (_activeTabIndex == 1 && isConnected && (_mediaGroups.isEmpty || _mediaError != null)) {
      await refreshMedia();
    }
  }

  Future<void> toggleLivePreview() async {
    _previewEnabled = !_previewEnabled;
    if (!isConnected || _activeTabIndex != 0) {
      notifyListeners();
      return;
    }
    if (_previewEnabled) {
      await previewStream.startPreview(isDemo: isDemoMode);
    } else {
      await previewStream.stopPreview(sendCameraStop: true);
    }
    notifyListeners();
  }

  Future<void> retryLivePreview() async {
    if (!isConnected || _activeTabIndex != 0) return;
    _previewEnabled = true;
    await previewStream.startPreview(isDemo: isDemoMode);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _storage.saveThemeMode(mode);
    notifyListeners();
  }

  Future<void> setMuteCountdownCues(bool mute) async {
    _muteCountdownCues = mute;
    await _storage.saveMuteCountdownCues(mute);
    notifyListeners();
  }

  Future<void> setCameraWarningBeep(bool enabled) async {
    _cameraWarningBeep = enabled;
    await _storage.saveCameraWarningBeep(enabled);
    notifyListeners();
  }

  void setArmedDelaySeconds(int seconds) {
    if (controlsLocked) {
      _emitNotice('Cannot change delay while active');
      return;
    }
    _armedDelaySeconds = seconds.clamp(0, 3600);
    notifyListeners();
  }

  // ==================== CONNECTION & BLE DISCOVERY ====================

  Future<void> startBleScan() async {
    _lastErrorMessage = null;
    _discoveredCameras.clear();
    notifyListeners();

    try {
      final granted = await _bridge.requestPermissions();
      if (!granted) {
        _lastErrorMessage = 'Bluetooth & notification permissions are required to discover your HERO5 Black.';
        notifyListeners();
        return;
      }
      final ok = await _bridge.startBleScan();
      if (!ok) {
        _lastErrorMessage = 'Please turn on Bluetooth to scan for your HERO5 Black.';
      } else {
        _isScanningBle = true;
      }
    } catch (e) {
      _lastErrorMessage = 'BLE scan unavailable: $e';
    }
    notifyListeners();
  }

  Future<void> stopBleScan() async {
    if (!_isScanningBle) return;
    _isScanningBle = false;
    try {
      await _bridge.stopBleScan();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> connectViaBle(RememberedCamera camera) async {
    await stopBleScan();
    _lastErrorMessage = null;
    _connectionPhase = ConnectionPhase.connecting;
    _connectionStepMessage = 'Waking ${camera.name} via Bluetooth…';
    notifyListeners();

    try {
      await _bridge.requestPermissions();
      final creds = await _bridge.wakeAndReadWifiCredentials(camera.bleAddress);
      final ssid = creds.ssid.isNotEmpty ? creds.ssid : camera.wifiSsid;
      final pass = creds.password.isNotEmpty ? creds.password : camera.wifiPassword;

      if (ssid.isEmpty) {
        throw Exception(
          'Connected over BLE but could not read Wi-Fi SSID. Turn Wi-Fi on in HERO5 Connections or use Manual Wi-Fi Fallback.',
        );
      }

      final updatedCamera = camera.copyWith(wifiSsid: ssid, wifiPassword: pass);
      _rememberedCamera = updatedCamera;
      await _storage.saveRememberedCamera(updatedCamera);

      _connectionStepMessage = 'Joining GoPro Wi-Fi ($ssid)…';
      notifyListeners();
      await _bridge.connectToWifiAp(ssid, pass);

      _connectionStepMessage = 'Verifying HERO5 Black HTTP control…';
      notifyListeners();
      await _finalizeHttpConnection(updatedCamera.name);
    } catch (e) {
      await _bridge.unbindWifi().catchError((_) {});
      _connectionPhase = ConnectionPhase.disconnected;
      _connectionStepMessage = '';
      _lastErrorMessage = _cleanError(e);
      notifyListeners();
    }
  }

  Future<void> connectManualWifiFallback() async {
    await stopBleScan();
    _lastErrorMessage = null;
    _connectionPhase = ConnectionPhase.connecting;
    _connectionStepMessage = 'Binding to active GoPro Wi-Fi (10.5.5.9)…';
    notifyListeners();

    try {
      await _bridge.requestPermissions().catchError((_) => false);
      final bound = await _bridge.bindExistingWifi();
      if (!bound) {
        throw Exception(
          'No active Wi-Fi network found. Connect your phone to your HERO5 Wi-Fi in Android Settings first.',
        );
      }
      await _finalizeHttpConnection(_rememberedCamera?.name ?? 'HERO5 Black');
    } catch (e) {
      await _bridge.unbindWifi().catchError((_) {});
      _connectionPhase = ConnectionPhase.disconnected;
      _connectionStepMessage = '';
      _lastErrorMessage = _cleanError(e);
      notifyListeners();
    }
  }

  Future<void> _finalizeHttpConnection(String name) async {
    final client = Hero5HttpClient(cameraName: name);
    try {
      // Hero 5 Wi-Fi AP can take ~1-2s after association to answer HTTP
      CameraStatus? status;
      Object? lastErr;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          status = await client.fetchStatus();
          break;
        } catch (err) {
          lastErr = err;
          await Future<void>.delayed(const Duration(milliseconds: 700));
        }
      }
      if (status == null) {
        client.dispose();
        throw lastErr ?? Exception('HERO5 Black did not respond at 10.5.5.9.');
      }

      _client?.dispose();
      _client = client;
      _status = status;
      _connectionPhase = ConnectionPhase.connected;
      _connectionStepMessage = '';
      _consecutivePollFailures = 0;
      _activeTabIndex = 0;
      _wasRecordingLastPoll = status.isRecording;
      _mediaError = null;
      _startPolling();
      notifyListeners();
      if (_previewEnabled) {
        unawaited(previewStream.startPreview(isDemo: false));
      }
    } catch (_) {
      client.dispose();
      rethrow;
    }
  }

  Future<void> connectDemoCamera() async {
    await stopBleScan();
    _lastErrorMessage = null;
    _client?.dispose();
    final demo = DemoCameraClient();
    _client = demo;
    _status = await demo.fetchStatus();
    _connectionPhase = ConnectionPhase.connected;
    _connectionStepMessage = '';
    _activeTabIndex = 0;

    // Pre-mark two demo items as saved so the Saved badge is visible immediately
    _savedMediaIds.add('100GOPRO/GOPR0142.MP4');
    _savedMediaIds.add('100GOPRO/GOPR0135.JPG');

    _mediaGroups = await demo.fetchMediaList();
    _wasRecordingLastPoll = false;
    _startPolling();
    if (_previewEnabled) {
      unawaited(previewStream.startPreview(isDemo: true));
    }
    _emitNotice('Connected to Simulated HERO5 Black');
    notifyListeners();
  }

  Future<void> disconnect({bool putCameraToSleep = false}) async {
    if (_isCountingDown) {
      await cancelCountdown();
    }
    await previewStream.stopPreview(sendCameraStop: !isDemoMode && !putCameraToSleep);
    if (putCameraToSleep && _client != null) {
      try {
        if (_status.isRecording) {
          await _client!.stopShutter();
        }
        await _client!.sleep();
      } catch (_) {}
    }

    _pollTimer?.cancel();
    _pollTimer = null;
    _locateOffTimer?.cancel();
    _locateActive = false;

    final wasDemo = isDemoMode;
    _client?.dispose();
    _client = null;

    if (!wasDemo) {
      await _bridge.unbindWifi().catchError((_) {});
    }

    _connectionPhase = ConnectionPhase.disconnected;
    _connectionStepMessage = '';
    _status = const CameraStatus();
    _mediaGroups = const [];
    _mediaError = null;
    _selectMode = false;
    _selectedGroupIds.clear();
    _armedDelaySeconds = 0;
    notifyListeners();
  }

  Future<void> forgetRememberedCamera() async {
    await _storage.forgetRememberedCamera();
    _rememberedCamera = null;
    notifyListeners();
  }

  // ==================== STATUS POLLING ====================

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final client = _client;
      if (client == null || _connectionPhase != ConnectionPhase.connected || _pausePolling) return;
      try {
        final next = await client.fetchStatus();
        _consecutivePollFailures = 0;
        final stoppedRecording = _wasRecordingLastPoll && !next.isRecording;
        _wasRecordingLastPoll = next.isRecording;
        _status = next;
        notifyListeners();

        // Auto-resume live preview once high-res recording finishes
        if (stoppedRecording &&
            _activeTabIndex == 0 &&
            _previewEnabled &&
            previewStream.currentState == PreviewStreamState.pausedByHighResRecording) {
          unawaited(previewStream.startPreview(isDemo: isDemoMode));
        }
      } catch (_) {
        _consecutivePollFailures += 1;
        if (_consecutivePollFailures >= 4) {
          await _handleUnexpectedDisconnect();
        }
      }
    });
  }

  Future<void> _handleUnexpectedDisconnect() async {
    final wasCountingDown = _isCountingDown;
    if (wasCountingDown) {
      await cancelCountdown();
    }
    await disconnect(putCameraToSleep: false);
    if (wasCountingDown) {
      _emitAlert(
        'Delayed Capture Aborted',
        'Lost connection to your HERO5 Black during the countdown. Reconnect and try again.',
      );
    } else {
      _lastErrorMessage = 'Connection to HERO5 Black was lost.';
      notifyListeners();
    }
  }

  // ==================== CAMERA CONTROLS & DELAYED START ====================

  Future<void> selectSubMode(Hero5SubMode subMode) async {
    if (controlsLocked) {
      _emitNotice(_isCountingDown ? 'Cancel countdown before changing mode' : 'Stop recording before changing mode');
      return;
    }
    final client = _client;
    if (client == null) return;
    try {
      await client.setSubMode(subMode);
      _status = _status.copyWith(subMode: subMode);
      notifyListeners();
      if (_activeTabIndex == 0 && _previewEnabled && !isDemoMode) {
        // Restart Hero 5 preview after mode switch so stream format stays in sync
        unawaited(previewStream.startPreview(isDemo: false));
      }
    } catch (e) {
      _emitNotice('Failed to change mode: ${_cleanError(e)}');
    }
  }

  Future<void> updateSetting(int settingId, int optionId) async {
    if (controlsLocked) {
      _emitNotice('Stop active capture before changing settings');
      return;
    }
    final client = _client;
    if (client == null) return;
    try {
      await client.setSetting(settingId, optionId);
      _status = await client.fetchStatus();
      notifyListeners();
    } catch (e) {
      _emitNotice('Could not update setting: ${_cleanError(e)}');
    }
  }

  Future<void> triggerPrimaryShutter() async {
    final client = _client;
    if (client == null || !isConnected) return;

    // 1. If currently counting down, tapping primary bar cancels the countdown
    if (_isCountingDown) {
      await cancelCountdown();
      _emitNotice('Delayed start cancelled');
      return;
    }

    // 2. If currently recording, stop immediately
    if (_status.isRecording) {
      try {
        await client.stopShutter();
        _status = await client.fetchStatus();
        notifyListeners();
        unawaited(refreshMedia());
        _emitNotice('Recording saved to HERO5 SD card');
      } catch (e) {
        _emitNotice('Could not stop recording: ${_cleanError(e)}');
      }
      return;
    }

    // 3. If Delayed Start is armed (> 0s), launch foreground countdown service
    if (_armedDelaySeconds > 0) {
      final totalSeconds = _armedDelaySeconds;
      _isCountingDown = true;
      _countdownRemainingSeconds = totalSeconds;
      notifyListeners();

      try {
        await _bridge.startCountdown(
          delaySeconds: totalSeconds,
          muteCues: _muteCountdownCues,
          cameraWarningBeep: _cameraWarningBeep,
          isDemo: client.isDemo,
          modeLabel: _status.subMode.label,
        );
      } on MissingPluginException {
        // Pure-Dart fallback for widget/unit tests without Android ForegroundService
        _startFallbackCountdown(totalSeconds);
      } on PlatformException {
        // Graceful fallback if OS restricts foreground service launch (e.g., OEM battery saver)
        _startFallbackCountdown(totalSeconds);
        _emitNotice('Countdown running in-app (keep screen open)');
      } catch (e) {
        _startFallbackCountdown(totalSeconds);
        _emitNotice('Countdown running in-app (keep screen open)');
      }
      return;
    }

    // 4. Immediate shutter fire
    await _fireImmediateShutter();
  }

  Future<void> _fireImmediateShutter() async {
    final client = _client;
    if (client == null) return;
    try {
      final wasSingleShot = !_status.subMode.isContinuous;
      await client.startShutter();
      _status = await client.fetchStatus();
      notifyListeners();
      if (wasSingleShot) {
        _emitNotice('Captured ${_status.subMode.label} to SD card');
        unawaited(refreshMedia());
      }
    } catch (e) {
      _emitNotice('Shutter failed: ${_cleanError(e)}');
    }
  }

  void _startFallbackCountdown(int totalSeconds) {
    _fallbackCountdownTimer?.cancel();
    final useCameraBeep = _cameraWarningBeep && totalSeconds >= 3 && !isDemoMode;
    _fallbackLocateActive = false;

    _fallbackCountdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      _countdownRemainingSeconds -= 1;
      if (_countdownRemainingSeconds > 0) {
        if (useCameraBeep) {
          if (_countdownRemainingSeconds == 2 && !_fallbackLocateActive) {
            _fallbackLocateActive = true;
            unawaited(_client?.setLocate(true).catchError((_) {}));
          } else if (_countdownRemainingSeconds == 1 && _fallbackLocateActive) {
            _fallbackLocateActive = false;
            unawaited(_client?.setLocate(false).catchError((_) {}));
          }
        }
        notifyListeners();
      } else {
        timer.cancel();
        _fallbackCountdownTimer = null;
        if (_fallbackLocateActive) {
          _fallbackLocateActive = false;
          unawaited(_client?.setLocate(false).catchError((_) {}));
        }
        _isCountingDown = false;
        _countdownRemainingSeconds = 0;
        // Auto-reset Delay to Off after triggering (per spec!)
        _armedDelaySeconds = 0;
        notifyListeners();
        await _fireImmediateShutter();
      }
    });
  }

  Future<void> cancelCountdown() async {
    _fallbackCountdownTimer?.cancel();
    _fallbackCountdownTimer = null;
    if (_fallbackLocateActive) {
      _fallbackLocateActive = false;
      unawaited(_client?.setLocate(false).catchError((_) {}));
    }
    _isCountingDown = false;
    _countdownRemainingSeconds = 0;
    notifyListeners();
    try {
      await _bridge.cancelCountdown();
    } catch (_) {}
  }

  Future<void> addHiLightTag() async {
    final client = _client;
    if (client == null || !_status.isRecording) return;
    try {
      await client.addHiLightTag();
      _status = await client.fetchStatus();
      _emitNotice('HiLight Tag #${_status.hilightsCount} added');
      notifyListeners();
    } catch (e) {
      _emitNotice('Could not add HiLight tag: ${_cleanError(e)}');
    }
  }

  Future<void> triggerLocateBeep() async {
    final client = _client;
    if (client == null) return;
    try {
      final next = !_locateActive;
      await client.setLocate(next);
      _locateActive = next;
      _locateOffTimer?.cancel();
      if (next) {
        _emitNotice('Beeping HERO5 Black…');
        _locateOffTimer = Timer(const Duration(seconds: 4), () async {
          try {
            await _client?.setLocate(false);
          } catch (_) {}
          _locateActive = false;
          notifyListeners();
        });
      }
      notifyListeners();
    } catch (e) {
      _emitNotice('Locate failed: ${_cleanError(e)}');
    }
  }

  // ==================== MEDIA GALLERY & DOWNLOADS ====================

  void setMediaFilter(MediaFilter filter) {
    _mediaFilter = filter;
    notifyListeners();
  }

  void toggleSelectMode() {
    _selectMode = !_selectMode;
    if (!_selectMode) _selectedGroupIds.clear();
    notifyListeners();
  }

  void toggleGroupSelected(String groupId) {
    if (!_selectMode) _selectMode = true;
    if (_selectedGroupIds.contains(groupId)) {
      _selectedGroupIds.remove(groupId);
      if (_selectedGroupIds.isEmpty) _selectMode = false;
    } else {
      _selectedGroupIds.add(groupId);
    }
    notifyListeners();
  }

  Future<void> refreshMedia() async {
    final client = _client;
    if (client == null || !isConnected) return;
    _isLoadingMedia = true;
    _mediaError = null;
    _pausePolling = true;
    notifyListeners();
    try {
      _mediaGroups = await client.fetchMediaList();
      _mediaError = null;
    } catch (e) {
      _mediaError = _cleanError(e);
    } finally {
      _pausePolling = false;
      _isLoadingMedia = false;
      notifyListeners();
    }
  }

  Future<({List<DiagnosticProbeResult> httpProbes, Map<String, dynamic> previewStats})>
      runCameraDiagnostics() async {
    final client = _client;
    _pausePolling = true;
    try {
      final probes = client != null ? await client.runDiagnostics() : <DiagnosticProbeResult>[];
      Map<String, dynamic> previewStats = const {};
      try {
        previewStats = await _bridge.getPreviewDiagnostics();
      } catch (_) {}
      return (httpProbes: probes, previewStats: previewStats);
    } finally {
      _pausePolling = false;
    }
  }

  Future<void> enqueueFilesForDownload(List<MediaFile> files) async {
    final client = _client;
    if (client == null || files.isEmpty) return;

    var addedCount = 0;
    for (final file in files) {
      if (_downloadQueue.any((t) => t.id == file.id)) continue;
      final task = DownloadTask(
        id: file.id,
        filename: file.filename,
        url: file.fullResUrl,
        isVideo: file.type == MediaType.video,
      );
      _downloadQueue.add(task);
      addedCount += 1;

      try {
        await _bridge.enqueueDownload(
          id: task.id,
          url: task.url,
          filename: task.filename,
          isVideo: task.isVideo,
          isDemo: client.isDemo,
        );
      } on MissingPluginException {
        // Pure-Dart fallback simulation in tests
        _simulateFallbackDownload(task.id);
      } catch (e) {
        _downloadQueue.removeWhere((t) => t.id == task.id);
        _emitNotice('Download failed to start: ${_cleanError(e)}');
      }
    }

    if (addedCount > 0) {
      _selectMode = false;
      _selectedGroupIds.clear();
      _emitNotice('Saving $addedCount file${addedCount > 1 ? 's' : ''} to Gallery (GoPro album)…');
      notifyListeners();
    }
  }

  void _simulateFallbackDownload(String taskId) {
    Future<void>.delayed(const Duration(milliseconds: 250), () async {
      _downloadQueue.removeWhere((t) => t.id == taskId);
      _savedMediaIds.add(taskId);
      await _storage.addSavedMediaId(taskId);
      notifyListeners();
    });
  }

  Future<void> enqueueSelectedGroupsForDownload() async {
    final files = <MediaFile>[];
    for (final g in _mediaGroups) {
      if (_selectedGroupIds.contains(g.id)) {
        files.addAll(g.files);
      }
    }
    await enqueueFilesForDownload(files);
  }

  Future<void> cancelAllDownloads() async {
    _downloadQueue.clear();
    notifyListeners();
    try {
      await _bridge.cancelDownloads();
    } catch (_) {}
    _emitNotice('Downloads cancelled');
  }

  Future<void> deleteFiles(List<MediaFile> files) async {
    final client = _client;
    if (client == null || files.isEmpty) return;
    try {
      for (final file in files) {
        await client.deleteFile(file);
      }
      _selectMode = false;
      _selectedGroupIds.clear();
      await refreshMedia();
      _emitNotice('Deleted ${files.length} file${files.length > 1 ? 's' : ''} from HERO5 SD card');
    } catch (e) {
      _emitNotice('Delete failed: ${_cleanError(e)}');
    }
  }

  List<MediaFile> selectedFiles() {
    final files = <MediaFile>[];
    for (final g in _mediaGroups) {
      if (_selectedGroupIds.contains(g.id)) {
        files.addAll(g.files);
      }
    }
    return files;
  }

  // ==================== NATIVE EVENT HANDLER ====================

  Future<void> _handleNativeEvent(Map<String, dynamic> event) async {
    final type = event['type']?.toString();
    switch (type) {
      case 'ble_device_found':
        final address = event['address']?.toString() ?? '';
        final name = event['name']?.toString() ?? 'GoPro HERO5';
        final rssi = (event['rssi'] as num?)?.toInt() ?? -60;
        if (address.isNotEmpty && !_discoveredCameras.any((d) => d.address == address)) {
          _discoveredCameras.add(DiscoveredBleCamera(address: address, name: name, rssi: rssi));
          notifyListeners();
        }
        break;

      case 'ble_scan_error':
        _isScanningBle = false;
        _lastErrorMessage = event['message']?.toString() ?? 'BLE scan error';
        notifyListeners();
        break;

      case 'wifi_lost':
        if (isConnected && !isDemoMode) {
          await _handleUnexpectedDisconnect();
        }
        break;

      case 'download_progress':
        final id = event['id']?.toString() ?? '';
        final pct = (event['progress'] as num?)?.toInt() ?? 0;
        final idx = _downloadQueue.indexWhere((t) => t.id == id);
        if (idx != -1) {
          _downloadQueue[idx] = _downloadQueue[idx].copyWith(progress: pct);
          notifyListeners();
        }
        break;

      case 'download_complete':
        final id = event['id']?.toString() ?? '';
        final done = _downloadQueue.where((t) => t.id == id).toList();
        _downloadQueue.removeWhere((t) => t.id == id);
        if (id.isNotEmpty) {
          _savedMediaIds.add(id);
          await _storage.addSavedMediaId(id);
        }
        if (done.isNotEmpty && _downloadQueue.isEmpty) {
          _emitNotice('Saved ${done.first.filename} to Phone Gallery (GoPro)');
        }
        notifyListeners();
        break;

      case 'download_error':
        final id = event['id']?.toString() ?? '';
        final msg = event['message']?.toString() ?? 'Download failed';
        _downloadQueue.removeWhere((t) => t.id == id);
        _emitNotice(msg);
        notifyListeners();
        break;

      case 'download_cancelled':
        _downloadQueue.clear();
        notifyListeners();
        break;

      case 'countdown_tick':
        _isCountingDown = true;
        _countdownRemainingSeconds = (event['remainingSeconds'] as num?)?.toInt() ?? 0;
        notifyListeners();
        break;

      case 'countdown_fired':
        _isCountingDown = false;
        _countdownRemainingSeconds = 0;
        // Auto-reset Delay back to Off after capture triggers!
        _armedDelaySeconds = 0;
        notifyListeners();
        if (isDemoMode) {
          await _fireImmediateShutter();
        } else {
          // Real Hero 5 shutter was already fired by Hero5ForegroundService!
          if (_client != null) {
            try {
              _status = await _client!.fetchStatus();
              notifyListeners();
              if (!_status.subMode.isContinuous) {
                unawaited(refreshMedia());
              }
            } catch (_) {}
          }
        }
        break;

      case 'countdown_cancelled':
        _isCountingDown = false;
        _countdownRemainingSeconds = 0;
        notifyListeners();
        break;

      case 'countdown_error':
        _isCountingDown = false;
        _countdownRemainingSeconds = 0;
        final msg = event['message']?.toString() ?? 'Delayed capture aborted.';
        _emitAlert('Delayed Capture Aborted', msg);
        notifyListeners();
        break;

      case 'preview_state':
      case 'preview_video_size':
        previewStream.handleNativeEvent(
          event,
          isHighResRecording: _isHighResRecording,
        );
        notifyListeners();
        break;
    }
  }

  String _cleanError(Object e) {
    if (e is PlatformException) {
      return e.message ?? e.code;
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _fallbackCountdownTimer?.cancel();
    _locateOffTimer?.cancel();
    _nativeEventSub?.cancel();
    _previewStateSub?.cancel();
    _client?.dispose();
    previewStream.dispose();
    super.dispose();
  }
}
