using System.Collections.Generic;
using UnityEngine;
using UnityEngine.SceneManagement;

using GTA6.Missions;
using GTA6.Platform;
using GTA6.Player;
using GTA6.Police;
using GTA6.UI;
using GTA6.Vehicles;
using GTA6.Weapons;
using GTA6.World;

using LaunchContext = GTA6.Platform.AndroidBridge.LaunchContext;

namespace GTA6.Core
{
    /// <summary>
    /// Entry point. Sets up the full game: world, player, camera, traffic,
    /// pedestrians, police, weapons, missions, HUD and save/load. The original
    /// opened straight into gameplay; this does the same inside the single APK.
    /// </summary>
    public sealed class GameBootstrap : MonoBehaviour
    {
        [Header("Scene references")]
        public Transform playerSpawn;
        public List<GameObject> sectors = new List<GameObject>();

        [Header("Launcher")]
        public bool requestPermissionsOnStart = true;

        private readonly EventBus events = new EventBus();
        private LaunchContext launch;
        private SaveSystem saves;

        public EventBus Events => events;
        public Transform PlayerSpawn => playerSpawn;

        private void Awake()
        {
            Application.targetFrameRate = 60;
            Screen.orientation = ScreenOrientation.LandscapeLeft;
            Screen.fullScreen = true;

            saves = new SaveSystem();
            launch = AndroidBridge.ReadLaunchContext();

            var player = new PlayerState();
            var weapons = new WeaponSystem(events);
            var vehicles = new VehicleSystem();
            var wanted = new WantedSystem(events);
            var sectorStream = new SectorStreamer(sectors, playerSpawn);
            var missions = new MissionSystem(events, wanted, launch.Mission);

            GameServices.Register(events);
            GameServices.Register(this);
            GameServices.Register(saves);
            GameServices.Register(player);
            GameServices.Register(weapons);
            GameServices.Register(vehicles);
            GameServices.Register(wanted);
            GameServices.Register(sectorStream);
            GameServices.Register(missions);

            SaveData data = launch.FromLauncher ? saves.Load(launch.SaveSlot) : saves.Load(1);
            player.Restore(data);
            weapons.Equip(data.weaponId);
            vehicles.SetActiveVehicle(data.vehicleId);

            if (data.wantedStars > 0) wanted.SetStars(data.wantedStars);

            events.Subscribe<CrimeCommittedEvent>(OnCrime);

            if (FindFirstObjectByType<AutoTestDriver>() == null)
                gameObject.AddComponent<AutoTestDriver>();

            WireScene(player);
            SpawnStartingVehicles();
        }

        private void WireScene(PlayerState player)
        {
            var controller = PlayerController.Instance;
            if (controller == null) controller = FindFirstObjectByType<PlayerController>();
            if (controller == null) return;

            controller.transform.position = playerSpawn != null ? playerSpawn.position : Vector3.zero;
            player.Position = controller.transform.position;

            var cameraController = FindFirstObjectByType<PlayerCamera>();
            if (cameraController != null)
            {
                cameraController.Target = controller.transform;
                controller.PlayerCamera = cameraController;
                controller.MainCamera = cameraController.GetComponent<Camera>();
                cameraController.SnapBehind(controller.transform.forward);
            }

            BuildPlayerVisual(controller.transform);
        }

        private static void BuildPlayerVisual(Transform root)
        {
            if (root.Find("PlayerVisual") != null) return;
            var visual = new GameObject("PlayerVisual").transform;
            visual.SetParent(root, false);
            visual.localPosition = Vector3.zero;
            visual.localRotation = Quaternion.identity;

            GameObject body = RecoveredWorldLoader.SpawnModel("Male_LOD_0", root.position, root.rotation, visual, true);
            if (body == null) body = RecoveredWorldLoader.SpawnModel("Gangster_LOD_0", root.position, root.rotation, visual, true);
            if (body != null)
            {
                body.name = "PlayerBody";
                body.transform.localPosition = Vector3.zero;
                body.transform.localRotation = Quaternion.identity;
                RecoveredWorldLoader.TintModel(body, new Color(0.72f, 0.86f, 1.15f, 1f));
            }
            else
            {
                Material jacket = GameArt.Mat("player_jacket", new Color(0.14f, 0.24f, 0.44f), 0.05f, 0.4f);
                Material skin = GameArt.Mat("player_skin", new Color(0.82f, 0.66f, 0.52f), 0f, 0.45f);
                Material pants = GameArt.Mat("player_pants", new Color(0.10f, 0.11f, 0.16f), 0f, 0.35f);
                GameArt.Primitive(PrimitiveType.Capsule, "Torso", visual, Vector3.zero,
                    new Vector3(0.62f, 0.60f, 0.62f), jacket, false);
                GameArt.Primitive(PrimitiveType.Sphere, "Head", visual, Vector3.up * 0.85f,
                    Vector3.one * 0.42f, skin, false);
                GameArt.Primitive(PrimitiveType.Capsule, "Leg", visual, Vector3.down * 0.65f,
                    new Vector3(0.20f, 0.35f, 0.20f), pants, false);
            }

            var controller = root.GetComponent<PlayerController>();
            if (controller != null)
            {
                controller.VisualRoot = visual;
                controller.RefreshWeaponVisual();
            }
        }

        private void SpawnStartingVehicles()
        {
            var system = GameServices.Get<VehicleSystem>();
            Vector3 origin = playerSpawn != null ? playerSpawn.position : Vector3.zero;

            var sedan = VehicleController.Create(origin + new Vector3(8f, 0f, 6f),
                Quaternion.Euler(0f, 35f, 0f), system.Get(1), transform);
            var sports = VehicleController.Create(origin + new Vector3(-12f, 0f, 10f),
                Quaternion.Euler(0f, -60f, 0f), system.Get(2), transform);
            sedan.DisplayName = "Sedan";
            sports.DisplayName = "Sports";
        }

        private void OnCrime(CrimeCommittedEvent e)
        {
            var wanted = GameServices.Get<WantedSystem>();
            if (e.Stars > 0)
            {
                for (int i = 0; i < e.Stars; i++) wanted.AddStar();
            }
            AndroidBridge.RequestAd("game_wanted");
        }

        private void Start()
        {
            if (requestPermissionsOnStart)
            {
                AndroidBridge.RequestPermission("android.permission.POST_NOTIFICATIONS");
                AndroidBridge.RequestPermission("android.permission.READ_EXTERNAL_STORAGE");
            }

            if (!string.IsNullOrEmpty(launch.Mission) && launch.Mission != "none")
                GameServices.Get<MissionSystem>().StartMission(launch.Mission);

            Debug.Log("GTA6 ready: mode=" + launch.Mode +
                      " mission=" + launch.Mission + " slot=" + launch.SaveSlot);

            SendToFlutter.Send("scene_loaded");
        }

        private void OnApplicationPause(bool paused) { if (paused) SaveCurrent(launch.SaveSlot); }
        private void OnApplicationQuit() => SaveCurrent(launch.SaveSlot);

        public void SaveCurrent(int slot)
        {
            var player = GameServices.Get<PlayerState>();
            var weapons = GameServices.Get<WeaponSystem>();
            var vehicles = GameServices.Get<VehicleSystem>();
            var wanted = GameServices.Get<WantedSystem>();
            var missions = GameServices.Get<MissionSystem>();

            SaveData data = new SaveData
            {
                missionId = missions.CurrentMission ?? "none",
                money = player.Money,
                wantedStars = wanted.Stars,
                playerX = player.Position.x,
                playerY = player.Position.y,
                playerZ = player.Position.z,
                weaponId = weapons.EquippedId,
                vehicleId = vehicles.ActiveVehicleId
            };
            saves.Save(slot < 1 || slot > 3 ? 1 : slot, data);
        }
    }
}
