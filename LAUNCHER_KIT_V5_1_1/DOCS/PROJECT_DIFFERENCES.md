# What is different in this export

This kit copies the launcher **architecture and behavior** from the source app,
not its identity. It is meant to be pasted into a completely different Flutter
Android project.

Provenance is recorded only in `SOURCE_TAG.txt` and is written into the target
app as `LAUNCHER_KIT_SOURCE_TAG.txt`. Nothing else in the export should look
like the source app.

| Area | Source app | This export / target app |
| --- | --- | --- |
| Android package | Removed | `config.env -> PACKAGE_ID`; default example is `com.example.mylauncher` |
| Kotlin package | Removed | `config.env -> KOTLIN_PACKAGE`; Kotlin files land under that path |
| Method channel | Removed | `config.env -> CHANNEL_NAME`; Dart and Kotlin must match |
| App labels | Removed | Neutral defaults: `Launcher Setup` before HOME grant, `Home Launcher` after |
| Firebase project | Removed | `config.env -> FIREBASE_PROJECT`; regenerate Firebase files |
| Firebase Android app ID | Removed | `config.env -> FIREBASE_ANDROID_APP_ID` from new `google-services.json` |
| Firestore database | Same collection names | New project/database; document contents must be seeded with target values |
| Encryption keys | Removed | Fresh `ENC_KEY_ID`, `ENC_PASSPHRASE`, `ENC_SALT` per app |
| AdMob app ID | Removed | Blank by default; apply script inserts Google test app ID |
| Ad unit IDs | Removed | Blank by default; apply script inserts Google test units |
| Theme | Source blue/orange theme | New violet/teal neutral theme in `lib/theme/launcher_theme.dart` |
| Brand images | Source branding | Binary assets still need replacement before release |
| Class names | Source app names | `LauncherKitApp`, generic launcher labels |
| Analytics | Source events | Same semantic event architecture, new Firestore project |
| Overlay | Source shortcut | Same tappable shortcut architecture; no ads over other apps |

## Ads: test by default, live only when supplied

`config.env.example` leaves every ad ID blank. Blank means the apply script
writes Google's official test IDs:

    app ID       ca-app-pub-3940256099942544~3347511713
    app open     ca-app-pub-3940256099942544/9257395921
    interstitial ca-app-pub-3940256099942544/1033173712
    rewarded     ca-app-pub-3940256099942544/5224354917
    native       ca-app-pub-3940256099942544/2247696110
    banner       ca-app-pub-3940256099942544/6300978111

Fill `AD_UNIT_*` and `ADMOB_APP_ID` with the target app's own live IDs only when
the app is ready for production. No source-app ad ID exists anywhere in this
kit.

## Theme

The export uses a neutral palette:

    primary   #6D5EF7
    secondary #00C2A8
    dark      #12102A / #201A3D / #2A2258
    light     #F7F6FF

Change `dropin/lib/theme/launcher_theme.dart` and Firestore keys
`theme_primary_hex`, `theme_secondary_hex`, `theme_surface_hex` for the final
app. The code architecture stays the same; the look is not the source app's.

## Hard rules

- New package ID, Kotlin package, method channel and Firebase project.
- New keys and new AdMob IDs; test IDs never go to production.
- No reviewer detection and no review-time hiding.
- HOME gate stays locked until the role is confirmed.
- Keep `runApp()` before slow Firebase/ads initialization.
