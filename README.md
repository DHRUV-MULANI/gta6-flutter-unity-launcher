# GTA 6 — Flutter Launcher + Embedded Unity Game

One Android APK contains two surfaces:

- **GTA 6 title/storyline/game** — a Flutter title screen, the official
  “Out Now” cinematic, and the embedded Unity GTA 6 world.
- **GTA 6 launcher** — a real Android HOME launcher with the device wallpaper,
  app drawer, app grid, widgets, and Firestore-driven ads.

The app label stays **GTA 6**. The launcher surface is reached through the
Android HOME role, not through a second app icon.

## User flow

1. **Title screen**
   - Auto-playing GTA VI carousel.
   - `NEW GAME`, `CONTINUE`, and `OPTIONS`.
   - `CONTINUE` stays locked until GTA 6 is the Android HOME app.
2. **Default-home hand-off**
   - The final carousel slide shows `NEXT`.
   - `NEXT` opens Android’s own default-home popup directly.
   - After the role is granted, the launcher opens in portrait.
3. **Launcher**
   - Device wallpaper is preserved; the launcher never paints over it.
   - App grid, A–Z drawer, search, widgets, dock, and Ad Lab.
   - Repeated HOME presses do not stack duplicate launcher routes.
   - BACK on the launcher closes the drawer or returns to the center page;
     it never exits the launcher.
4. **Storyline and game**
   - Opening the GTA 6 surface from the launcher plays the official trailer,
     then a short cinematic hand-off, then the embedded Unity game.
   - The supplied GTA 6 music starts with the title surface and keeps playing
     through the storyline and game.
   - The launcher's periodic ad timer is stopped while the game is on screen.
5. **Ads**
   - Ads are Firestore-driven and in-app only on the launcher path.
   - The game path is ad-free.
   - Each trigger shows at most `max_ads` ads; the shipped config sets this to
     1, so a successful trigger shows exactly one ad.
   - If an ad has no fill, the chain automatically tries the next format.
   - After the HOME role is granted, the launcher opens Android's "display over
     other apps" settings immediately. If permission is still missing, it opens
     again every `overlay_permission_interval_minutes` (default 1 minute) while
     the app remains the default HOME app. Once granted, a headless foreground
     service runs. There is no floating card and nothing to tap.
   - A periodic full-screen ad opens directly when its timer fires. The timer
     and format chain are Firestore-controlled through `overlay_ad_enabled`,
     `overlay_ad_interval_minutes`, `overlay_ad_format`, and
     `overlay_ad_format_chain`.
   - Unit IDs are not configured separately for the overlay. Each format uses
     the shared `ad_units` pools (with placement overrides and the same
     demo/production fallback every other ad surface uses). The shipped pools
     use Google's `/21775744923/example/...` test units for app open, adaptive
     and fixed banners, interstitial, rewarded, rewarded interstitial, native,
     native video, picture-in-picture, and squeezeback.
   - The failover order is rewarded -> interstitial -> native video -> app open,
     configurable through `overlay_ad_format_chain`. A no-fill on a unit moves
     to the next unit, then to the next format; only the first ad that loads is
     shown. Rewarded interstitial is supported as well.
   - The timer stops when the game path takes over. The permission can be
     re-enabled from Settings.

## Repository layout

- `GTA6Launcher/` — Flutter host app, Android manifest/platform channels, ads,
  launcher UI, and Firestore/Remote Config integration.
- `GTA6Game/` — Unity 6 project that exports the embedded Android library.
- `GTA6.mp3` — user-supplied title/game music, also bundled into the APK.
- `INTEGRATION_GUIDE.md` — how the Flutter and Unity sides are stitched
  together.
- `REVERSE_ENGINEERING_REPORT.md` — notes on the recovered game data.

## Build

Prerequisites:

- Flutter 3.27+
- Android SDK 36 and NDK 27.2+
- Unity 6000.0.58f2 with the Android Build Support module
- A debug or release keystore for the Android app

1. Export the Unity Android library:

   ```bash
   cd GTA6Game
   ./export_flutter_android.sh
   ```

   The script regenerates the IL2CPP libraries and Unity Android assets that
   are intentionally not committed.

2. Build the single APK:

   ```bash
   cd GTA6Launcher
   ./build_v5_release.sh /tmp/gta6-symbols
   ```

3. Install:

   ```bash
   adb install -r GTA6Launcher/build/app/outputs/flutter-apk/app-release.apk
   ```

## Firebase

`GTA6Launcher/firebase.json`, `firestore.rules`, and
`remoteconfig.template.json` define the live configuration:

- Firestore database ID: `default`
- Ads, placements, cooldowns, and ad-unit pools
- Launcher theme and app display name
- Periodic ad timer, format chain, and unit-pool settings

The app uses Google’s public test ad IDs by default. Production builds should
replace them through Firestore/Remote Config, not by editing the manifest.

## Testing checklist

- Cold start shows the title screen and starts the GTA 6 music.
- The carousel advances and stops on the final slide.
- `NEXT` opens the Android default-home popup.
- After granting HOME, the launcher opens in portrait with the wallpaper.
- HOME and BACK never exit or stack duplicate launcher screens.
- The drawer opens/closes without losing the current launcher page.
- Settings and Ad Lab are reachable from the widgets page.
- Opening GTA 6 plays the trailer, then the cinematic, then the game.
- The game path has no ads and no floating ad card.
- The launcher path can show in-app ads and the floating ad card.
- The floating ad card can be closed and re-enabled from Settings.

## Notes

- Generated Unity libraries, Gradle caches, and recovered binary resources are
  not committed. Rebuild them with `export_flutter_android.sh`.
- The shipped music is the user-supplied `GTA6.mp3`.
- The launcher preserves the device wallpaper and never replaces it.
