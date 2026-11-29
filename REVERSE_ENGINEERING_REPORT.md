# Vegas Crime Simulator 6.7.0 — Reverse Engineering & Rebuild Feasibility Report

**Target package:** `com.mgc.miami.crime.simulator.two`  
**Analysis date:** 2026-11-26  
**Analyst tooling:** REA MCP (JADX 0.7.1 headless bridge, IL2CPP metadata reader, artifact graph, native ELF exports), apktool, JDK `keytool`, standard binary utilities  
**Scope:** Static analysis only. The APK was never executed, no device/account was used, and no licensing/DRM protection was bypassed.

---

## 1. Executive summary

| Question | Answer |
|---|---|
| What is it? | A Unity 6 (6000.0.58f2) open-world crime sandbox ("Vegas Crime Simulator"), built with IL2CPP, URP, Burst and Addressables. |
| What is the real game logic written in? | C# in `Assembly-CSharp.dll` (3,318 types), AOT-compiled into a single 81.6 MB ARM64 `libil2cpp.so`. The DEX layer is almost entirely third-party SDK glue. |
| How big is the actual code base? | 102,289 IL2CPP methods, 67,645 fields, 108,263 parameters, 19,625 string literals across 106 assemblies. |
| Can it be rebuilt in Flutter? | Practically **no**, not as a faithful 3D open-world game. Flutter has no 3D engine, physics, animation or navmesh. It can only host menus/HUD around a separate 3D engine. |
| Better option? | **Unity 6** for closest parity/fastest rebuild; **Godot 4** for a free/open-source rebuild. Flutter + Godot/Unity bridge only if you specifically need Flutter UI. |
| Is full source recoverable? | Not as source. IL2CPP gives you names, metadata and machine code; you must decompile ARM64 functions and reconstruct C# manually. |

---

## 2. Artifact identity and integrity

### 2.1 Supplied archive

`Vegas Crime Simulator.zip` — 165,787,385 bytes, ZIP store (no compression), containing two split APKs:

| Member | Size (bytes) | MD5 | SHA-256 |
|---|---|---|---|
| `Vegas_Crime_Simulator-6.7.0.apk` (base) | 130,113,190 | `ee80f39e06b2d37c506eee0ea004b8fd` | `3b609c933e14482a6a2e5f58e0d16268d905be02d8d740ceb0d46b166e504d41` |
| `config.arm64_v8a.apk` (ABI split) | 35,674,195 | `a6f0fb1f75d16228692e0156230a8ce0` | `a8e59d844b0d0d3f75c825acbd833e6c03e67629` |

The base MD5 matches the published `ee80f39e06b2d37c506eee0ea004b8fd` exactly.

### 2.2 Signing identity

Both APKs are signed by the same self-signed certificate:

```
Owner/Issuer : O=Mine Games Craft
Serial       : 7db6fb04
Valid        : 2015-03-20 → 2065-03-07
SHA-1        : B7:01:44:ED:51:56:DA:A1:36:F5:5A:02:A8:85:E6:74:FC:1E:37:40
SHA-256      : 58:E4:04:D2:FA:B7:21:A3:F6:DF:DA:C1:99:71:EC:10:16:77:B5:F5:F7:BD:7E:CA:58:B4:93:5D:B3:1A:BD:B4
```

This matches the published signature fingerprint `B70144ED5156DAA136F55A02A885E674FC1E3740`.

Signature schemes present (REA Evidence `ev_bf316a8c226d414a3ef008bf971cab9f2a1c5d2346c0d3ea79ca379142989481`):

- v1 (JAR): 1 signer, v2: 1 signer, v3: 1 signer, **v3.1 absent**
- All schemes agree on the signer; v1 signers match block signers; no rotation lineage
- Source stamp present (cert `3257d599…b733bbd6d`)
- `self_consistent: true` — declared content digest equals current bytes. This is *not* a cryptographic authenticity verdict; REA explicitly does not verify signatures.
- Signing files: `META-INF/BNDLTOOL.SF`, `META-INF/BNDLTOOL.RSA`, `META-INF/MANIFEST.MF` in both APKs (App Bundle tooling).

**Licensing note:** The manifest contains `com.android.vending.CHECK_LICENSE` and `com.android.vending.BILLING`, and the store page says Google Play licensing is required. No attempt was made to defeat that check.

---

## 3. Package and manifest

REA Evidence: `ev_42177c5a7a01855bd9758a7254b5a24f7c411426f3d07698ad4005c56b8afc96`. Decoded manifest at `analysis/decoded/AndroidManifest.xml` (336 lines).

| Field | Value |
|---|---|
| Package | `com.mgc.miami.crime.simulator.two` |
| App label | `Vegas Crime Simulator` |
| Version name / code | `6.7.0` / `670` |
| minSdk / targetSdk | 23 (Android 6.0) / 36 (Android 16) |
| compileSdk | 36 (codename 16) |
| Install location | `preferExternal` |
| Split requirement | `android:requiredSplitTypes="base__abi"` |
| App category | `game`, `allowBackup=true`, `debuggable=false` |
| Orientation | `userLandscape` (landscape-only) |
| Launch activity | `com.unity3d.player.UnityPlayerActivity` (exported, MAIN/LAUNCHER/LEANBACK_LAUNCHER) |
| Graphics | OpenGL ES 3.0 required; Vulkan optional; hardwareAccelerated=true on app, **false** on the Unity activity |
| Localization | 114 `values-*` resource directories |
| Total DEX classes | 29,750 across `classes.dex` … `classes7.dex` |
| Base APK entries | 1,982 files (REA artifact graph: 1,983 occurrences, 1,897 nodes, 0 integrity contradictions — `ev_1a374f80a6cdba763993950b0bf299768fada3bcd48d24206a7b0599ed44e281`) |
| Split APK entries | 27 files |

### 3.1 Permissions (17)

`WRITE_EXTERNAL_STORAGE`, `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `READ_EXTERNAL_STORAGE`, `VIBRATE`, `FOREGROUND_SERVICE`, `POST_NOTIFICATIONS`, `com.google.android.gms.permission.AD_ID`, `android.permission.ACCESS_ADSERVICES_TOPICS`, `ACCESS_ADSERVICES_ATTRIBUTION`, `ACCESS_ADSERVICES_AD_ID`, `com.android.vending.CHECK_LICENSE`, `com.android.vending.BILLING`, `com.google.android.finsky.permission.BIND_GET_INSTALL_REFERRER_SERVICE`, `com.amazon.privacypass.ATTEST`, `com.mgc.miami.crime.simulator.two.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (signature-level).

### 3.2 Notable manifest metadata

```
firebase_analytics_collection_enabled      = false
firebase_crashlytics_collection_enabled    = false
TENJIN_APP_STORE                           = googleplay
unity.splash-mode                          = 0
unity.splash-enable                        = true
unity.launch-fullscreen                    = true
unity.render-outside-safearea              = false
unity.auto-report-fully-drawn              = true
unity.strip-engine-code                    = false
unity.auto-set-game-state                  = true
unityplayer.UnityActivity                  = true
unityplayer.ForwardNativeEventsToDalvik    = true
unityplayer.SkipPermissionsDialog          = true
io.appmetrica.analytics.plugin_id          = unity-6.10.0
com.google.android.gms.ads.APPLICATION_ID  = ca-app-pub-4730871983528295~8638243567
com.google.android.play.billingclient.version = 9.0.0
```

### 3.3 Component surface

- 1 exported activity (Unity player); all other registered activities/providers/services are non-exported.
- Ad/analytics components: CleverAdsSolutions (`CASInitProvider`, `IntegrationPageActivity`, `AdBrowserActivity`), AppLovin MAX (`AppLovinInitProvider`, fullscreen/immersive/webview/debugger activities), Unity Ads (`AdUnitActivity`, `FullScreenWebViewDisplay`, …), AppMetrica service + preload provider, Google Firebase component discovery service, Billing `ProxyBillingActivity`.
- Declared URI-handling queries include custom tabs, VK store install referrer, Play billing, attribution referral provider, `https` browsable, `sms`, `tel:`, Digital Turbine Ignite service.

---

## 4. Engine and build stack

| Layer | Evidence | Detail |
|---|---|---|
| Engine | `assets/bin/Data/data.unity3d` string | **Unity 6000.0.58f2** (Unity 6) |
| Scripting backend | `lib/arm64-v8a/libil2cpp.so` in split | IL2CPP (C# → C++ → ARM64 AOT) |
| IL2CPP metadata | `assets/bin/Data/Managed/Metadata/global-metadata.dat` | Version **31**, 13,502,368 bytes, SHA-256 `b8ab18ae24e4dec2dc5b927f033d5a82eae9d5553944b8a41d633b710325091c` |
| Render pipeline | `Unity.RenderPipelines.Universal.Runtime.dll`, `.Core.Runtime.dll`, `.GPUDriven.Runtime.dll` | URP + GPU-driven rendering |
| Performance | `lib_burst_generated.so`, `Unity.Burst.dll`, `Unity.Mathematics.dll`, `Unity.Collections.dll` | Burst-compiled jobs |
| Content | `Unity.Addressables.dll` 2.7.4, `assets/aa/settings.json` | Addressables catalog at `{RuntimePath}/catalog.bin` |
| Serialization | `FullSerializer` namespace, `Newtonsoft.Json.dll` | Save/config serialization |
| Navigation/AI | `Unity.AI.Navigation.dll`, `UnityEngine.AIModule.dll` | NavMesh + AI behaviours |
| Physics | `UnityEngine.PhysicsModule.dll`, `Physics2DModule.dll`, Cloth, Terrain | 3D/2D physics, ragdoll, vehicles |
| UI | `UnityEngine.UI.dll`, `UIElementsModule.dll`, TextCore, `UnityEngine.UI.Extensions` (UILineRenderer, BezierPath) | UGUI + UIElements |
| VFX/animation | `ParticleSystemModule`, `VFXModule`, `Timeline.dll`, AnimationModule, `Naxeex.Shaders.Halo` | Particles, VFX Graph, timeline, halo shaders |
| Build GUID | `assets/bin/Data/boot.config` | `377e9e145c3d4d36854a55c1a8072f4e`; gfx-threading-mode=4, hdr-display-enabled=0 |
| Services | `UnityServicesProjectConfiguration.json` | Core 1.18.0, Purchasing 5.4.2, environment `production` |

`boot.config` contents:

```
gfx-threading-mode=4
wait-for-native-debugger=0
hdr-display-enabled=0
gc-max-time-slice=3
androidStartInFullscreen=1
androidRenderOutsideSafeArea=0
build-guid=377e9e145c3d4d36854a55c1a8072f4e
```

---

## 5. APK contents

### 5.1 Base APK (130.1 MB)

```
AndroidManifest.xml            58,588 B (binary XML)
classes.dex … classes7.dex     7 DEX files, ~55.4 MB total
resources.arsc                 1,370,800 B
res/                           1,552 entries (10 MB decoded), 114 locale dirs
assets/                        280 entries (133 MB decoded)
META-INF/                      84 entries (BNDLTOOL v1 signing)
google/, kotlin/, okhttp3/, src/, com/   SDK resources/artifacts
```

Key Unity assets:

```
assets/bin/Data/Managed/Metadata/global-metadata.dat   13,502,368 B
assets/bin/Data/Resources/unity default resources       3,743,124 B
assets/bin/Data/Resources/unity_builtin_extra              546,208 B
assets/bin/Data/globalgamemanagers                         329,892 B
assets/bin/Data/globalgamemanagers.assets.split0..5  (5 × 1 MB + 319 KB)
assets/bin/Data/level0 .. level8 (+ .splitN)          scenes
assets/bin/Data/sharedassets0..N.assets.splitN        shared asset bundles
assets/bin/Data/boot.config, unity_app_guid
assets/UnityServicesProjectConfiguration.json
assets/aa/settings.json  (Addressables)
res/raw/cas_settings33o.json  (CleverAdsSolutions config)
```

No `StreamingAssets` or plain-text game data was observed; the game content lives in Unity serialized files and Addressables bundles.

### 5.2 ARM64 split (35.7 MB) — 22 native libraries

| Library | Size | Role |
|---|---|---|
| `libil2cpp.so` | 81,556,752 | **All compiled game C# code** |
| `libunity.so` | 26,914,664 | Unity engine runtime |
| `libFirebaseCppApp-13_8_0.so` | 4,139,608 | Firebase C++ core |
| `libapplovin-native-crash-reporter.so` | 843,152 | AppLovin crash reporter |
| `libcrashlytics*.so` (5 libs) | ~1.4 MB | Firebase Crashlytics NDK |
| `lib_burst_generated.so` | 300,728 | Burst jobs |
| `libnms.so` | 302,248 | Non-maximum suppression (vision/ML) |
| `libtt_ugen_layout.so` | 440,672 | Audio/UGen layout |
| `libpglarmor.so`, `libbuffer_pgl.so`, `libfile_lock_pgl.so`, `libdatastore_shared_counter.so` | small | Protection/anti-tamper/utility (PGL = protections) |
| `libapminsighta.so`, `libapminsightb.so` | ~226 KB | AppMetrica insight |
| `libGadsmeAndroidPlugin.so`, `libmain.so`, `libFirebaseCpp*`, etc. | small | Plugin glue |

`libil2cpp.so`: ELF64 ARM64 little-endian, 2,416 exported dynamic symbols (REA Evidence `ev_e4e23dc059431ce5c4c7b2cfce80f80c64214fea536e6849bc5b823d28ae44c0`), SHA-256 `1b9110d02bb1064d150d2801d165f051f56d387ced6b24fa4fd8e58783d39f2e`.

---

## 6. IL2CPP metadata analysis

REA Evidence: `ev_25843abe9692721cc93e2e5117bf47a18d372a9e1b35ba2ec13662a1f4eea95e` (metadata + binary pair statically linked; no execution).

| Metric | Count |
|---|---|
| Metadata version / magic | 31 / 4205910959 |
| Images (assemblies) | 106 |
| Types | 15,987 (4,624 nested) |
| Methods | 102,289 (89,672 with code, 12,617 no body, 0 unknown) |
| Fields | 67,645 |
| Properties / Events | 17,526 / 381 |
| Parameters | 108,263 |
| String literals | 19,625 |
| Code-gen modules | 106 |
| Type-table entries (binary) | 47,695 |
| `Assembly-CSharp.dll` types | **3,318** (game code) |

### 6.1 Largest assemblies by type count

`Assembly-CSharp.dll` (3,318), `mscorlib.dll` (1,747), `UnityEngine.UIElementsModule.dll` (1,548), `System.Xml.dll` (753), `UnityEngine.CoreModule.dll` (980), `Unity.RenderPipelines.Core.Runtime.dll` (722), `Unity.RenderPipelines.Universal.Runtime.dll` (561), `System.Core.dll` (662), `Newtonsoft.Json.dll` (308), `Gadsme.dll` (180), `NSubstitute.dll` (457), `Unity.Purchasing*.dll` (~900 combined), `Firebase.*.dll`, `CleverAdsSolutions.dll`, `AppMetrica.dll`, `TenjinSDK.dll`, `Unity.Addressables.dll`, `NativeGallery.Runtime.dll`, `Unity.AI.Navigation.dll`.

Full 106-assembly list is in Appendix A.

### 6.2 Game code map (`Assembly-CSharp.dll` / `Naxeex.*` namespaces)

Top namespaces by type count:

| Namespace | Types | Subsystem |
|---|---|---|
| `Naxeex.Top.Mission.QuestManager.Tasks` | 79 | Mission/task definitions |
| `Naxeex.Top.Mission.Player` | 59 | Player stats, HP/armor/stamina/breath, damage, ragdoll, respawn |
| `Naxeex.Top.Global.VFX` | 42 | Visual effects |
| `Naxeex.Top.Common.Weapon` | 42 | Weapon database, types, tiers, abilities, IK |
| `Naxeex.Top.Mission.Arena` | 34 | Arena mode waves |
| `Naxeex.Top.Mission.NPC.NPCBehaviour.Decisions` | 33 | NPC AI decision layer |
| `Naxeex.Top.Mission.SmartCars.Behaviour.Decisions` | 32 | Traffic/AI car decisions |
| `Naxeex.Top.Mission.PlayerWeapon` | 32 | Weapon equipping, attacks, config |
| `Naxeex.Top.Mission.PlayerActivitySystem` | 31 | Area-triggered player activities |
| `Naxeex.Top.Common.KeysContrainers` | 29 | Save/preference key containers |
| `Naxeex.Top.Mission.QuestManager` | 28 | Quest orchestration |
| `Naxeex.Top.Mission.NPC` / `NPCCore` | 28 / 26 | NPC controllers and core |
| `Naxeex.Top.Common.WeaponModifications` | 25 | Weapon progression, mods, curves |
| `Naxeex.Top.Mission.Camera` | 25 | Camera behaviours |
| `Naxeex.Top.Global.IAP` | 24 | In-app purchases |
| `Naxeex.Top.Mission.Vehicle` | 24 | Vehicle database, prototypes, sensors, sounds |
| `Naxeex.Top.Mission.Police` | 17 | Police stars, search radius, policemen, sirens |
| `Naxeex.Top.Mission.PDOManager` | 18 | Persistent world objects |
| `Naxeex.Top.Mission.TrafficManager` | — | `TrafficManager`, `TrafficCar` |
| `Naxeex.Top.Mission.SectorManager` | — | World sector activation/deactivation |
| `Naxeex.Top.Mission.SpawnSystem.AutoSpawn` | — | `VehicleSpawner`, `PoliceCarSpawner`, `PoliceTankSpawner` |
| `Naxeex.Top.Mission.Boss` | 15 | Boss AI |
| `Naxeex.Top.Mission.Tutorial` | 14 | Tutorial agents |
| `Naxeex.Top.Global.Shop` / `ShopUIPanel` | 15 / 13 | Shop, offers, requirements, mannequin |
| `Naxeex.Top.Global.PlayerProgress.*` | ~70 | Daily tasks, rewards, achievements |
| `Naxeex.Top.Global.Gambles.WheelOfFortune` | 16+ | Loot wheel, timers |
| `Naxeex.Top.Global.GameMode`, `GameBalance`, `GameConditions`, `GameNotifications`, `Statistics`, `TimeTracking` | ~90 | Meta systems |
| `FullSerializer*` | ~50 | Save serialization |
| `Naxeex.Injectro.Core`, `Naxeex.Injectro.Example` | ~20 | DI framework + `SectorManager` example |

Representative concrete classes recovered:

```
PlayerManager, PlayerModel, PlayerPresenterChangeEvent, PlayerHPChangeEvent,
PlayerStaminaConfig, PlayerDamageReduceConfig, PlayerRagdollController,
PlayerWeaponManager, WeaponConfig, WeaponDatabase, WeaponProgressionTracker,
VehicleDatabase, VehiclePrototype, VehiclePresenter, VehicleSensor,
VehicleWeaponController, VehicleAssistPreset, VehicleExitObstacleChecker,
TrafficManager, TrafficCar, SectorManager, SectorManagerConfig,
PoliceManager, Policeman, PoliceStarsChangeEvent, PoliceSirenManager,
PedestrianManager, PedestrianController, PedestrianAnimationSetDatabase,
QuestContentUIController, ArenaWavesRequirement, MainUIController,
IAPUIController, GameBalanceManager, GameWheelOfFortuneManager
```

This is a **data-driven, event-bus-based architecture**: many `*Event` / `*Parameters` / `*Database` / `*Manager` / `*Controller` / `*View` pairs, with dependency injection via `Naxeex.Injectro`.

### 6.3 What IL2CPP does and does not give you

Observed: exact class/method/field/parameter names, signatures, types, string literals, and static method addresses (89,672 methods mapped to code in `libil2cpp.so`).

Not observed: C# source. Method bodies are ARM64 machine code. Recovering logic requires a native decompiler (Ghidra/IDA) plus manual reconstruction, or tools such as Il2CppDumper/Il2CppInspector to produce symbol maps. Generic method instances and invoker thunks were not linked in this pass.

---

## 7. Java/Kotlin layer (DEX)

REA JADX bridge: 29,750 classes, 7 DEX files. Almost none of it is game logic — it is SDK glue.

Top DEX package groups:

| Package prefix | Classes | Role |
|---|---|---|
| `com.google.android.*` | 8,926 | Play services, ads, Firebase, billing |
| `io.appmetrica.analytics.*` | 2,189 | AppMetrica analytics |
| `com.mbridge.msdk` | 1,789 | Mintegral ads |
| `com.fyber.inneractive` | 1,549 | In-app ads |
| `com.bytedance.sdk` / `com.bytedance.adsdk` / `com.bykv.vk` | 1,838 | Pangle/TikTok ads |
| `sg.bigo.ads` | 796 | Bigo ads |
| `com.iab.omid` | 675 | Ad viewability |
| `com.unity3d.ads` / `com.unity3d.services` | 1,089 | Unity Ads |
| `com.vungle.ads` | 563 | Vungle ads |
| `com.google.firebase` | 500 | Firebase |
| `com.applovin.*` | 661 | AppLovin MAX |
| `com.cleveradssolutions.*` | 578 | CAS mediation |
| `com.ironsource.*` | 541 | IronSource/LevelPlay |
| `androidx.media3.*` | ~800 | Video playback for ads |
| `com.android.billingclient` | 143 | Play Billing |
| `com.tenjin.android` | 76 | Tenjin attribution |
| `com.unity3d.player` | 190 | Unity runtime host |
| `com.naxeex.*` | 3 | `NaxeexCmp`, `NaxeexCmpCallback`, `NaxeexGooglePlayUtils` |
| `com.mgc.*` | 1 | `com.mgc.miami.crime.simulator.two.R` (generated resources) |

Example decompiled Java method (REA JADX, `com.naxeex.googleplay.NaxeexGooglePlayUtils.getInstallerPackageName`):

```java
private static String getInstallerPackageName(Activity activity) {
    InstallSourceInfo installSourceInfo;
    try {
        Context applicationContext = activity.getApplicationContext();
        String packageName = applicationContext.getPackageName();
        PackageManager packageManager = applicationContext.getPackageManager();
        if (Build.VERSION.SDK_INT >= 30 && (installSourceInfo = packageManager.getInstallSourceInfo(packageName)) != null) {
            return installSourceInfo.getInstallingPackageName();
        }
        return packageManager.getInstallerPackageName(packageName);
    } catch (PackageManager.NameNotFoundException unused) {
        return "";
    }
}
```

Static field `GOOGLE_PLAY = "com.android.vending"`. This is an installer-source check, not a licence validation routine; no bypass work was performed.

---

## 8. Services, monetisation and network surface

Static string/manifest evidence shows integrations with:

- **Ads/mediation:** AppLovin MAX, CleverAdsSolutions (CAS), Unity Ads, Google AdMob (app ID present), Mintegral, Pangle/TikTok, Vungle, Bigo, IronSource, Inmobi/Fyber, Digital Turbine Ignite, Gadsme (`ads.gadsme.com`, `ads-privacy.gadsme.com`).
- **Analytics/attribution:** Firebase Analytics (declared but collection disabled in manifest), Firebase Crashlytics (declared disabled), Firebase Remote Config, AppMetrica 6.10.0, Tenjin, Unity Analytics, GameStatisticsManager, GameplayTrackingManager.
- **IAP:** Unity Purchasing 5.4.2 + Play Billing 9.0.0; `Naxeex.Top.Global.IAP`, `BuyInAppPanel`, `ShopManager`.
- **Utility:** NativeGallery (screenshots/media), `Unity.Services.Core` 1.18.0.

Observed URLs in metadata are mostly SDK documentation and policy endpoints; no private game backend endpoint was identified in the sampled literals. A full literal sweep with a custom filter would be the next step for network mapping.

---

## 9. Methodology and reproducible commands

```bash
# Unpack split APKs and verify
unzip -l "Vegas Crime Simulator.zip"
unzip -o "Vegas Crime Simulator.zip" -d extracted/
md5sum extracted/*.apk; sha1sum extracted/*.apk; sha256sum extracted/*.apk

# Decode resources/manifest
apktool d -f --no-src -o analysis/decoded extracted/Vegas_Crime_Simulator-6.7.0.apk

# Pull IL2CPP pair out of the APKs
unzip -p extracted/Vegas_Crime_Simulator-6.7.0.apk \
  assets/bin/Data/Managed/Metadata/global-metadata.dat > il2cpp/global-metadata.dat
unzip -p extracted/config.arm64_v8a.apk \
  lib/arm64-v8a/libil2cpp.so > il2cpp/libil2cpp.so

# Signing identity
unzip -p extracted/Vegas_Crime_Simulator-6.7.0.apk META-INF/BNDLTOOL.RSA > cert.rsa
keytool -printcert -file cert.rsa

# Unity version
unzip -p extracted/Vegas_Crime_Simulator-6.7.0.apk assets/bin/Data/data.unity3d \
  | strings -a | grep -E '^[0-9]{4}\.[0-9]+\.[0-9]+[abfp][0-9]+$'
```

REA MCP calls used (all static, read-only):

| Tool | Purpose | Evidence ID |
|---|---|---|
| `open_binary` (base APK) | Archive session, SHA-256 | — |
| `inspect_artifact` (detail=summary) | 1,983 entries, graph, integrity | `ev_1a374f80a6cdba763993950b0bf299768fada3bcd48d24206a7b0599ed44e281` |
| `inspect_android_package` | Manifest, SDK, permissions, components | `ev_42177c5a7a01855bd9758a7254b5a24f7c411426f3d07698ad4005c56b8afc96` |
| `inspect_apk_signature` | Schemes, signer, source stamp | `ev_bf316a8c226d414a3ef008bf971cab9f2a1c5d2346c0d3ea79ca379142989481` |
| `inspect_il2cpp_metadata` (+ binary link) | 106 images / 15,987 types / 102,289 methods | `ev_25843abe9692721cc93e2e5117bf47a18d372a9e1b35ba2ec13662a1f4eea95e` |
| `inspect_analysis_view` (il2cpp-metadata) | Images, types, string literals pages | child of above |
| `search_android_classes` / `inspect_android_class` / `inspect_android_method` | DEX inventory + decompiled Java | JADX 0.7.1 bridge |
| `inspect_native_exports` (libil2cpp.so) | 2,416 exports | `ev_e4e23dc059431ce5c4c7b2cfce80f80c64214fea536e6849bc5b823d28ae44c0` |
| `binary_session` | Provider availability (Ghidra available locally) | — |

`inspect_elf_notes` on `libil2cpp.so` was refused by REA's 64 MiB per-file read budget; `update_analysis_settings` does not expose that limit, so it was left as a documented gap.

---

## 10. Limitations and unknowns

1. **No runtime observation.** Nothing here proves what the game does while running; all claims are from shipped bytes.
2. **No full source recovery.** IL2CPP metadata gives identity, not C# bodies. 12,617 methods have no code slot; generic instances/invokers were not linked.
3. **Signatures not cryptographically verified.** Declared digests match bytes; authenticity was not established.
4. **Asset contents not decoded.** Unity serialized files and Addressables bundles were inventoried, not converted. Texture/mesh/audio extraction would need Unity/AssetStudio-style tooling.
5. **Bounded string sweep.** 19,625 literals were scanned; game-specific strings are a small fraction and many are SDK boilerplate.
6. **DRM/licensing untouched.** No license-check patching or bypass was attempted or documented.
7. **Legal status.** This is a commercial game (Mine Games Craft / Naxeex). Reverse engineering for interoperability/learning may be lawful in some jurisdictions; copying assets, names or code into a new product may infringe copyright/trademark. Get permission before shipping a clone.

---

## 11. Can you rebuild this game in Flutter?

### 11.1 Short answer

**Not as a faithful rebuild.** Flutter is a 2D UI toolkit (Skia/Impeller). This game is a 3D open-world engine product: streaming scenes, URP shaders, vehicle physics, ragdolls, NavMesh AI, animation blending, VFX Graph, Addressables and ~3,300 game-specific types. Flutter provides none of those primitives.

### 11.2 What Flutter *could* do

| Layer | Flutter feasible? | Notes |
|---|---|---|
| Main menu, HUD, inventory, shop, settings, pause, daily rewards UI | Yes | Flutter excels here; could reuse the recovered UI structure (`MainUIView`, `ShopView`, `OptionsUIView`, `AchievementsView`). |
| 2D top-down rewrite of the game | Yes | Flame engine can do a top-down crime game, but it is a different game, not a rebuild. |
| 3D open world with driving, shooting, pedestrians | No (alone) | No scene graph, physics, navmesh, skinned animation, or 3D asset pipeline. Third-party 3D packages (`flutter_cube`, `three.dart`-style) are toy-level. |
| 3D with an embedded engine | Partially | `flutter_unity_widget`, Godot platform views, or Filament-based renderers can show 3D, but the actual game still has to be built in Unity/Godot. Flutter becomes only the shell. |

### 11.3 What the rebuild actually costs

The recovered code map shows the real scope:

- Player system: HP, armour, stamina, breath, damage reduction, ragdoll, respawn, level/XP, model database
- Weapons: 42+ types, tiers, mods, progression curves, IK points, attack events, selector UI
- Vehicles: databases, prototypes, sensors, damage, sounds, weapon controllers, presets, assist, exit-obstacle checks
- World: sector streaming, traffic manager, smart-car AI decisions, pedestrian managers, spawn system, police stars/search/sirens, boss AI, arena waves
- Quests/tasks: 79 task types + quest manager + activity triggers + challenges
- Meta: shop/IAP, daily tasks/rewards, achievements, wheel of fortune, statistics, notifications, balance, tutorial
- Infrastructure: save serialization (FullSerializer), DI (`Injectro`), event bus, Addressables, ads, analytics, attribution, licensing

A faithful rebuild is a multi-person-year effort. A reduced-scope vertical slice (one city block, one car, one gun, 3 missions, basic police) is realistic in roughly 2–4 months with an experienced 3D team.

### 11.4 Better options

| Option | When to choose | Pros | Cons |
|---|---|---|---|
| **Unity 6 (same as original)** | Closest parity, fastest rebuild, asset-store reuse | Same URP/Burst/Addressables/AI/NavMesh concepts; decompiled names map directly to what you rebuild; easiest to reuse legally licensed assets | Commercial licence/revenue-share thresholds; large engine |
| **Godot 4** | Free/open source, lighter, no vendor lock-in | MIT licence, GDScript or C#, good 3D, built-in animation/navigation, fast iteration | Needs reimplementation of URP-specific look; fewer ready-made vehicle solutions; smaller mobile ad SDK ecosystem |
| **Flutter UI + Godot/Unity core** | You specifically want Flutter for menus and cross-platform shell | Best of both: Flutter for screens, real engine for 3D | Two toolchains, bridge complexity, larger app, harder debugging |
| **Flame (Flutter) 2D** | You only want a small top-down homage | Pure Flutter, simplest | Not a 3D rebuild; no shared gameplay code |
| **Patch/extend original binary** | You own it and only want mods | No rebuild | IL2CPP patching is brittle; licensing/ToS and legal issues; not recommended |

### 11.5 Recommended path if you want to build your own game

1. **Decide scope first.** Pick a vertical slice: one district, on-foot + one vehicle, one weapon, three missions, police wanted level, save/load.
2. **Pick the engine.** Unity 6 if you want fidelity to this game; Godot 4 if you want an open, lightweight stack.
3. **Do not reuse this game's assets or code without permission.** Recreate art/audio or use properly licensed packs. The class map above is a *design reference*, not a source to copy.
4. **Port the architecture, not the bytes.** Reimplement the event-bus + manager/controller/view pattern, data-driven databases (weapons, vehicles, quests), and sector streaming in your engine of choice.
5. **Add Flutter only as a shell** if you need a polished cross-platform front-end: embed the 3D engine and render menus/HUD in Flutter, or keep all UI native to the engine for lower latency.
6. **Monetisation last.** The original spends an enormous amount of code on ads, IAP, attribution and analytics; defer that until gameplay works.

### 11.6 If your real goal is to *modify* this installed game

The technical route would be: Il2CppDumper/Il2CppInspector with `global-metadata.dat` + `libil2cpp.so` → symbol map → Ghidra/IDA decompilation of specific `Naxeex.Top.Mission.*` methods → ARM64 patching + repack/re-sign. That is a legitimate reverse-engineering exercise on a copy you own for private study, but the app's Google Play licence check and the publisher's ToS are separate barriers, and I have not provided any bypass for them.

---

## Appendix A — All 106 IL2CPP assemblies

```
Assembly-CSharp.dll, mscorlib.dll, UnityEngine.UIElementsModule.dll, System.Xml.dll,
UnityEngine.CoreModule.dll, Unity.RenderPipelines.Core.Runtime.dll, System.dll,
Unity.RenderPipelines.Universal.Runtime.dll, System.Data.dll, System.Core.dll,
Newtonsoft.Json.dll, UnityEngine.TextCoreTextEngineModule.dll, UnityEngine.UI.dll,
Gadsme.dll, NSubstitute.dll, Unity.Purchasing.Stores.dll,
Unity.RenderPipelines.GPUDriven.Runtime.dll, Unity.Purchasing.dll,
Unity.ResourceManager.dll, Unity.Timeline.dll, UnityEngine.IMGUIModule.dll,
Unity.Addressables.dll, Mono.Security.dll, UnityEngine.PropertiesModule.dll,
UnityEngine.AndroidJNIModule.dll, UnityEngine.dll,
Unity.Purchasing.PaymentProviderService.dll, Unity.Collections.dll,
System.Net.Http.dll, Firebase.App.dll, CleverAdsSolutions.dll,
UnityEngine.AnimationModule.dll, System.Drawing.dll, UnityEngine.PhysicsModule.dll,
AppMetrica.dll, Unity.Purchasing.LiveContentAdapterService.dll, TenjinSDK.dll,
Unity.Purchasing.WebshopService.dll, UnityEngine.InputForUIModule.dll,
UnityEngine.UnityWebRequestModule.dll, System.Numerics.dll,
UnityEngine.HierarchyCoreModule.dll, UnityEngine.TextCoreFontEngineModule.dll,
System.Xml.Linq.dll, Unity.Services.Core.Internal.dll, Unity.Mathematics.dll,
Unity.Burst.dll, Unity.Purchasing.Security.dll, UnityEngine.ParticleSystemModule.dll,
UnityEngine.XRModule.dll, Firebase.Crashlytics.dll, UnityEngine.AudioModule.dll,
UnityEngine.AIModule.dll, UnityEngine.UIModule.dll, Unity.AI.Navigation.dll,
Firebase.Platform.dll, UnityEngine.AccessibilityModule.dll,
UnityEngine.TextRenderingModule.dll, Firebase.RemoteConfig.dll,
UnityEngine.InputLegacyModule.dll, UnityEngine.TerrainModule.dll,
Unity.Purchasing.Utilities.dll, UnityEngine.TilemapModule.dll,
UnityEngine.Physics2DModule.dll, UnityEngine.DirectorModule.dll,
UnityEngine.UnityAnalyticsCommonModule.dll, UnityEngine.VFXModule.dll,
NativeGallery.Runtime.dll, UnityEngine.VideoModule.dll,
CleverAdsSolutions.Common.dll, Firebase.Analytics.dll,
UnityEngine.AssetBundleModule.dll, UnityEngine.SharedInternalsModule.dll,
UnityEngine.SubsystemsModule.dll, System.ServiceModel.dll,
Unity.Services.Core.Registration.dll,
UnityEngine.UnityWebRequestAssetBundleModule.dll, UnityEngine.UnityAnalyticsModule.dll,
UnityEngine.UnityWebRequestAudioModule.dll, UnityEngine.UnityWebRequestTextureModule.dll,
UnityEngine.JSONSerializeModule.dll, UnityEngine.ClothModule.dll,
UnityEngine.ImageConversionModule.dll, UnityEngine.InputModule.dll,
UnityEngine.VRModule.dll, UnityEngine.GridModule.dll, UnityEngine.SpriteShapeModule.dll,
Unity.Services.Core.Configuration.dll, Unity.Services.Core.dll,
Unity.Services.Core.Scheduler.dll, Unity.RenderPipeline.Universal.ShaderLibrary.dll,
Unity.Services.Core.Device.dll, Unity.Purchasing.SecurityCore.dll,
System.Runtime.Serialization.dll, Unity.MemoryProfiler.dll, Firebase.TaskExtension.dll,
System.Configuration.dll, Unity.Purchasing.AppleMacosStub.dll,
Unity.Purchasing.AppleStub.dll, Unity.Services.Core.Telemetry.dll,
MobileVersionCode.dll, Unity.RenderPipelines.Core.Runtime.Shared.dll,
Unity.Services.Core.Environments.Internal.dll, Unity.Services.Core.Threading.dll,
Unity.Burst.Unsafe.dll, __Generated
```

## Appendix B — Outputs on disk

```
/home/boss/Works/GTA6/
├── Vegas Crime Simulator.zip
├── extracted/
│   ├── Vegas_Crime_Simulator-6.7.0.apk
│   ├── config.arm64_v8a.apk
│   └── il2cpp/{global-metadata.dat, libil2cpp.so, libunity.so, boot.config}
├── analysis/
│   ├── decoded/                 # apktool --no-src output (manifest, res, assets)
│   └── apktool.log
└── REVERSE_ENGINEERING_REPORT.md  # this file
```
