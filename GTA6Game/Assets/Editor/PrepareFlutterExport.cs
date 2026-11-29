using System;
using UnityEditor;
using UnityEditor.Build;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace GTA6.Editor
{
    /// <summary>
    /// Configures the project for "Unity as a Library" export into the single
    /// GTA 6 Flutter APK. Run headless with -executeMethod before the
    /// flutter_embed_unity ProjectExporterBatchmode.ExportProject call.
    /// </summary>
    public static class PrepareFlutterExport
    {
        public static void Run()
        {
            // Convert the assets recovered from the shipped APK into Unity
            // materials, prefabs and sprites, then regenerate the boot scene so
            // every gameplay system is wired with the correct MonoScript GUIDs.
            RecoveredAssetImporter.Run();
            CreateBootScene.Create();
            EnsureUrpPipeline();
            EnsureLitMaterial();

            if (EditorUserBuildSettings.activeBuildTarget != BuildTarget.Android)
            {
                EditorUserBuildSettings.SwitchActiveBuildTarget(BuildTargetGroup.Android, BuildTarget.Android);
            }

            EditorUserBuildSettings.exportAsGoogleAndroidProject = true;
            PlayerSettings.Android.applicationEntry = AndroidApplicationEntry.Activity;
            AndroidArchitecture architectures = AndroidArchitecture.ARMv7 | AndroidArchitecture.ARM64;
            if (Environment.GetEnvironmentVariable("GTA6_TEST_X86") == "1")
                architectures |= AndroidArchitecture.X86_64;
            PlayerSettings.Android.targetArchitectures = architectures;
            PlayerSettings.SetScriptingBackend(NamedBuildTarget.Android, ScriptingImplementation.IL2CPP);
            PlayerSettings.SetIl2CppCodeGeneration(NamedBuildTarget.Android, Il2CppCodeGeneration.OptimizeSpeed);
            PlayerSettings.SetIl2CppCompilerConfiguration(NamedBuildTarget.Android, Il2CppCompilerConfiguration.Release);

            AssetDatabase.SaveAssets();
            Debug.Log("Flutter export settings ready: Android project, IL2CPP, ARMv7+ARM64, Activity entry.");
        }

        /// <summary>
        /// Assigns a Universal Render Pipeline asset. Without one the player
        /// falls back to Built-in, where every URP/Lit material renders
        /// magenta — the exact symptom seen in the embedded x86 test build.
        /// </summary>
        private static void EnsureUrpPipeline()
        {
            const string folder = "Assets/Settings";
            const string assetPath = folder + "/GTA6_URP.asset";
            const string rendererPath = folder + "/GTA6_Renderer.asset";
            const string packagePath = "Packages/com.unity.render-pipelines.universal";
            if (!AssetDatabase.IsValidFolder(folder))
                AssetDatabase.CreateFolder("Assets", "Settings");

            UniversalRendererData renderer =
                AssetDatabase.LoadAssetAtPath<UniversalRendererData>(rendererPath);
            if (renderer == null)
            {
                renderer = ScriptableObject.CreateInstance<UniversalRendererData>();
                AssetDatabase.CreateAsset(renderer, rendererPath);
                ResourceReloader.ReloadAllNullIn(renderer, packagePath);
            }

            // Recreate so the renderer reference is guaranteed to be serialised
            // into the asset that ships with the player.
            UniversalRenderPipelineAsset asset =
                AssetDatabase.LoadAssetAtPath<UniversalRenderPipelineAsset>(assetPath);
            if (asset != null) AssetDatabase.DeleteAsset(assetPath);
            asset = UniversalRenderPipelineAsset.Create(renderer);
            AssetDatabase.CreateAsset(asset, assetPath);
            GraphicsSettings.defaultRenderPipeline = asset;
            Debug.Log("URP pipeline assigned: " + asset.name + " / " + renderer.name);
        }

        /// <summary>
        /// Keeps a URP Lit material in Resources so Shader.Find cannot be
        /// stripped by IL2CPP. Runtime code loads its shader for every
        /// procedurally generated material.
        /// </summary>
        private static void EnsureLitMaterial()
        {
            const string folder = "Assets/Resources";
            const string path = folder + "/GTA6Lit.mat";
            if (!AssetDatabase.IsValidFolder(folder))
                AssetDatabase.CreateFolder("Assets", "Resources");

            Shader lit = Shader.Find("Universal Render Pipeline/Lit");
            if (lit == null) lit = Shader.Find("Standard");
            if (lit == null) return;

            Material material = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (material == null)
            {
                material = new Material(lit) { name = "GTA6Lit" };
                AssetDatabase.CreateAsset(material, path);
            }
            else if (material.shader != lit)
            {
                material.shader = lit;
                EditorUtility.SetDirty(material);
            }
        }

        /// <summary>Run preparation and the flutter_embed_unity library export.</summary>
        public static void Export()
        {
            Run();
            ProjectExporterBatchmode.ExportProjectAndroid();
        }

        /// <summary>
        /// Emulator-only helper: builds a standalone x86 player so its native
        /// libraries can be copied into the library module for local testing.
        /// Never used for the shipped APK.
        /// </summary>
        public static void BuildX86ForEmulator()
        {
            Environment.SetEnvironmentVariable("GTA6_TEST_X86", "1");
            Run();
            BuildGta6.BuildAndroid();
        }
    }
}
