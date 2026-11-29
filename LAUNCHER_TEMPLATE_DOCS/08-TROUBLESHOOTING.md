# Troubleshooting derived launcher builds

## Blank screen on first open

Symptom: app process starts but nothing appears for several seconds.
Cause in v4.0.5: `main()` awaited Firebase, consent and remote config before
`runApp()`.
Fix: keep `runApp(const VideoDownloaderApp())` first and initialise services in
a background task. Never move those awaits back before `runApp()`.

## Launcher flashes, OEM home returns

Symptom: after granting HOME role, our launcher appears briefly then Samsung/
Pixel launcher takes over.
Cause in earlier builds: `clearRecentTasks()` finished the foreground task
before Android relabelled it as HOME.
Fix: `clearRecentTasks()` is a no-op and the gate no longer calls it after
unlock. Verified on `RZGL416WMQT` in v4.1.1.

## App falls back to default home after a crash

Check logcat for a fatal exception in the package first. If there is none, the
OEM may be under memory pressure; inspect with:

```
adb shell dumpsys meminfo <package>
```

The app uses two Flutter activities, so memory use is higher than a single-
activity app. Avoid adding always-on heavy work to the gate. Do not reintroduce
task killing as a "fix".

## Gate locks or unlocks late

- Role check has a 3 s timeout and two consecutive negatives are required to
  lock. A role removal can therefore take roughly two poll intervals (~2.4 s).
- Poll interval is 1.2 s while the app is active; paused state skips checks.
- Resume/inactive callbacks re-check immediately.
- This hysteresis is intentional: one slow platform call must not drop a
  working HOME session.

## Identity wrong (still "Video Downloader" after unlock)

- Check `setAppIdentity()` in `MainActivity.kt`.
- Verify alias component names match the manifest.
- On Android 13+, check `LocaleManager.applicationLocales`.
- Identity is cosmetic; if it fails, the gate must still follow the real role.

## Firestore config not applying

- Confirm `adfarm_override/live_config` exists and has public read.
- Check logcat for `Firestore config source: ...`.
- If the override is missing, the app falls back to `p` in
  `adfarm_config/v2_1_live_encrypted`.
- A bad `p` fails the GCM tag check and falls back to older documents/defaults.
- Hand-editing `p` will not work.

## Ad units not showing

- Demo IDs only work in specific demo/test setups; use your own IDs.
- Check `ad_units` pools, not just single `ad_unit` fields.
- Check placement `enabled` flags and `ads_enabled`.
- Check cooldowns/gaps: `interstitial_cooldown_minutes`,
  `fullscreen_min_gap_minutes`, `aggressive_min_gap_seconds`.

## Wrong package/channel after copying

If platform calls fail with "MissingPluginException" or role checks always
return false, verify all of these match:
- `applicationId` in `android/app/build.gradle.kts`
- Kotlin namespace/package declarations
- `OWN_PACKAGE` in `MainActivity.kt`
- alias component names in Kotlin and manifest
- method channel string in `lib/platform/app_platform.dart` and `MainActivity.kt`
- `google-services.json` and `lib/firebase_options.dart`
