import 'dart:async';

/// Lifecycle states for the future Live Viewfinder UDP MPEG-TS stream.
enum PreviewStreamState {
  /// v1 placeholder state — architecture wired, decoder not yet attached.
  notImplemented,
  stopped,
  starting,
  streaming,
  pausedByHighResRecording,
  error,
}

/// Extensible Live Viewfinder contract designed for adding Hero 5 Black's
/// UDP MPEG-TS preview stream as an early v2 enhancement:
/// - Start endpoint: `GET http://10.5.5.9/gp/gpControl/execute?p1=gpStream&a1=proto_v2&c1=restart`
/// - Stream URL: `udp://@:8554`
/// - Keep-alive packet: `_GPHD_:0:0:2:0.000000\n` sent to `10.5.5.9:8554` every ~2.5s
abstract class PreviewStreamService {
  PreviewStreamState get currentState;
  Stream<PreviewStreamState> get stateStream;
  bool get isSupported;
  Uri get streamUri;

  Future<void> startPreview();
  Future<void> stopPreview();
  Future<void> dispose();
}

/// v1 placeholder implementation keeping the Viewfinder UI cleanly decoupled.
class PlaceholderPreviewStreamService implements PreviewStreamService {
  final _controller = StreamController<PreviewStreamState>.broadcast();

  @override
  PreviewStreamState get currentState => PreviewStreamState.notImplemented;

  @override
  Stream<PreviewStreamState> get stateStream => _controller.stream;

  @override
  bool get isSupported => false;

  @override
  Uri get streamUri => Uri.parse('udp://@:8554');

  @override
  Future<void> startPreview() async {
    _controller.add(PreviewStreamState.notImplemented);
  }

  @override
  Future<void> stopPreview() async {}

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}
