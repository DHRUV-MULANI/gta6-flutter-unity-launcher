using System.Collections.Generic;
using UnityEngine;

namespace GTA6.Platform
{
    /// <summary>
    /// Reads the handoff extras sent by the Flutter launcher and can send an
    /// ad request back to it. All other platforms fall back to defaults.
    /// </summary>
    public static class AndroidBridge
    {
        public const string LauncherPackage = "com.gta6.ready.now";
        public const string GamePackage = "com.gta6.ready.game";

        public sealed class LaunchContext
        {
            public string Mode = "continue";
            public string Mission = "";
            public int SaveSlot = 1;
            public bool FromLauncher;
        }

        public static LaunchContext ReadLaunchContext()
        {
            var context = new LaunchContext();
#if UNITY_ANDROID && !UNITY_EDITOR
            using (var unityPlayer = new AndroidJavaClass("com.unity3d.player.UnityPlayer"))
            using (var activity = unityPlayer.GetStatic<AndroidJavaObject>("currentActivity"))
            using (var intent = activity.Call<AndroidJavaObject>("getIntent"))
            {
                context.Mode = GetString(intent, "gta6_mode", context.Mode);
                context.Mission = GetString(intent, "gta6_mission", context.Mission);
                context.SaveSlot = intent.Call<int>("getIntExtra", "gta6_save_slot", 1);
                context.FromLauncher = intent.Call<bool>("getBooleanExtra", "gta6_from_launcher", false);
            }
#endif
            return context;
        }

        /// <summary>Asks the surrounding GTA 6 app to show a configured ad format.</summary>
        public static bool RequestAd(string format)
        {
#if UNITY_ANDROID && !UNITY_EDITOR
            // In the single-APK build Unity is embedded by flutter_embed_unity.
            // The Java Activity is the Flutter host, so no cross-app Intent is
            // needed (and no second APK exists). Send the request over the
            // in-process bridge instead.
            SendToFlutter.Send("gta6_request_ad:" + format);
            return true;
#else
            Debug.Log("Ad request: " + format);
            return true;
#endif
        }

        public static void RequestPermission(string androidPermission)
        {
#if UNITY_ANDROID && !UNITY_EDITOR
            if (UnityEngine.Android.Permission.HasUserAuthorizedPermission(androidPermission)) return;
            UnityEngine.Android.Permission.RequestUserPermission(androidPermission);
#endif
        }

        private static string GetString(AndroidJavaObject intent, string key, string fallback)
        {
            string value = intent.Call<string>("getStringExtra", key);
            return string.IsNullOrEmpty(value) ? fallback : value;
        }
    }
}
