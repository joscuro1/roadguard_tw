# RoadguardTW

Free Taiwan driving-safety app by **DEVtoy**. GPS speed on a horseshoe gauge and spoken warnings before official fixed speed cameras.

This is the **Flutter / Android** project. Use it to compile an APK.

## Features

- Detecting starts as soon as Drive opens. No start/stop button.
- Official NPA / freeway **fixed** poles only. Offline after first load.
- Vehicle modes: Full, Car, Motorcycle, Scooter. Optional elevated-only.
- Camera direction: only poles facing your heading.
- Floating display over Maps. Voice alerts. No notification banners.
- English UI.

## Compile an APK (online or local)

You need **Flutter 3.47+** and **Dart 3.13+**.

```bash
git clone https://github.com/joscuro1/roadguard_tw.git
cd roadguard_tw
flutter create . --org tw.roadguard --project-name roadguard_tw --platforms=android
flutter pub get
flutter build apk --release
```

APK path: `build/app/outputs/flutter-apk/app-release.apk`

`flutter create .` only fills missing platform files (Gradle wrapper). It should not overwrite `lib/` or the AndroidManifest already in this project. If it rewrites the manifest, put back:

- `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION`
- `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_LOCATION`
- `POST_NOTIFICATIONS`
- `SYSTEM_ALERT_WINDOW` (floating display)
- **Do not** add `ACCESS_BACKGROUND_LOCATION`
- Service: `com.pravera.flutter_foreground_task.service.ForegroundService` with `android:foregroundServiceType="location"` and `android:stopWithTask="true"`

On first launch, allow **While using the app** location. Drive starts immediately.

If GPS drops under Maps: Settings → Apps → RoadguardTW → Battery → **Unrestricted**.

## GitHub Actions

Repo → **Actions** → **Build APK** → **Run workflow**. Download the APK from the run artifacts.

## Current package versions

| Package | Version |
|---|---|
| Flutter / Dart | **3.47+ / 3.13+** (stable) |
| geolocator | ^14.0.3 |
| flutter_tts | ^4.2.5 |
| flutter_foreground_task | ^11.0.1 |
| permission_handler | ^13.0.1 |
| wakelock_plus | ^1.7.0 |
| shared_preferences | ^2.5.5 |
| google_fonts | ^8.2.1 |
| flutter_lints | ^6.0.0 |
| Android Gradle Plugin | 8.11.1 |
| Kotlin | 2.2.20 |
| Gradle | 8.14.3 |
| compileSdk / targetSdk | 36 |
| minSdk | 24 |

`flutter_foreground_task` 11 requires Flutter 3.44+, Dart 3.12+, Kotlin 2.2.20+, Gradle 8.14+.

## Screens

- **Drive** — auto-start GPS, gauge, LIMIT/DIST, Float
- **Settings** — vehicle type, alert distance, voice, grace, overlay
- **About** — developer DEVtoy, National Police Agency credit, privacy

## Alert rules

Ahead, same direction as you. 500 m voice / 200 m reminder. Silent below 15 km/h and inside grace. Vehicle filters skip poles that do not apply (e.g. scooter vs freeway inner lane).
