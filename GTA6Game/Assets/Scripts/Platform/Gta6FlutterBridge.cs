using UnityEngine;

using GTA6.Core;
using GTA6.Missions;
using GTA6.Player;
using GTA6.Police;
using GTA6.UI;
using GTA6.Vehicles;
using GTA6.Weapons;

namespace GTA6.Platform
{
    /// <summary>
    /// Message entry point used when the game is embedded inside the single
    /// GTA 6 APK. Flutter calls public string methods on the "FlutterBridge"
    /// GameObject; this class answers over the same channel.
    /// </summary>
    public sealed class Gta6FlutterBridge : MonoBehaviour
    {
        [System.Serializable]
        public sealed class LaunchPayload
        {
            public string mode = "continue";
            public string mission = "";
            public int saveSlot = 1;
        }

        /// <summary>Starts the requested mission from the title screen.</summary>
        public void StartGame(string payload)
        {
            LaunchPayload launch;
            try
            {
                launch = string.IsNullOrEmpty(payload)
                    ? new LaunchPayload()
                    : JsonUtility.FromJson<LaunchPayload>(payload) ?? new LaunchPayload();
            }
            catch (System.Exception)
            {
                launch = new LaunchPayload();
            }

            if (launch.mode == "new") ResetNewGame(launch.saveSlot);

            if (!string.IsNullOrEmpty(launch.mission) && launch.mission != "none")
            {
                MissionSystem missions;
                if (GameServices.TryGet(out missions)) missions.StartMission(launch.mission);
            }

            Debug.Log("GTA6 embedded launch: mode=" + launch.mode +
                      " mission=" + launch.mission + " slot=" + launch.saveSlot);
            SendToFlutter.Send("gta6_game_started");
        }

        /// <summary>
        /// Receives a normalised pointer event captured by Flutter. Unity's
        /// legacy touch input is unreliable inside the embedded platform view,
        /// so Flutter is the single source of live touch input.
        /// </summary>
        public void SetTouch(string payload)
        {
            MobileControls.HandlePointer(payload);
        }

        /// <summary>Asks the Flutter shell to show a Firestore-configured ad.</summary>
        public void RequestAd(string format)
        {
            SendToFlutter.Send("gta6_request_ad:" + (format ?? "interstitial"));
        }

        /// <summary>Returns control to the title screen in the same APK.</summary>
        public void BackToMenu(string unused)
        {
            SendToFlutter.Send("gta6_back_to_menu");
        }

        private static void ResetNewGame(int slot)
        {
            SaveSystem saves;
            if (GameServices.TryGet(out saves)) saves.Clear(slot > 0 ? slot : 1);

            PlayerState state;
            if (GameServices.TryGet(out state))
            {
                state.Health = state.MaxHealth;
                state.Armor = 0f;
                state.Stamina = state.MaxStamina;
                state.Money = 500;
                state.Level = 1;
                state.Experience = 0;
            }

            WantedSystem wanted;
            if (GameServices.TryGet(out wanted)) wanted.Clear();

            WeaponSystem weapons;
            if (GameServices.TryGet(out weapons)) weapons.Equip(1);

            VehicleSystem vehicles;
            if (GameServices.TryGet(out vehicles)) vehicles.SetActiveVehicle(0);

            GameBootstrap bootstrap;
            if (GameServices.TryGet(out bootstrap) && bootstrap.PlayerSpawn != null)
            {
                PlayerController player = PlayerController.Instance;
                if (player == null) player = Object.FindFirstObjectByType<PlayerController>();
                if (player != null)
                {
                    CharacterController character = player.GetComponent<CharacterController>();
                    if (character != null) character.enabled = false;
                    player.transform.position = bootstrap.PlayerSpawn.position;
                    player.transform.rotation = bootstrap.PlayerSpawn.rotation;
                    if (character != null) character.enabled = true;
                    if (player.VisualRoot != null) player.VisualRoot.gameObject.SetActive(true);
                    state.Position = player.transform.position;
                    player.RefreshWeaponVisual();
                }

                PlayerCamera camera = Object.FindFirstObjectByType<PlayerCamera>();
                if (camera != null) camera.SnapBehind(bootstrap.PlayerSpawn.forward);
            }

            MissionSystem missions;
            if (GameServices.TryGet(out missions)) missions.StartMission("first_blood");
        }
    }
}
