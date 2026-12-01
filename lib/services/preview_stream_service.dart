import 'dart:async';
import 'platform_bridge.dart';

/// Lifecycle states for the GoPro Hero 5 Black Live Viewfinder UDP MPEG-TS stream.
enum PreviewStreamState {
  stopped,
  starting,
  streaming,
  pausedByHighResRecording,
  error,
}

/// Live Viewfinder stream contract:
/// - Start endpoint: `GET http://10.5.5.9/gp/gpControl/execute?p1=gpStream&a1=proto_v2&c1=restart`
/// - Stream socket: UDP `:8554` with `_GPHD_:0:0:2:0.000000\n` keep-alive every 2.5s
/// - Rendered via Media3 ExoPlayer -> Flutter Texture (`textureId`)
abstract class PreviewStreamService {
  PreviewStreamState get currentState;
  int? get textureId;
  double get aspectRatio;
  String? get errorMessage;
  bool get isSupported;

  Stream<PreviewStreamState> get stateStream;

  Future<void> startPreview({required bool isDemo});
  Future<void> stopPreview({bool sendCameraStop = true});
  void handleNativeEvent(Map<String, dynamic> event, {required bool isHighResRecording});
  void markPausedByHighResRecording();
  Future<void> dispose();
}

/// Android implementation backed by [PlatformBridge] (`GoProPreviewPlayer.kt`).
class AndroidPreviewStreamService implements PreviewStreamService {
  AndroidPreviewStreamService(this._bridge);

  final PlatformBridge _bridge;
  final _controller = StreamController<PreviewStreamState>.broadcast();

  PreviewStreamState _state = PreviewStreamState.stopped;
  int? _textureId;
  double _aspectRatio = 16 / 9;
  String? _errorMessage;
  bool _isDemo = false;

  @override
  PreviewStreamState get currentState => _state;

  @override
  int? get textureId => _textureId;

  @override
  double get aspectRatio => _aspectRatio;

  @override
  String? get errorMessage => _errorMessage;

  @override
  bool get isSupported => true;

  @override
  Stream<PreviewStreamState> get stateStream => _controller.stream;

  void _setState(PreviewStreamState next, {String? error}) {
    _state = next;
    _errorMessage = error;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  @override
  Future<void> startPreview({required bool isDemo}) async {
    _isDemo = isDemo;
    _errorMessage = null;

    if (isDemo) {
      _textureId = null;
      _setState(PreviewStreamState.streaming);
      return;
    }

    _setState(PreviewStreamState.starting);
    try {
      final id = await _bridge.startLivePreview();
      _textureId = id;
      if (id == null) {
        _setState(PreviewStreamState.error, error: 'Could not allocate preview texture.');
      }
    } catch (e) {
      _textureId = null;
      _setState(
        PreviewStreamState.error,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  @override
  Future<void> stopPreview({bool sendCameraStop = true}) async {
    final wasDemo = _isDemo;
    _textureId = null;
    _setState(PreviewStreamState.stopped);
    if (!wasDemo) {
      try {
        await _bridge.stopLivePreview(sendCameraStop: sendCameraStop);
      } catch (_) {}
    }
  }

  @override
  void handleNativeEvent(
    Map<String, dynamic> event, {
    required bool isHighResRecording,
  }) {
    final type = event['type']?.toString();
    if (type == 'preview_video_size') {
      final w = (event['width'] as num?)?.toDouble() ?? 0;
      final h = (event['height'] as num?)?.toDouble() ?? 0;
      if (w > 0 && h > 0) {
        _aspectRatio = w / h;
        if (!_controller.isClosed) _controller.add(_state);
      }
      return;
    }

    if (type != 'preview_state') return;
    final nativeState = event['state']?.toString();
    switch (nativeState) {
      case 'starting':
        _setState(PreviewStreamState.starting);
        break;
      case 'streaming':
        _setState(PreviewStreamState.streaming);
        break;
      case 'stopped':
        _textureId = null;
        _setState(PreviewStreamState.stopped);
        break;
      case 'error':
        if (isHighResRecording) {
          _setState(PreviewStreamState.pausedByHighResRecording);
        } else {
          _setState(
            PreviewStreamState.error,
            error: event['message']?.toString() ?? 'Live preview interrupted.',
          );
        }
        break;
    }
  }

  @override
  void markPausedByHighResRecording() {
    _setState(PreviewStreamState.pausedByHighResRecording);
  }

  @override
  Future<void> dispose() async {
    await stopPreview(sendCameraStop: false);
    await _controller.close();
  }
}
