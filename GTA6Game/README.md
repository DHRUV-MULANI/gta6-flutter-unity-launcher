# GTA 6 game (Unity 6)

Companion game for the Flutter launcher in `../GTA6Launcher`. Package:
`com.gta6.ready.game`. Firebase app:
`1:245637482909:android:49f5f893784623a3794774`.

This is a clean-room reconstruction informed by the IL2CPP metadata report
(`../REVERSE_ENGINEERING_REPORT.md`), not a copy of the original game's code or
assets.

## First open (required once)

Unity editor 6000.0.58f2 with Android Build Support must be installed and a
Unity license must be active (`unity license status`). The project deliberately
ships without generated scene YAML, so:

1. Open this folder as a project in Unity 6000.0.58f2.
2. Menu **GTA6 > Create Boot Scene**. This creates `Assets/Scenes/Boot.unity`
   with Bootstrap, Player, Camera, Light, Ground, GameLoop, HUD and Traffic,
   and adds it to Build Settings. The command is idempotent.
3. Menu **GTA6 > Build Android (landscape)** produces
   `Builds/gta6-release.apk`.

If you prefer building from the CLI, use the wrapper. It sets the Android
target, creates the boot scene if needed, and stages Ubuntu `libxml2` and ICU 74
libraries under `/tmp/opencode/unity-compat` so both the Editor and Burst's
`ld.lld` work on Arch Linux (a plain symlink to Arch's newer libxml2 makes
Burst fail):

```bash
bash /home/boss/Works/GTA6/GTA6Game/build_android.sh
```

The editor itself lives at
`~/Unity/Hub/Editor/6000.0.58f2/Editor/Unity`; override it with
`UNITY_EDITOR=/path/to/Unity` if yours is elsewhere.

The APK is release-signed with `signing/gta6-release.jks`, derived from the
launcher's keystore so both apps share signer SHA-1
`8F9BEA9FC15A5A35F79C2417573E2A256E41F126`. Credentials are in
`signing/key.properties` (mode 0600, local only). If either file is missing the
build falls back to Unity's debug signing.

## What is implemented

| System | Source | Notes |
|---|---|---|
| Boot / DI / event bus | `Core/GameServices.cs`, `Core/GameBootstrap.cs` | Replaces `Naxeex.Injectro` |
| Saves | `Core/SaveSystem.cs` | 3 encrypted slots, AES-CBC + PBKDF2 |
| Player | `Player/PlayerState.cs` | HP / armor / stamina / money / respawn |
| Weapons | `Weapons/WeaponSystem.cs` | 4-weapon database, raycast fire, ammo |
| Vehicles | `Vehicles/VehicleSystem.cs` | Database + Rigidbody driver |
| Police | `Police/WantedSystem.cs` | 5 stars, decay, officer spawning hook |
| World | `World/SectorStreamer.cs` | Sector activation + traffic spawner |
| Missions | `Missions/MissionSystem.cs` | 4 missions including launcher's 3 |
| HUD | `UI/GameHUD.cs` | IMGUI, no prefab dependency |
| Launcher handoff | `Platform/AndroidBridge.cs` | Reads `gta6_*` intent extras |
| Ad request | `Platform/AndroidBridge.cs` | Opens launcher with `gta6_request_ad` |

## Handoff extras read on cold start

| Intent extra | Type | Default | Meaning |
|---|---|---|---|
| `gta6_mode` | string | `continue` | `continue`, `new`, `mission` |
| `gta6_mission` | string | empty | Mission id from Firestore box config |
| `gta6_save_slot` | int | `1` | Slot to load/save |
| `gta6_from_launcher` | bool | `false` | Whether to restore a save |

## Custom edits vs the recovered original

- Save encryption is AES-CBC + PBKDF2 with a compiled-in pepper (the original
  used its own serialized save format).
- Weapon/vehicle/mission catalogs are small data-driven tables rather than the
  original's large databases. They are the single place to add content.
- The HUD uses IMGUI so a fresh project runs without art/UI prefabs.
- `AndroidBridge.RequestAd` returns to the launcher; the launcher owns all ad
  IDs, delays and failover chains in Firestore.

## Known gaps

- No art, audio, animations or Unity assets were recovered — IL2CPP contains
  no reconstructable source or model data. Add your own assets and wire them
  to the systems above.
- The original's ~3,318 game types cannot be reproduced exactly from metadata;
  this is a functional equivalent, not a byte-identical rebuild.
- Firebase is configured for the launcher only. The game's Firebase app is
  created in the console but not wired to any SDK; adds later should use the
  game app ID above.
