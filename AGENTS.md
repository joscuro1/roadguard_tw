# RoadGuard TW (Flutter APK)

Surgical-edit contract for this repo. Grok and humans: **only change files the
request needs.** No refactors, restyles, or dependency bumps unless asked.

- App: **RoadGuard TW** / install name **RoadguardTW**. Dev **DEVtoy**.
- GitHub: `joscuro1/roadguard_tw` `main`.
- Build: `flutter build apk --release --target-platform android-arm64`
  (CI workflow `Build APK`). Do **not** run `flutter create`.
- Official cameras only (`app/src/main/assets/cameras.json` from `tools/ingest`).
- Overlay close must hide the bubble; force-close kills GPS + HUD.
- Idle speed must stay 0 (displacement + overlay hysteresis in `drive_service.dart`).

| Change | Files |
|---|---|
| Drive UI | `lib/ui/drive_screen.dart` |
| Settings | `lib/ui/settings_screen.dart`, `lib/settings/app_settings.dart` |
| Overlay | `lib/location/overlay_bridge.dart`, `drive_service.dart`, `SpeedHud.kt`, `MainActivity.kt` |
| GPS / idle | `lib/data/geo.dart`, `lib/location/drive_service.dart`, `location_task.dart` |
| Alerts | `lib/alert/alert_engine.dart`, `lib/data/camera_kind.dart` |
| Ingest | `tools/ingest/*` + generated `cameras.json` only |
