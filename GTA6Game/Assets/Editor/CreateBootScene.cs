using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;

using GTA6.Core;
using GTA6.Platform;
using GTA6.Player;
using GTA6.UI;
using GTA6.World;

namespace GTA6.Editor
{
    /// <summary>
    /// Builds the complete, playable Boot scene from the reconstructed systems.
    /// Run once after opening the project: menu GTA6 > Create Boot Scene.
    /// It is idempotent and is also called automatically before export.
    /// </summary>
    public static class CreateBootScene
    {
        private const string ScenePath = "Assets/Scenes/Boot.unity";

        [MenuItem("GTA6/Create Boot Scene")]
        public static void Create()
        {
            if (!AssetDatabase.IsValidFolder("Assets/Scenes"))
                AssetDatabase.CreateFolder("Assets", "Scenes");

            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

            // Bootstrap + spawn marker.
            var bootstrapObject = new GameObject("Bootstrap");
            GameBootstrap bootstrap = bootstrapObject.AddComponent<GameBootstrap>();

            var spawnObject = new GameObject("PlayerSpawn");
            // Start in the densest recovered city block, not the empty desert
            // corner at the scene origin.
            spawnObject.transform.position = new Vector3(-400f, 3f, 150f);
            bootstrap.playerSpawn = spawnObject.transform;

            // Player with CharacterController and full controller.
            var playerObject = new GameObject("Player");
            playerObject.transform.position = spawnObject.transform.position;
            playerObject.AddComponent<CharacterController>();
            PlayerController controller = playerObject.AddComponent<PlayerController>();

            // Camera with orbit controller.
            var cameraObject = new GameObject("Main Camera");
            cameraObject.tag = "MainCamera";
            Camera camera = cameraObject.AddComponent<Camera>();
            camera.clearFlags = CameraClearFlags.SolidColor;
            camera.backgroundColor = new Color(0.42f, 0.55f, 0.72f);
            camera.fieldOfView = 65f;
            cameraObject.AddComponent<AudioListener>();
            PlayerCamera playerCamera = cameraObject.AddComponent<PlayerCamera>();
            playerCamera.Target = playerObject.transform;
            controller.PlayerCamera = playerCamera;
            controller.MainCamera = camera;

            // Lighting.
            var lightObject = new GameObject("Directional Light");
            lightObject.transform.rotation = Quaternion.Euler(50f, -30f, 0f);
            Light light = lightObject.AddComponent<Light>();
            light.type = LightType.Directional;
            light.color = new Color(1f, 0.87f, 0.72f);
            light.intensity = 1.35f;
            light.shadows = LightShadows.Soft;
            light.shadowResolution = UnityEngine.Rendering.LightShadowResolution.Medium;

            // Cinematic grade: fog, ACES tonemapping, bloom and vignette.
            var graphicsObject = new GameObject("GameGraphics");
            graphicsObject.AddComponent<GameGraphics>();

            // World: the original shipped level is rebuilt from recovered data.
            var worldObject = new GameObject("CityWorld");
            worldObject.AddComponent<CityWorld>();

            var recoveredWorldObject = new GameObject("RecoveredWorld");
            var recoveredWorld = recoveredWorldObject.AddComponent<RecoveredWorldLoader>();
            recoveredWorld.SceneName = "level8";
            recoveredWorld.BuildColliders = true;
            recoveredWorld.BuildSprites = false;
            recoveredWorld.BuildLights = true;

            var trafficObject = new GameObject("Traffic");
            var traffic = trafficObject.AddComponent<TrafficSystem>();
            traffic.Player = playerObject.transform;

            var pedObject = new GameObject("Pedestrians");
            var peds = pedObject.AddComponent<PedestrianSystem>();
            peds.Player = playerObject.transform;

            // Core ticks and HUD.
            var loopObject = new GameObject("GameLoop");
            loopObject.AddComponent<GameLoop>();

            var hudObject = new GameObject("HUD");
            hudObject.AddComponent<GameHUD>();
            hudObject.AddComponent<MobileControls>();

            // Flutter bridge for the embedded single APK.
            var bridgeObject = new GameObject("FlutterBridge");
            bridgeObject.AddComponent<Gta6FlutterBridge>();

            EditorSceneManager.SaveScene(scene, ScenePath);
            EditorBuildSettings.scenes = new[] { new EditorBuildSettingsScene(ScenePath, true) };
            AssetDatabase.SaveAssets();
            Debug.Log("GTA6 boot scene created with full gameplay systems at " + ScenePath);
        }
    }
}
