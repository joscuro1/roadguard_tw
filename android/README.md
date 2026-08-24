# RoadGuard TW (Android / Kotlin)

Native Android version of RoadGuard TW — Taiwan speed camera & driving assistant.

## Tooling (updated Aug 2026)

| Tool | Version |
|------|---------|
| Android Gradle Plugin | **9.3.1** |
| Gradle | **9.5.1** |
| Kotlin | **Built-in** (AGP 9+) |
| compileSdk / targetSdk | **36** |
| minSdk | **26** |
| Java | **17** |

## Features

- Permission onboarding (location + notifications)
- Live GPS speed with RoadRadar-style speedometer
- Foreground location tracking service
- Speed camera alerts (distance + over-speed)
- Two-stage left turn (兩段式左轉) guidance
- Alert history
- Nearby cameras sorted by distance
- CSV / JSON camera import
- Settings, privacy policy, donation

## Open in Android Studio

1. **File → Open** → this `android` folder
2. Let Gradle sync (Gradle 9.5.1 + AGP 9.3.1)
3. Connect phone → **Run ▶**

Requires **Android Studio Quail** (2026.1.x) or newer for AGP 9.3.

## Package

`com.roadguard.tw`
