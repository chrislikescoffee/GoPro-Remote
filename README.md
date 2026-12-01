# Hero5 Remote

An Android remote control and media companion app for the **GoPro HERO5 Black**, built with Flutter (Dart) and native Android 10+ (Kotlin) platform channels.

## Features

- **BLE Wake & Automatic Wi-Fi Handoff**: Discovers and pairs with your HERO5 Black over Bluetooth Low Energy, wakes the camera's Wi-Fi Access Point, reads SSID/password over GATT, and binds app traffic to the GoPro Wi-Fi network via Android's `WifiNetworkSpecifier` (with a Manual Wi-Fi Fallback option).
- **Low-Latency Live Viewfinder Preview**: Hardware-decoded live video stream over UDP port `8554` using Jetpack Media3 (`ExoPlayer`) with a custom MPEG-TS data source (`GoProUdpDataSource`) rendered directly into a Flutter `Texture`. Automatically pauses while browsing media and resumes when returning to the camera view.
- **One-Handed Action Cockpit UI**:
  - Top **CAMERA / MEDIA** switcher with battery & camera status drawer
  - 2×2 parameter tiles (**Resolution**, **FPS / Interval**, **FOV**, **Delay**) opening focused selection boxes
  - Scrollbar-free slidable **Mode Dial** supporting Video, Time Lapse Video, Video+Photo, Looping, Photo, Night Photo, Burst, Time Lapse Photo, and Night Lapse
  - Start/Stop shutter, **HiLight** tagging, **Locate (Beep)**, and **Sleep / Power Off**
- **Delayed Start to Recording**:
  - Quick presets (`Off`, `3s`, `5s`, `10s`, `30s`) plus custom minutes/seconds
  - Runs inside an Android Foreground Service with live notification, Cancel action, and HERO5 keep-alive pings so multi-minute delays survive screen-off
  - Optional 3-2-1 phone audio/haptic cues and optional HERO5 camera warning beeps (`T-2s → T-1s`), auto-resetting to `Off` after triggering
- **Media Gallery & Background Saving**:
  - Date-grouped 2-column gallery with All / Video / Photo filters and stack cards for Bursts, Time Lapse photo sequences, and multi-chapter videos
  - Pinch-to-zoom photo viewer and `.LRV` low-res proxy video playback (with `.MP4` fallback)
  - Single & multi-select background downloads saved to `DCIM/GoPro` via Android `MediaStore`, `Saved` check badges, and manual SD deletion with confirmation
  - Built-in **Camera Diagnostics** sheet for HTTP (`:80` / `:8080`) and UDP (`:8554`) troubleshooting

## Documentation

For system architecture, native Android platform channel contracts, HERO5 Black protocol quirks (BLE, `:8080` media indexing, UDP `:8554` MPEG-TS header stripping & Media3 `TsExtractor`), and checklists for future changes, see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Building & Testing

Requires Flutter (3.38+) and Android SDK (API 29+ / Android 10+).

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The release APK is generated at `build/app/outputs/flutter-apk/app-release.apk`.

