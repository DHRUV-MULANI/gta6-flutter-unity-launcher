# GTA 6 launcher release obfuscation rules.
# Keep framework/plugin entry points that are reached by reflection or JNI.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.gta6.ready.now.** { *; }
-keep class com.learntoflutter.flutter_embed_unity_android.** { *; }
-keep class com.unity3d.player.** { *; }
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-keep class com.google.android.libraries.ads.mobile.sdk.** { *; }
-keep class androidx.** { *; }
-keep class kotlin.** { *; }

# MethodChannel payload models and generated plugin registrant.
-keepclassmembers class com.gta6.ready.now.** { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }

# Native constructors used by Flutter plugins.
-keepclasseswithmembernames class * {
    native <methods>;
}

# Enums are matched by name by the framework serialisers.
-keepclassmembers enum * {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# Flutter deferred-component references Play Core, which is not bundled here.
-dontwarn com.google.android.play.core.**
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn kotlinx.coroutines.**
-dontwarn com.google.android.libraries.ads.mobile.sdk.**
