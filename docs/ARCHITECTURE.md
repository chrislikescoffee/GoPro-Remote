# Hero5 Remote — Technical Architecture & Maintenance Guide

This document captures the architecture, native Android contracts, and real-hardware GoPro HERO5 Black protocol quirks discovered and validated while building **Hero5 Remote**. Read this before modifying connection handling, live preview, media listing/downloads, or adding new camera settings/models.

---

## 1. High-Level Architecture

The app is a **Flutter (Dart)** application targeting **Android 10+ (API 29+)**, with all OS-specific networking, BLE, MediaStore, Foreground Service, and Media3 ExoPlayer code isolated behind a single Dart `PlatformBridge` interface (keeping Dart business logic platform-agnostic and iOS-ready).

```text
┌─────────────────────────────────────────────────────────────────────────┐
│ Flutter UI (lib/ui/)                                                    │
│  ConnectScreen │ HomeShell (CAMERA | MEDIA)                             │
│  CameraScreen (ViewfinderStage, 2x2 Tiles, SlidableModeDial, Shutter)   │
│  MediaScreen  (2-col Cards, MediaStackSheet, MediaViewerScreen)         │
│  CameraSheet  │ DiagnosticsSheet                                        │
└──────────────────────────────────┬──────────────────────────────────────┘
                                   │ ChangeNotifier
┌──────────────────────────────────▼──────────────────────────────────────┐
│ State Controller (lib/controllers/hero5_controller.dart)                │
│  Connection lifecycle · 1s status polling · Controls & Delayed Start    │
│  Live Preview lifecycle · Media gallery & Download queue                │
└───────────┬──────────────────────────┬───────────────────────┬──────────┘
            │                          │                       │
            ▼                          ▼                       ▼
  CameraClient                 PreviewStreamService     StorageService
  (Hero5HttpClient)            (AndroidPreviewStream)   (SharedPreferences)
            │                          │
            │ HTTP (10.5.5.9)          │ MethodChannel + EventChannel
            │                          ▼
            │            PlatformBridge (AndroidPlatformBridge)
            │            com.hero5remote/native · com.hero5remote/events
            │                          │
┌───────────▼──────────────────────────▼──────────────────────────────────┐
│ Android Native Kotlin Layer (android/.../com/hero5remote/hero5_remote/) │
│  MainActivity.kt            Channel router & runtime permissions        │
│  GoProBleManager.kt         BLE scan, GATT SSID/Pass read, Wi-Fi wake   │
│  GoProWifiManager.kt        WifiNetworkSpecifier + bindProcessToNetwork │
│  GoProPreviewPlayer.kt      Media3 ExoPlayer -> Flutter SurfaceTexture  │
│  GoProUdpDataSource.kt      UDP :8554 + _GPHD_ keep-alive + 0x47 strip  │
│  Hero5ForegroundService.kt  MediaStore downloads & Delayed Start timer  │
│  NativeEventBus.kt          Main-looper broadcaster to EventChannel     │
└──────────────────────────────────┬──────────────────────────────────────┘
                                   │ BLE · Wi-Fi HTTP · UDP :8554
                                   ▼
                        GoPro HERO5 Black (10.5.5.9)
```

---

## 2. Codebase Map

### Dart (`lib/`)
| Path | Responsibility |
|---|---|
| `lib/main.dart` | App entry point; wires `Hero5Controller`, Dark-First & Light `AppTheme`, routes between `ConnectScreen` and `HomeShell`. |
| `lib/theme/app_theme.dart` | `AppColors` `ThemeExtension` (Dark-First default + Light mode). |
| `lib/models/camera_mode.dart` | `Hero5PrimaryMode` & `Hero5SubMode` with exact `(modeId, subModeId)` mappings. |
| `lib/models/camera_settings.dart` | `Hero5SettingCatalog` (exact HERO5 setting/option IDs), `Hero5Settings`, and `DelayPresets`. |
| `lib/models/camera_status.dart` | `CameraStatus` telemetry model and `gpControl/status` JSON parser. |
| `lib/models/media_item.dart` | `MediaFile`, `MediaGroup` (Burst, Time Lapse, Multi-Chapter grouping), `.LRV` URL derivation, `gpMediaList` parser. |
| `lib/models/remembered_camera.dart` | Persisted last paired camera (`RememberedCamera`) and BLE scan result (`DiscoveredBleCamera`). |
| `lib/models/download_task.dart` | In-flight download queue item model. |
| `lib/services/camera_client.dart` | Abstract `CameraClient` seam (also defines `DiagnosticProbeResult`). |
| `lib/services/hero5_http_client.dart` | Real HERO5 Black HTTP client (`gpControl`, `gpMediaList`, `/videos/DCIM/` HTML fallback, `runDiagnostics`). |
| `lib/services/platform_bridge.dart` | Abstract `PlatformBridge` + `AndroidPlatformBridge` (`MethodChannel` / `EventChannel`). |
| `lib/services/preview_stream_service.dart` | `PreviewStreamService` & `AndroidPreviewStreamService` tracking `textureId`, `aspectRatio`, and stream state. |
| `lib/services/storage_service.dart` | `SharedPreferences` wrapper (remembered camera, saved media IDs, theme, phone cue mute, camera warning beep). |
| `lib/controllers/hero5_controller.dart` | Central `ChangeNotifier` orchestrating all app state, timers, and native events. |
| `lib/ui/connect_screen.dart` | Single remembered camera one-tap wake/connect, BLE scan modal, Manual Wi-Fi Fallback. |
| `lib/ui/home_shell.dart` | Variant B top segmented bar (`CAMERA` / `MEDIA`), battery/status pill, top toast overlay, active countdown & download banners. |
| `lib/ui/camera_screen.dart` | Viewfinder + 2×2 bento parameter tiles + slidable Mode Dial + split Shutter/Utility action bar. |
| `lib/ui/media_screen.dart` | Date-grouped 2-column media cards, filters, 1-tap Save, multi-select batch bar, inline error/diagnostics card. |
| `lib/ui/widgets/` | `viewfinder_stage.dart`, `slidable_mode_dial.dart`, `param_picker_dialog.dart`, `camera_sheet.dart`, `diagnostics_sheet.dart`, `media_thumbnail.dart`, `media_stack_sheet.dart`, `media_viewer_screen.dart`. |

### Android Native (`android/app/src/main/`)
| Path | Responsibility |
|---|---|
| `AndroidManifest.xml` | Permissions (BLE, Wi-Fi, Foreground Service `dataSync`, Notifications, WakeLock, Vibrate), `Hero5ForegroundService` declaration, `networkSecurityConfig`. |
| `res/xml/network_security_config.xml` | Permits cleartext HTTP **exclusively** to `10.5.5.9`. |
| `res/mipmap-anydpi-v26/ic_launcher.xml` + `res/drawable/ic_launcher_*.xml` | Adaptive vector app icon matching the Connect screen's HERO5 Black camera artwork. |
| `kotlin/.../MainActivity.kt` | Registers `com.hero5remote/native` and `com.hero5remote/events`, handles runtime permissions, routes calls. |
| `kotlin/.../GoProBleManager.kt` | BLE scanning (`0xFEA6`), GATT connection, Wi-Fi SSID/password read, Wi-Fi AP wake command. |
| `kotlin/.../GoProWifiManager.kt` | `WifiNetworkSpecifier` AP join + `ConnectivityManager.bindProcessToNetwork`, manual Wi-Fi binding, unbind. |
| `kotlin/.../GoProPreviewPlayer.kt` | Low-latency Media3 `ExoPlayer` with video-only `TsExtractor` rendering to a Flutter `SurfaceTexture`. |
| `kotlin/.../GoProUdpDataSource.kt` | Custom Media3 `BaseDataSource` bound to UDP `:8554` with `_GPHD_` keep-alive and 12-byte header stripping; holds `PreviewDiagnostics`. |
| `kotlin/.../Hero5ForegroundService.kt` | Foreground service for `MediaStore` (`DCIM/GoPro`) streaming downloads and background-safe Delayed Start countdowns. |
| `kotlin/.../NativeEventBus.kt` | Thread-safe event broadcaster posting native events onto the Android main looper. |

---

## 3. Native Platform Channel Contract

### MethodChannel: `com.hero5remote/native`
| Method | Arguments | Return / Errors |
|---|---|---|
| `requestPermissions` | none | `bool` (all required BLE + Notification permissions granted) |
| `startBleScan` | none | `bool` (scan started) |
| `stopBleScan` | none | `bool` |
| `wakeAndReadWifiCredentials` | `{ address: String }` | `{ ssid: String, password: String }` · `BLE_ERROR` |
| `connectToWifiAp` | `{ ssid: String, password: String }` | `bool` · `WIFI_ERROR` |
| `bindExistingWifi` | none | `bool` (bound to active Wi-Fi network) |
| `unbindWifi` | none | `bool` (also stops preview & disconnects GATT) |
| `startLivePreview` | none | `int` (`textureId`) · `PREVIEW_ERROR` |
| `stopLivePreview` | `{ sendCameraStop: bool }` | `bool` |
| `getPreviewDiagnostics` | none | `Map<String, Any>` (`PreviewDiagnostics.snapshot()`) |
| `enqueueDownload` | `{ id, url, filename, isVideo }` | `bool` · `FGS_ERROR` |
| `cancelDownloads` | none | `bool` |
| `startCountdown` | `{ delaySeconds, muteCues, cameraWarningBeep, modeLabel }` | `bool` · `FGS_ERROR` |
| `cancelCountdown` | none | `bool` |

### EventChannel: `com.hero5remote/events`
Every event is a `Map<String, dynamic>` with a `type` key:
- `ble_device_found`: `{ address, name, rssi }`
- `ble_scan_error`: `{ message }`
- `wifi_lost`: `{ ssid }`
- `preview_state`: `{ state: "starting"|"streaming"|"stopped"|"error", message? }`
- `preview_video_size`: `{ width, height }`
- `download_progress`: `{ id, progress }` (0–100)
- `download_complete`: `{ id }`
- `download_error`: `{ id, message }`
- `download_cancelled`: `{}`
- `countdown_tick`: `{ remainingSeconds }`
- `countdown_fired`: `{}`
- `countdown_cancelled`: `{}`
- `countdown_error`: `{ message }`

---

## 4. GoPro HERO5 Black Protocol & Hard-Won Hardware Quirks

These behaviors were observed and verified on real HERO5 Black hardware. Keep them in mind before changing any networking or media code:

### A. BLE GATT & Wi-Fi Binding
- **Service / Characteristic UUIDs**:
  - Advertising Service: `0000fea6-0000-1000-8000-00805f9b34fb`
  - Wi-Fi SSID (Read): `b5f90002-aa8d-11e3-9046-0002a5d5c51b`
  - Wi-Fi Password (Read): `b5f90003-aa8d-11e3-9046-0002a5d5c51b`
  - Command Write: `b5f90072-aa8d-11e3-9046-0002a5d5c51b`
  - Command Response (Notify): `b5f90073-aa8d-11e3-9046-0002a5d5c51b`
  - Enable Wi-Fi AP command bytes: `03 17 01 01`
- **Android 10+ Process Binding**: GoPro's Wi-Fi AP has no internet access. Without `ConnectivityManager.bindProcessToNetwork(wifiNetwork)` (in `GoProWifiManager.kt`), Android routes `10.5.5.9` HTTP requests over cellular data and everything times out.
- **Cleartext HTTP**: Android blocks `http://10.5.5.9` unless permitted in `network_security_config.xml`.

### B. `gpControl` HTTP API (`http://10.5.5.9/gp/gpControl/...`, Port 80)
- **Status**: `GET /status` (~110 ms response). Key status IDs parsed in `CameraStatus.fromGpControlJson`:
  - `8`: Recording (`1` = active), `13`: Elapsed recording seconds
  - `33`: SD status (`2` = no card), `34`: Remaining photos, `35`: Remaining video seconds, `54`: SD free KB
  - `43`: Primary mode (`0`=Video, `1`=Photo, `2`=MultiShot), `44`: Sub-mode
  - `70`: Battery percentage (fallback `2`: coarse bars `0..3`)
- **Commands**:
  - Shutter: `/command/shutter?p=1` (start) / `?p=0` (stop)
  - Sub-mode: `/command/sub_mode?mode={m}&sub_mode={s}`
  - Setting: `/setting/{settingId}/{optionId}` (`2`=Res, `3`=FPS, `4`=Video FOV, `5`=Video TL Interval, `17`=Photo FOV, `28`=MultiShot FOV, `30`=Photo TL Interval)
  - HiLight Tag: `/command/storage/tag_moment`
  - Locate Beep: `/command/system/locate?p=1` / `?p=0` (continuous finder siren; no native "beep N times" API)
  - Sleep: `/command/system/sleep`
  - Delete file: `/command/storage/delete?p=/{dir}/{file}`

### C. Media Listing & Downloads (`:8080` & `:80`)
- **Port `:8080` is primary for `gpMediaList`**: On HERO5 Black firmware, `http://10.5.5.9:8080/gp/gpMediaList` returns the full JSON index (including grouped bursts/timelapses via `g`/`b`/`l` fields), whereas `:80/gp/gpMediaList` can time out or return empty `"media":[]`.
- **Large SD Cards Take 7–15 Seconds**: Do not shrink `_mediaListTimeout` below `15s`—large time-lapse folders legitimately take ~7–10s for the HERO5 CPU to index.
- **Avoid Concurrent HTTP Contention**: Always stop Live Preview (`gpStream&c1=stop`), wait ~350 ms, and pause 1s `gpControl/status` polling while `fetchMediaList()` runs.
- **Fallback HTML Scraping**: If `gpMediaList` returns `"media":[]`, `Hero5HttpClient._scrapeDcimDirectory()` automatically scrapes `/videos/DCIM/` and its subfolders (`100GOPRO/`, etc.) as a safety net.
- **Proxy Playback**: `.LRV` files share the exact stem of HERO5 `.MP4` files (`GOPR0142.MP4 → GOPR0142.LRV`). `MediaViewerScreen` streams `.LRV` first and falls back to full `.MP4` automatically if `.LRV` fails.

### D. Live Viewfinder Preview (`UDP :8554` MPEG-TS)
Four critical details make Media3 `ExoPlayer` render HERO5 Black's preview reliably:
1. **Bind UDP `:8554` BEFORE calling `gpStream` restart**: `GoProPreviewPlayer.start()` prepares `ExoPlayer` (binding UDP `:8554` and sending the initial `_GPHD_:0:0:2:0.000000\n` keep-alive) ~180 ms before sending `GET http://10.5.5.9/gp/gpControl/execute?p1=gpStream&a1=proto_v2&c1=restart`.
2. **Strip the 12-Byte Proprietary GoPro Header**: Every HERO5 UDP packet (`1328 B`) starts with a 12-byte header (e.g., `4C 00 ... 05 24` or `44 00 ... 05 24`) followed by 7×188-byte (`1316 B`) MPEG-TS packets starting with sync byte `0x47`. `GoProUdpDataSource` strips the 12-byte header, drops non-TS packets, and aligns reads to exact 188-byte boundaries.
3. **Strictly H.264 Video-Only `TsExtractor`**: HERO5's PMT declares auxiliary audio/metadata PIDs alongside H.264 (`0x1B`). Using `DefaultExtractorsFactory` creates extra `SampleQueue`s that never emit a `Format`, stalling `ProgressiveMediaPeriod.maybeFinishPrepare()` in `STATE_BUFFERING` forever. `GoProPreviewPlayer` uses an explicit `MODE_SINGLE_PMT` `TsExtractor` with a custom `TsPayloadReader.Factory` that **only** accepts `TS_STREAM_TYPE_H264` (`0x1B`) and returns `null` for everything else.
4. **Pre-size & Pre-mount Flutter `SurfaceTexture`**: Set `setDefaultBufferSize(848, 480)` immediately on `SurfaceTextureEntry` creation, and mount the Flutter `Texture` widget during `PreviewStreamState.starting` so Android's Surface consumer is ready before frame #1.
5. **High-Res Recording Pause**: HERO5 hardware pauses UDP preview when recording 4K or 120fps. `Hero5Controller` detects this, shows a status badge, and auto-restarts preview when recording stops.

### E. Android Foreground Service Rules (`Hero5ForegroundService.kt`)
- **Always call `promoteToForeground()` FIRST** inside `onStartCommand` for `ACTION_START_COUNTDOWN` and `ACTION_ENQUEUE_DOWNLOAD`. Never call `stopIfIdle()` / `stopSelf()` before `startForeground()` on a `startForegroundService()` launch (causes Android `ForegroundServiceDidNotStartInTimeException`).
- Use `clearCountdownTimerOnly()` when replacing an active countdown; reserve `stopIfIdle()` for completion or explicit cancellation.
- **Camera Warning Beeps**: When enabled on delays ≥ 3s, sends `locate?p=1` at `T-2s` and `locate?p=0` at `T-1s` (clean 1-second silent gap before `shutter?p=1`), and guarantees `locate?p=0` inside `clearCountdownTimerOnly()` if cancelled mid-beep.
- Always wrap `startForegroundService()` in `try/catch` in `MainActivity.kt` so OEM battery restrictions return `FGS_ERROR` and trigger `Hero5Controller`'s in-app countdown fallback instead of crashing.

---

## 5. Common Extension Checklists

### Adding a New HERO5 Setting
1. Add the setting ID and `List<SettingOption>` to `Hero5SettingCatalog` in `lib/models/camera_settings.dart`, plus a field on `Hero5Settings` and parse it in `Hero5Settings.fromGpControlSettings()`.
2. Wire a picker trigger in `lib/ui/camera_screen.dart` (or `camera_sheet.dart`) using `showSettingSelectionDialog()` and call `controller.updateSetting(settingId, pickedId)`.
3. Add a parser test in `test/widget_test.dart`.

### Adding Another GoPro Model Later (e.g., HERO6–7 or Open GoPro HERO9–13)
1. Query model identity on connect (`/gp/gpControl/info` or `/gopro/camera/info`).
2. Implement `CameraClient` for the new protocol (e.g., `OpenGoProHttpClient` targeting `/gopro/...` on `:8080` and `GL01xxxx.LRV` proxy naming).
3. Replace hardcoded `Hero5SettingCatalog` lookups with a model capability provider (and dynamic Presets for HERO8+).
4. Parameterize the preview start/stop URLs in `GoProPreviewPlayer.kt` (`GoProUdpDataSource` already handles both raw `0x47` and 12-byte-prefixed UDP packets!).

### Signing a Production / Play Store Release
Currently `android/app/build.gradle.kts` signs `release` builds with the local debug key for easy personal sideloading. To publish to Google Play:
1. Generate a `.jks` upload keystore with `keytool` and store credentials in `android/key.properties` (excluded via `.gitignore`).
2. Load `key.properties` in `android/app/build.gradle.kts` under `signingConfigs.create("release")`.
3. Build an App Bundle (`flutter build appbundle --release`) or split APKs (`flutter build apk --release --split-per-abi`).

---

## 6. Testing, Diagnostics & Design History

- **Static Analysis & Automated Tests**:
  ```powershell
  flutter analyze
  flutter test
  ```
  `test/widget_test.dart` tests `gpControl`/`gpMediaList` parsing, Variant B selection boxes, Delayed Start + Camera Warning Beeps, `FGS_ERROR` fallback, and Live Preview toggles using `_FakePlatformBridge` and `_FakeCameraClient` (attached via `Hero5Controller.attachClientForTesting`).
- **On-Device Troubleshooting**: Open the top-right battery pill → **Camera Diagnostics (HTTP & UDP)** to run live probes against `:80/gp/gpControl/status`, `:80` & `:8080` `gpMediaList`, `:80` & `:8080` `/videos/DCIM/`, and inspect live UDP `:8554` counters (`playbackState`, `seenPids`, `pmtStreams`, `packetsReceived`, `firstPacketHex`, `lastError`) with a one-tap **Copy Report** button.
- **UI Exploration Prototype**: The original throwaway 3-variant HTML UI prototype (`Variant A / B / C`) is archived locally on git branch `prototype/ui-exploration` (excluded from `main`).
