# GTA 6 — single-APK integration, build and verification guide

Everything in this workspace is local. Nothing was committed or pushed.

## 1. Architecture (one APK)

```
GTA6Launcher/  Flutter host + embedded Unity as a Library
               package com.gta6.ready.now  versionCode 18  versionName 5.1.1
               └── android/unityLibrary    exported Unity 6000.0.58f2 module
GTA6Game/      Unity 6 source project (reconstruction)
```

There is **one** APK. No second game APK, no downloader, no alias swap, no
two-app handoff, no swipe onboarding. The launcher and the game are the same
application with the same identity everywhere: `GTA 6`. The app opens **directly
into the full embedded game**; the Firestore-driven drawer remains in the
binary but is not shown on startup (launcher work is deferred until explicitly
requested).

- Unity is embedded with `flutter_embed_unity: ^2.0.0` and
  `flutter_embed_unity_6000_0_android: ^2.0.0`.
- Unity-to-Flutter messages go in-process through
  `SendToFlutter.Send(...)` and `EmbedUnity(onMessageFromUnity: ...)`.
- Flutter-to-Unity uses `sendToUnity('FlutterBridge', 'StartGame', json)`.
- Game ad requests (`gta6_request_ad:<format>`) and lifecycle events
  (`scene_loaded`, `gta6_game_started`) are handled by
  `GTA6Launcher/lib/screens/gta6_game_screen.dart` and fed into the same
  Firestore-driven `AggressiveAdController` as launcher ads.

Firebase project (only one): `gta6-ready-now-k9m3p7`

- Project number: `245637482909`
- Console: https://console.firebase.google.com/project/gta6-ready-now-k9m3p7/overview
- Firestore: https://console.firebase.google.com/project/gta6-ready-now-k9m3p7/firestore/databases/default/data
- Region: `asia-south1`, Standard edition, rules deployed.
- Firestore database ID is literally `default`. The plugin's implicit
  `(default)` alias does not exist in this project, so every `FirebaseFirestore`
  access uses an explicit `instanceFor(app: Firebase.app(), databaseId: 'default')`.
  This covers `remote_app_config.dart`, `gta6_launcher_config.dart` and
  `app_analytics.dart`.

## 2. Firestore documents (all verified HTTP 200)

| Document | Purpose | Shape |
|---|---|---|
| `adfarm_config/v2_1_live_encrypted` | Primary config; single opaque `p` field | AES-256-GCM |
| `ad_config/main_v2` | Compatibility mirror | encrypted single `p` |
| `adfarm_config/v1_plaintext_fallback` | Console-editable fallback | plaintext |
| `ad_config/main` | Original v1 fallback | plaintext |
| `adfarm_manifest/*` | Plaintext catalog of all docs | plaintext |
| `adfarm_examples/*` | Copy-paste pool/chain examples | plaintext |
| `adfarm_override/live_config` | Full console override (33+ fields) | plaintext |
| `adfarm_ads_override/v510_controls` | Full trigger enable/type/chain map | plaintext |
| `adfarm_resume_override/v502_chain` | Resume ad chain | plaintext |
| `adfarm_onboarding_ads/v511_overview_controls` | 5 onboarding pages | plaintext |
| `launcher_ui_config/main` | Groups, boxes, themes | plaintext, public read |

`read` rules allow the shell to open before sign-in; writes are authenticated.
The encrypted doc is "hidden from casual inspection" only — the key ships in
the APK by design, as requested.

### Ad config facts

- All triggers enabled, including the game ones:
  `startup`, `app_launch`, `home_return`, `resume`, `swipe_to_google`,
  `swipe_to_home`, `swipe_to_widgets`, `game_start`,
  `game_mission_complete`, `game_wanted`.
- Onboarding pages `page_0` … `page_4` are enabled in Firestore but are not
  shown in this single-APK flow (the app opens directly into the game).
- Global cooldowns/gaps are `0`; every trigger carries its own failover chain.
- Ad timeout: 180 s. Max ads per trigger: 5.
- Only **Google test IDs** are seeded, e.g.:
  - app open `ca-app-pub-3940256099942544/9257395921`
  - banner `ca-app-pub-3940256099942544/6300978111`
  - adaptive/inline `ca-app-pub-3940256099942544/9214589741`
  - interstitial `ca-app-pub-3940256099942544/1033173712`
  - rewarded `ca-app-pub-3940256099942544/5224354917`
  - rewarded interstitial `ca-app-pub-3940256099942544/5354046379`
  - native `ca-app-pub-3940256099942544/2247696110`
  - native video `ca-app-pub-3940256099942544/1044960115`
  - picture-in-picture `ca-app-pub-3940256099942544/9657123429`
  - app ID `ca-app-pub-3940256099942544~3347511713`
- Both ID formats are accepted: `ca-app-pub-<16>/<10>` and the partner
  `/<id>(,<id>)*/name` form.
- Game placements use `game.fullscreen`; unknown placements are allowed once
  they are in `_knownPlacements`, so console edits do not require a rebuild.

### Encryption

Key id `gta6-key-1`; PBKDF2-HMAC-SHA256, 120000 iterations, AES-256-GCM.
The passphrase/salt live in:

- `LAUNCHER_KIT_V5_1_1/config.env` (source of truth)
- `GTA6Launcher/tool/seed_firestore.py`
- `GTA6Launcher/lib/config/ad_crypto.dart`

They are intentionally not repeated here. Treat them as compiled-in
obfuscation, not a security boundary.

## 3. Single-APK identity and UI

- `AndroidManifest.xml`: `MainActivity` is the only `MAIN`/`LAUNCHER` activity.
  No aliases, no `SettingsAlias`, no `DownloaderAlias`, no second package.
- `application` label and `MainActivity` label are `@string/app_name` = `GTA 6`
  in every locale. Recents task description reports `label="GTA 6"`.
- Top-right ad attribution therefore inherits the app label `GTA 6`.
- Dart package renamed from `video_downloader` to `gta6_launcher`; old strings
  (`GTA 6 Setup`, `Video_downloader`, `Save videos for offline viewing`) were
  removed from shipped Dart/Kotlin/dex/`libapp.so`.
- `lib/app.dart` opens `Gta6GameScreen` directly — no role gate, no onboarding
  swipe pages, no downloader home, no drawer in front of the game.
- Static launch payload in `app.dart`: `mode='continue'`, `mission='none'`,
  `saveSlot=1`. `AggressiveAdController.instance.initialize()` stays
  Firestore-driven; no hardcoded `allowLauncherStartAd: false`.

### Drawer and box actions

The grouped-boxes drawer is Firestore-driven from `launcher_ui_config/main`:

- `Play`, `Ads Lab`, `Missions`, `Saves`, `Themes`
- **no Settings group, no Play Store group** (as requested)

Actions in `lib/screens/gta6_drawer_screen.dart`:

| Action | Effect |
|---|---|
| `launch_game` | Opens the embedded `Gta6GameScreen` with mode/mission/save_slot |
| `open_ads_lab` | Opens `AdTestLabScreen` |
| `trigger_ad` | Full-screen format via `AggressiveAdController`; inline formats go to the lab |
| `set_theme` | Switches theme live, persisted in SharedPreferences |

Themes: `neon_nights`, `midnight_gold`, `crimson_heat`. A locally chosen theme
wins over the console default on cold start; the console can still set the
default for fresh installs.

### Embedded game launch payload

Firestore box `extra` values are forwarded to Unity's
`Gta6FlutterBridge.StartGame(string payload)`:

| Field | Type | Unity reader |
|---|---|---|
| `mode` | string | `LaunchPayload.mode` |
| `mission` | string | `LaunchPayload.mission` |
| `saveSlot` | int | `LaunchPayload.saveSlot` |

`GameBootstrap` sends `scene_loaded`; Flutter then calls `StartGame` and fires
`showAdRequest('game_start')`. `Gta6FlutterBridge` answers with
`gta6_game_started`. `MissionSystem`/`WantedSystem` request
`game_mission_complete` / `game_wanted` via `AndroidBridge.RequestAd`.

### Gameplay and touch controls

The Unity scene is a third-person open-world reconstruction:

- `CityWorld` — procedural Vice-style city, roads, buildings and props.
- `PlayerController` / `PlayerCamera` — walk, sprint, jump, orbit camera,
  damage/health/armor/stamina and respawn.
- `WeaponSystem` — Pistol, SMG, Rifle, Shotgun with raycast fire, reload,
  tracers and ammo; firing and weapon switching verified on device.
- `VehicleSystem` / `TrafficSystem` — enterable cars plus moving traffic with
  speedometer and driving camera.
- `PedestrianSystem` — walking peds and mission targets.
- `WantedSystem` — stars, decay, police cruisers and officers.
- `MissionSystem` — First Blood, Wheel Deal, Most Wanted and Arena Waves.
- `GameHUD` — vitals, money/level, stars, radar, mission panel, weapon/ammo,
  speedometer and SAVE button (encrypted 3-slot saves).
- `GameArt` / `GameGraphics` — shared URP materials, fog, ambient lighting,
  bloom, ACES tonemapping and vignette.

Touch buttons (landscape): MOVE joystick left, FIRE/AIM/JUMP/ENTER on the
right, SPRINT/WEAPON along the bottom, and **MISSION** at centre-right to cycle
and start every mission in-game. Keyboard/mouse mirrors all actions
(WASD/mouse, E enter, Q weapon, F reload, M mission, F5 save).

## 4. Build

From `GTA6Launcher/`:

```bash
flutter pub get
flutter analyze          # No issues found!
flutter test             # 2/2 passed
bash build_v5_release.sh /tmp/opencode/gta6_fullgame_symbols_final
```

`build_v5_release.sh` runs `flutter build apk --release --obfuscate
--split-debug-info=... --dart-define=USE_NEXT_GEN_SDK=true
-Pdisable-abi-filtering=true`. The define is required: Kotlin initialises the
next-gen GMA SDK at runtime with the app ID from Firestore. The Gradle property
lets this project's own `abiFilters` win over Flutter's defaults, so the
shipped APK is ARM-only (`arm64-v8a` + `armeabi-v7a`); `GTA6_TEST_X86=1`
switches the filter and the Unity export to `x86_64` for emulator testing.
R8 rules are in `android/app/proguard-rules.pro`; release
signing uses `android/app/gta6-release.jks`, alias `gta6`, signer SHA-1
`8F9BEA9FC15A5A35F79C2417573E2A256E41F126`. Credentials are in
`android/key.properties` (mode 0600, local only). `keyPassword` must equal
`storePassword`.

Unity library export (only needed when game source changes):

```bash
bash /home/boss/Works/GTA6/GTA6Game/export_flutter_android.sh   # exports into GTA6Launcher/android/unityLibrary
# emulator-only: GTA6_TEST_X86=1 bash /home/boss/Works/GTA6/GTA6Game/export_flutter_android.sh
```

Notes:

- Unity `6000.0.58f2` (`92dee566b325`) with Android Build Support is installed
  at `~/Unity/Hub/Editor/6000.0.58f2`; Unity Personal license is active.
- The exported Gradle module was patched for Gradle 9 after **every** export:
  add `import org.gradle.process.ExecOperations`, use
  `project.services.get(ExecOperations).exec`, call `project.BuildIl2CppImpl`,
  and remove the global `-ignorewarnings` from `proguard-unity.txt`.
- `PrepareFlutterExport.cs` regenerates the Boot scene, creates
  `Assets/Resources/GTA6Lit.mat` (keeps the URP Lit shader from being stripped
  by IL2CPP) and assigns `Assets/Settings/GTA6_URP.asset` with
  `GTA6_Renderer.asset`. Without the pipeline asset the player fell back to
  Built-in rendering and every procedural material showed up magenta; the
  verified build renders the full scene with zero `E/Unity` errors.
- `Assets/Scenes/Boot.unity` was repaired with valid `MonoScript` guids and a
  `FlutterBridge` root GameObject. This fixed the former
  `assets/bin/Data/level0 is corrupted` + `SIGTRAP` startup crash.
- NDK warning is non-blocking: project uses `27.2.12479018`; plugins report
  `28.2.13676358`.
- "ELF contains unobfuscated DWARF" warnings come from prebuilt plugin `.so`
  files and do not expose Dart/Kotlin symbols.

## 5. Final artifact and verification

```
/home/boss/Works/GTA6/GTA6Launcher/build/app/outputs/flutter-apk/app-release.apk
size      206.1 MB
SHA-256   5a4975900cc4f8f3f39a6fcb6816c8918b6d4c4516365698275ca9e4dbe6f982
SHA-1     8a42f6b5d32da04bab787969562e5490cbaa0ab2
symbols   /tmp/opencode/gta6_fullgame_symbols_final
build log /tmp/opencode/gta6-arm-final-build4.log
```

Static checks:

- `aapt dump badging`: package `com.gta6.ready.now`, versionCode `18`,
  versionName `5.1.1`, `application-label:'GTA 6'` in every locale.
- Exactly one `launchable-activity`: `com.gta6.ready.now.MainActivity`,
  label `GTA 6`. The internal `LauncherActivity` is not exported and has no
  intent filter.
- Native libraries are ARM-only: `arm64-v8a` and `armeabi-v7a`
  (`libunity.so`, `libil2cpp.so`, `libflutter.so`). No `x86`/`x86_64` libs.
- Signer SHA-1 `8F9BEA9FC15A5A35F79C2417573E2A256E41F126`; APK verified by
  `apksigner`.
- No `DownloaderAlias`, `SettingsAlias`, `com.gta6.ready.game`,
  `Video_downloader`, `GTA 6 Setup` or `Save videos for offline viewing` in
  shipped dex / `libapp.so`.

Runtime verification (x86_64 emulator `test35`, equivalent test export):

- Cold launch lands directly in the full game — no drawer, no onboarding.
  Log markers: `GTA6 ready: mode=continue mission= slot=1`,
  `GTA6 embedded launch: mode=continue mission=none slot=1`.
- Firestore ad override applied from `adfarm_ads_override/v510_controls`;
  ads remain Firestore-driven. Zero `E/Unity` entries in logcat.
- Scene renders with 15k+ distinct colours after assigning the URP pipeline
  asset (previous magenta frame and `Default Renderer is missing` errors gone).
- HUD verified: `$500 LV 1`, stars, `RADAR`, weapon/ammo, mission panel, SAVE.
- Weapons: Pistol → SMG → Rifle → Shotgun switching and firing confirmed.
- Movement/jump and vehicle enter/drive confirmed (`Entered vehicle: Sedan`,
  speedometer updates, 26% frame delta while driving).
- MISSION button starts `First Blood` (`Wanted stars: 1`,
  `Mission started: First Blood — Take down 2 marked targets.`); HUD shows
  the objective/counter/timer. Police pursuers spawn from `WantedSystem`.
- Save/load confirmed: weapon `SMG 45/270` persisted across force-stop and
  relaunch; encrypted `gta6_slot_1.dat` written under external files dir.
- `flutter analyze`: No issues found. `flutter test`: 2/2 passed.

Final installation on phone `RZGL416WMQT` is pending reconnection:

```bash
adb install -r -d /home/boss/Works/GTA6/GTA6Launcher/build/app/outputs/flutter-apk/app-release.apk
```

The previously installed phone hash
`a4a426d4adf20cd0f2d08a956c5bcfe718b776d6a6279b2ecdf9518c60f31261` is
stale; recompute SHA-256 after installing this build.

## 6. File map

| Path | What |
|---|---|
| `REVERSE_ENGINEERING_REPORT.md` | Full IL2CPP/static analysis report |
| `INTEGRATION_GUIDE.md` | This file |
| `GTA6Launcher/lib/app.dart` | Direct `Gta6GameScreen` root, no onboarding/drawer/gate |
| `GTA6Launcher/lib/main.dart` | Background Firebase/consent/AdMob init |
| `GTA6Launcher/lib/config/gta6_launcher_config.dart` | Firestore UI config, themes, explicit `default` DB |
| `GTA6Launcher/lib/config/remote_app_config.dart` | Firestore ad config, triggers, failover, encryption |
| `GTA6Launcher/lib/screens/gta6_drawer_screen.dart` | Grouped boxes UI + all actions |
| `GTA6Launcher/lib/screens/gta6_game_screen.dart` | `EmbedUnity` + Unity message routing + game ads |
| `GTA6Launcher/lib/ads/aggressive_ad_controller.dart` | Launcher/game ad controller |
| `GTA6Launcher/android/unityLibrary/` | Exported Unity module inside the APK |
| `GTA6Launcher/android/app/src/main/AndroidManifest.xml` | Single GTA 6 launcher identity |
| `GTA6Launcher/android/app/src/main/kotlin/.../MainActivity.kt` | Unity host, channels, attribution |
| `GTA6Launcher/firestore/ad_config_v2.json` | Test-ID ad pools and chains |
| `GTA6Launcher/firestore/overrides/*.json` | Console-editable sources |
| `GTA6Launcher/tool/seed_firestore.py` | Encrypted/fallback/override seeder |
| `GTA6Launcher/firestore.rules` | Deployed rules |
| `GTA6Launcher/build_v5_release.sh` | Final obfuscated release build |
| `GTA6Game/Assets/Scripts/Platform/Gta6FlutterBridge.cs` | In-process Unity ↔ Flutter bridge |
| `GTA6Game/Assets/Scripts/Core/GameBootstrap.cs` | Registers services, sends `scene_loaded`, spawns starting vehicles |
| `GTA6Game/Assets/Scripts/Core/GameArt.cs` | Cached URP materials/primitives with Resources shader fallback |
| `GTA6Game/Assets/Scripts/Core/GameGraphics.cs` | Fog, ambient lighting, URP post-processing |
| `GTA6Game/Assets/Scripts/UI/MobileControls.cs` | Touch/keyboard controls incl. MISSION button |
| `GTA6Game/Assets/Scripts/UI/GameHUD.cs` | Vitals, radar, mission, weapon, speedometer, SAVE |
| `GTA6Game/Assets/Scripts/Missions/MissionSystem.cs` | Four missions; `StartNext()` for in-game cycling |
| `GTA6Game/Assets/Scripts/Weapons/WeaponSystem.cs` | Four guns, firing, reload, tracers |
| `GTA6Game/Assets/Scripts/World/CityWorld.cs` | Procedural Vice-style city |
| `GTA6Game/Assets/Scripts/World/TrafficSystem.cs` | Moving traffic |
| `GTA6Game/Assets/Scripts/World/PedestrianSystem.cs` | Peds and mission targets |
| `GTA6Game/Assets/Scripts/Police/WantedSystem.cs` | Wanted stars, police pursuers |
| `GTA6Game/Assets/Scripts/Core/SaveSystem.cs` | Encrypted 3-slot saves |
| `GTA6Game/Assets/Editor/CreateBootScene.cs` | Regenerates runnable Boot scene with all systems |
| `GTA6Game/Assets/Editor/PrepareFlutterExport.cs` | Export prep: Boot scene, URP asset, shader material, ABI select |
| `GTA6Game/Assets/Editor/BuildGta6.cs` | One-click Android build + library export |
| `GTA6Game/Assets/link.xml` | IL2CPP stripping guard for engine/URP types |

## 7. Limitations

- Full C# source cannot be recovered from IL2CPP; only names, signatures,
  strings and machine code. The Unity project is a functional reconstruction
  with custom edits, not a byte-identical copy.
- No original game art/audio/animations were recovered. The generated scene
  uses primitives; replace with your own assets.
- `inspect_elf_notes` on `libil2cpp.so` was refused by REA's 64 MiB per-file
  read budget (documented in the report).
- Test ad IDs only. Real IDs must be supplied through Firestore, never by
  editing Dart/Kotlin.
- The kit's policy gate is still active internally; this build uses test ads
  and aggressive triggers as requested. Do not submit it to a store in this
  configuration.
