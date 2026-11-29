using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

namespace GTA6.Editor
{
    public static class BuildGta6
    {
        [MenuItem("GTA6/Build Android (landscape)")]
        public static void BuildAndroid()
        {
            Debug.Log("Active build target before build: " + EditorUserBuildSettings.activeBuildTarget +
                      " Android supported: " +
                      BuildPipeline.IsBuildTargetSupported(BuildTargetGroup.Android, BuildTarget.Android));
            if (EditorUserBuildSettings.activeBuildTarget != BuildTarget.Android)
            {
                Debug.Log("Switching active build target to Android.");
                EditorUserBuildSettings.SwitchActiveBuildTarget(BuildTargetGroup.Android, BuildTarget.Android);
            }

            EditorBuildSettingsScene[] scenes = EditorBuildSettings.scenes;
            string bootScenePath = Path.Combine(Application.dataPath, "Scenes/Boot.unity");
            if (scenes.Length == 0 || !File.Exists(bootScenePath))
            {
                Debug.Log("Boot scene missing; generating it before the build.");
                CreateBootScene.Create();
                scenes = EditorBuildSettings.scenes;
            }

            string[] enabledScenes = scenes
                .Where(scene => scene.enabled)
                .Select(scene => scene.path)
                .ToArray();

            var options = new BuildPlayerOptions
            {
                scenes = enabledScenes,
                locationPathName = Path.Combine(Path.GetDirectoryName(Application.dataPath), "Builds/gta6-release.apk"),
                target = BuildTarget.Android,
                options = BuildOptions.None
            };

            Directory.CreateDirectory(Path.Combine(Path.GetDirectoryName(Application.dataPath), "Builds"));
            PlayerSettings.productName = "GTA 6";
            PlayerSettings.companyName = "GTA6 Ready";
            PlayerSettings.SetApplicationIdentifier(BuildTargetGroup.Android, "com.gta6.ready.game");
            PlayerSettings.defaultInterfaceOrientation = UIOrientation.LandscapeLeft;
            PlayerSettings.allowedAutorotateToLandscapeRight = true;
            PlayerSettings.allowedAutorotateToLandscapeLeft = true;
            PlayerSettings.allowedAutorotateToPortrait = false;
            PlayerSettings.allowedAutorotateToPortraitUpsideDown = false;
            PlayerSettings.fullScreenMode = FullScreenMode.FullScreenWindow;
            // The Java bridge uses com.unity3d.player.UnityPlayer.currentActivity,
            // which belongs to the classic Activity entry, not GameActivity.
            PlayerSettings.Android.applicationEntry = AndroidApplicationEntry.Activity;
            ConfigureReleaseSigning();

            BuildReport report = BuildPipeline.BuildPlayer(options);
            Debug.Log("Build result: " + report.summary.result +
                      " size=" + report.summary.totalSize + " bytes");
        }

        // Match the launcher's signing identity so both APKs come from the same
        // publisher. The keystore and its key.properties stay outside Assets/.
        private static void ConfigureReleaseSigning()
        {
            string projectRoot = Path.GetDirectoryName(Application.dataPath);
            string propertiesPath = Path.Combine(projectRoot, "signing/key.properties");
            if (!File.Exists(propertiesPath))
            {
                Debug.LogWarning("No signing/key.properties found; using Unity's default debug signing.");
                return;
            }

            Dictionary<string, string> values = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (string line in File.ReadAllLines(propertiesPath))
            {
                string trimmed = line.Trim();
                if (trimmed.Length == 0 || trimmed.StartsWith("#") || trimmed.StartsWith("//")) continue;
                int separator = trimmed.IndexOf('=');
                if (separator <= 0) continue;
                values[trimmed.Substring(0, separator).Trim()] = trimmed.Substring(separator + 1).Trim();
            }

            string storeFile = Path.GetFullPath(Path.Combine(projectRoot, values["storeFile"]));
            if (!File.Exists(storeFile))
            {
                Debug.LogWarning("Keystore not found at " + storeFile + "; using default debug signing.");
                return;
            }

            PlayerSettings.Android.useCustomKeystore = true;
            PlayerSettings.Android.keystoreName = storeFile;
            PlayerSettings.Android.keystorePass = values["storePassword"];
            PlayerSettings.Android.keyaliasName = values["keyAlias"];
            PlayerSettings.Android.keyaliasPass = values["keyPassword"];
            Debug.Log("Release signing enabled with keystore: " + storeFile);
        }
    }
}
