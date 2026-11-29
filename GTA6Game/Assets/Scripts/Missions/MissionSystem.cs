using System.Collections.Generic;
using UnityEngine;
using GTA6.Core;
using GTA6.Platform;
using GTA6.Player;
using GTA6.Police;
using GTA6.Vehicles;
using GTA6.World;

namespace GTA6.Missions
{
    [System.Serializable]
    public class MissionDefinition
    {
        public string Id;
        public string Title;
        public string Objective;
        public int Reward;
        public int RequiredStars;
        public float TimeLimitSeconds;
    }

    public sealed class MissionSystem
    {
        private readonly EventBus bus;
        private readonly WantedSystem wanted;
        private readonly List<MissionDefinition> definitions = new List<MissionDefinition>();
        private readonly List<PedestrianAI> targets = new List<PedestrianAI>();
        private float elapsed;
        private int killed;
        private int requiredKills;
        private bool vehicleStage;
        private Vector3 checkpoint;

        public MissionSystem(EventBus bus, WantedSystem wanted, string initialMission)
        {
            this.bus = bus;
            this.wanted = wanted;
            definitions.Add(new MissionDefinition
            {
                Id = "first_blood", Title = "First Blood",
                Objective = "Take down 2 marked targets.",
                Reward = 1000, RequiredStars = 1, TimeLimitSeconds = 240f
            });
            definitions.Add(new MissionDefinition
            {
                Id = "wheel_deal", Title = "Wheel Deal",
                Objective = "Steal the marked getaway car.",
                Reward = 1500, RequiredStars = 2, TimeLimitSeconds = 300f
            });
            definitions.Add(new MissionDefinition
            {
                Id = "most_wanted", Title = "Most Wanted",
                Objective = "Survive the police pursuit for 2 minutes.",
                Reward = 3000, RequiredStars = 4, TimeLimitSeconds = 120f
            });
            definitions.Add(new MissionDefinition
            {
                Id = "arena", Title = "Arena Waves",
                Objective = "Clear 5 waves of enemies.",
                Reward = 2500, RequiredStars = 0, TimeLimitSeconds = 0f
            });

            bus.Subscribe<PedKilledEvent>(OnPedKilled);
            bus.Subscribe<VehicleEnteredEvent>(OnVehicleEntered);
            bus.Subscribe<PlayerDiedEvent>(OnPlayerDied);

            if (!string.IsNullOrEmpty(initialMission) && initialMission != "none")
                StartMission(initialMission);
        }

        public string CurrentMission { get; private set; }
        public MissionDefinition Active
        {
            get
            {
                if (string.IsNullOrEmpty(CurrentMission)) return null;
                foreach (var definition in definitions) if (definition.Id == CurrentMission) return definition;
                return null;
            }
        }

        public IReadOnlyList<MissionDefinition> Definitions => definitions;
        public int Killed => killed;
        public int RequiredKills => requiredKills;
        public float Elapsed => elapsed;

        public bool StartMission(string id)
        {
            MissionDefinition mission = null;
            foreach (var definition in definitions) if (definition.Id == id) { mission = definition; break; }
            if (mission == null) return false;

            ClearTargets();
            CurrentMission = mission.Id;
            elapsed = 0f;
            killed = 0;
            vehicleStage = false;
            requiredKills = mission.Id == "first_blood" ? 2 : (mission.Id == "arena" ? 5 : 0);

            if (mission.RequiredStars > 0) wanted.SetStars(mission.RequiredStars);

            var peds = Object.FindFirstObjectByType<PedestrianSystem>();
            Vector3 origin = PlayerController.Instance != null ? PlayerController.Instance.transform.position : Vector3.zero;
            if (peds != null && requiredKills > 0)
            {
                for (int i = 0; i < requiredKills; i++)
                {
                    Vector3 at = origin + new Vector3(Random.Range(-22f, 22f), 0f, Random.Range(-22f, 22f));
                    targets.Add(peds.SpawnTarget(at));
                }
            }

            if (mission.Id == "wheel_deal")
            {
                checkpoint = origin + new Vector3(Random.Range(-35f, 35f), 0f, Random.Range(-35f, 35f));
                var definition = new VehicleDefinition
                {
                    Id = 2, Name = "Sports", MaxSpeed = 44f, Accel = 24f, Steer = 110f,
                    BodyColor = new Color(1f, 0.85f, 0.1f)
                };
                var car = VehicleController.Create(checkpoint, Quaternion.Euler(0f, Random.Range(0f, 360f), 0f), definition, null);
                targets.Add(null); // marker handled by HUD through checkpoint
            }

            Debug.Log("Mission started: " + mission.Title + " — " + mission.Objective);
            AndroidBridge.RequestAd("game_start");
            bus.Publish(new MissionProgressEvent { MissionId = mission.Id, Current = 0, Total = Mathf.Max(1, requiredKills) });
            return true;
        }

        /// <summary>In-game mission cycling so the player can start every
        /// mission without going through the launcher payload.</summary>
        public bool StartNext()
        {
            int index = -1;
            for (int i = 0; i < definitions.Count; i++) if (definitions[i].Id == CurrentMission) index = i;
            MissionDefinition next = definitions[(index + 1) % definitions.Count];
            if (!StartMission(next.Id)) return false;
            bus.Publish(new MissionStartedEvent { MissionId = next.Id, Title = next.Title });
            return true;
        }

        private void OnPedKilled(PedKilledEvent e)
        {
            if (string.IsNullOrEmpty(CurrentMission) || !e.MissionTarget) return;
            killed++;
            bus.Publish(new MissionProgressEvent { MissionId = CurrentMission, Current = killed, Total = requiredKills });
            if (killed >= requiredKills && (CurrentMission == "first_blood" || CurrentMission == "arena"))
                Complete();
        }

        private void OnVehicleEntered(VehicleEnteredEvent e)
        {
            if (CurrentMission != "wheel_deal") return;
            vehicleStage = true;
            Complete();
        }

        private void OnPlayerDied(PlayerDiedEvent e)
        {
            if (string.IsNullOrEmpty(CurrentMission)) return;
            bus.Publish(new MissionFailedEvent { MissionId = CurrentMission, Reason = "Busted" });
            ClearTargets();
            CurrentMission = null;
            wanted.Clear();
        }

        public void Update(float deltaTime)
        {
            MissionDefinition mission = Active;
            if (mission == null) return;

            for (int i = targets.Count - 1; i >= 0; i--)
                if (targets[i] == null) targets.RemoveAt(i);

            if (mission.TimeLimitSeconds > 0f)
            {
                elapsed += deltaTime;
                if (elapsed >= mission.TimeLimitSeconds) { Complete(); return; }
            }
        }

        public void Complete()
        {
            MissionDefinition mission = Active;
            if (mission == null) return;
            var player = GameServices.Get<PlayerState>();
            player.AddMoney(mission.Reward);
            bus.Publish(new MissionCompletedEvent { MissionId = mission.Id, Reward = mission.Reward });
            AndroidBridge.RequestAd("game_mission_complete");
            ClearTargets();
            CurrentMission = null;
            wanted.Clear();
            Debug.Log("Mission complete: " + mission.Title + " +$" + mission.Reward);
        }

        private void ClearTargets()
        {
            foreach (var target in targets) if (target != null) Object.Destroy(target.gameObject);
            targets.Clear();
        }

        public Vector3 Checkpoint => checkpoint;
        public bool HasCheckpoint => CurrentMission == "wheel_deal";
    }
}
