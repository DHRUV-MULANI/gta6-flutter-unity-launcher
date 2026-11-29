# Verification checklist for a derived launcher app

Run on a real Android device. Replace `<package>` with the new package ID.

## Build checks

- [ ] `flutter pub get` succeeds.
- [ ] `flutter analyze` has 0 errors (info lints are acceptable).
- [ ] Version name/code incremented.
- [ ] No `local.properties`, `build/`, `.prowl/`, Terms HTML or APK in source ZIP.
- [ ] `google-services.json` belongs to the new package/project.
- [ ] AdMob app ID and unit IDs are your own, not demo IDs.

## Fresh start, HOME role unset

- [ ] Remove/reset HOME role if needed:
      `adb shell cmd role add-role-holder android.app.role.HOME com.sec.android.app.launcher`
- [ ] Force stop and launch the app.
- [ ] Full-screen gate appears immediately; no blank/loading window.
- [ ] Gate cannot be dismissed with Back or by tapping outside.
- [ ] Logcat shows no fatal exception for the package.

## Role grant

- [ ] Tap Grant permission and select the app as Home; choose Always.
- [ ] Gate disappears without reopening the app.
- [ ] Foreground task stays in front; it does not flash back to OEM home.
- [ ] Repeated Home presses show our `LauncherActivity`.
- [ ] App drawer, quick tiles and widgets respond normally.
- [ ] App label/icon changed to the unlocked identity where applicable.

## Role removal

- [ ] Remove HOME role from the app.
- [ ] Reopen the app: gate returns.
- [ ] Downloader/launcher screens cannot be reached.
- [ ] Restore role: app unlocks again.

## Firestore / config

- [ ] Log shows the expected config source (`adfarm_override/live_config`).
- [ ] Console edit applies without reinstall (e.g. a cooldown field).
- [ ] `ads_enabled` false/true behaves as expected.
- [ ] Encrypted fallback decrypts when the override document is temporarily absent.
- [ ] No client write access to config collections.

## Packaging

- [ ] APK version matches the release notes.
- [ ] Clean source ZIP has 77 curated files (or the documented derived count).
- [ ] Release page contains APK and ZIP.
- [ ] Downloaded release asset hash matches local file.

## Useful commands

```
adb devices -l
adb install -r app-release.apk
adb shell dumpsys package <package> | grep -E 'versionName|versionCode'
adb shell cmd role get-role-holders android.app.role.HOME
adb shell cmd role add-role-holder android.app.role.HOME <package>
adb shell am force-stop <package>
adb shell monkey -p <package> -c android.intent.category.LAUNCHER 1
adb logcat -c
adb logcat -d | grep -i <package>
```
