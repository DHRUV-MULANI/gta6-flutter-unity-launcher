using System.Collections.Generic;
using UnityEngine;
using GTA6.Core;
using GTA6.Missions;
using GTA6.Weapons;

namespace GTA6.World
{
    /// <summary>Spawns pedestrians that wander sidewalks and panic at gunfire.</summary>
    public sealed class PedestrianSystem : MonoBehaviour
    {
        public Transform Player;
        public int MaxPeds = 8;
        public float SpawnInterval = 2.2f;
        public float DespawnDistance = 95f;

        private readonly List<PedestrianAI> peds = new List<PedestrianAI>();
        private float timer;

        private void Start()
        {
            // Start runs after GameBootstrap.Awake has registered services.
            var bus = GameServices.Get<EventBus>();
            bus.Subscribe<WeaponFiredEvent>(OnGunshot);
        }

        private void OnDisable()
        {
            EventBus bus;
            if (GameServices.TryGet(out bus)) bus.Unsubscribe<WeaponFiredEvent>(OnGunshot);
        }

        private void OnGunshot(WeaponFiredEvent e)
        {
            foreach (var ped in peds)
            {
                if (ped == null) continue;
                if (Vector3.Distance(ped.transform.position, e.Origin) < 35f) ped.Panic(e.Origin);
            }
        }

        private void Update()
        {
            if (Player == null) return;
            for (int i = peds.Count - 1; i >= 0; i--)
            {
                if (peds[i] == null) { peds.RemoveAt(i); continue; }
                if (Vector3.Distance(peds[i].transform.position, Player.position) > DespawnDistance)
                {
                    Destroy(peds[i].gameObject);
                    peds.RemoveAt(i);
                }
            }

            timer += Time.deltaTime;
            if (timer < SpawnInterval || peds.Count >= MaxPeds) return;
            timer = 0f;

            Vector3 position = CityWorld.RandomRoadPoint(Player.position);
            // Offset onto the sidewalk.
            Vector3 roadDir = CityWorld.RoadDirection(position);
            position += new Vector3(roadDir.z, 0f, -roadDir.x) * Random.Range(5f, 8f);
            peds.Add(PedestrianAI.Create(position, transform, false));
        }

        /// <summary>Spawns a mission target that can be tracked on the HUD.</summary>
        public PedestrianAI SpawnTarget(Vector3 at)
        {
            var target = PedestrianAI.Create(at, transform, true);
            peds.Add(target);
            return target;
        }

        public List<PedestrianAI> Active => peds;
    }

    public sealed class PedestrianAI : MonoBehaviour
    {
        public bool MissionTarget;
        public Vector3 Direction;
        public float Speed = 1.8f;

        private float panicTimer;
        private Vector3 panicOrigin;
        private Damageable damageable;
        private Transform visual;
        private Vector3 visualBase;
        private float stridePhase;

        public static PedestrianAI Create(Vector3 position, Transform parent, bool missionTarget)
        {
            GameObject root = new GameObject(missionTarget ? "MissionTarget" : "Pedestrian");
            root.transform.position = position + Vector3.up * 0.9f;
            root.transform.SetParent(parent, true);

            string[] models = missionTarget
                ? new[] { "Boss_mafia_LOD_0", "Mafia_LOD_0", "Yakuza_LOD_0", "Gangster_LOD_0" }
                : new[]
                {
                    "Male_LOD_0", "Female_LOD_0", "Gangster_LOD_0", "Fat_LOD_0",
                    "Bodybuilder_LOD_0", "Mafia_LOD_0", "Yakuza_LOD_0", "Soldier_LOD_0"
                };
            GameObject model = null;
            int start = Random.Range(0, models.Length);
            for (int i = 0; i < models.Length; i++)
            {
                string candidate = models[(start + i) % models.Length];
                model = RecoveredWorldLoader.SpawnModel(candidate, root.transform.position,
                    root.transform.rotation, root.transform, true);
                if (model != null) break;
            }
            if (model == null)
            {
                Material shirtMat = GameArt.Mat("ped_shirt", new Color(0.20f, 0.35f, 0.55f), 0f, 0.35f);
                Material skinMat = GameArt.Mat("ped_skin_0", new Color(0.83f, 0.68f, 0.55f), 0f, 0.4f);
                GameArt.Primitive(PrimitiveType.Capsule, "Body", root.transform, Vector3.zero,
                    new Vector3(0.55f, 0.7f, 0.55f), shirtMat, false);
                GameArt.Primitive(PrimitiveType.Sphere, "Head", root.transform, Vector3.up * 0.85f,
                    Vector3.one * 0.42f, skinMat, false);
            }
            else
            {
                model.name = "PedBody";
                model.transform.localPosition = Vector3.zero;
                model.transform.localRotation = Quaternion.identity;
                float scale = Random.Range(0.94f, 1.08f);
                model.transform.localScale = Vector3.one * scale;
                Color[] outfits =
                {
                    new Color(1.16f, 0.72f, 0.62f, 1f),
                    new Color(0.62f, 0.86f, 1.18f, 1f),
                    new Color(0.72f, 1.10f, 0.68f, 1f),
                    new Color(1.08f, 0.94f, 0.62f, 1f),
                    new Color(0.88f, 0.74f, 1.12f, 1f),
                };
                RecoveredWorldLoader.TintModel(model, outfits[Random.Range(0, outfits.Length)]);
            }

            var capsule = root.AddComponent<CapsuleCollider>();
            capsule.height = 1.8f;
            capsule.radius = 0.35f;

            var ai = root.AddComponent<PedestrianAI>();
            ai.visual = model != null ? model.transform : root.transform.Find("Body");
            ai.visualBase = ai.visual != null ? ai.visual.localPosition : Vector3.zero;
            ai.MissionTarget = missionTarget;
            ai.Direction = new Vector3(Random.Range(-1f, 1f), 0f, Random.Range(-1f, 1f)).normalized;
            ai.Speed = Random.Range(1.2f, 2.4f);

            var damageable = root.AddComponent<Damageable>();
            damageable.Health = missionTarget ? 80f : 45f;
            damageable.OnKilled = ai.Killed;
            ai.damageable = damageable;

            if (missionTarget)
            {
                var beacon = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
                beacon.name = "TargetBeacon";
                beacon.transform.SetParent(root.transform, false);
                beacon.transform.localPosition = Vector3.up * 1.6f;
                beacon.transform.localScale = new Vector3(0.5f, 0.05f, 0.5f);
                beacon.GetComponent<Renderer>().material.color = new Color(1f, 0.85f, 0.1f);
                Destroy(beacon.GetComponent<Collider>());
            }
            return ai;
        }

        public void Panic(Vector3 origin)
        {
            panicTimer = 6f;
            panicOrigin = origin;
            Speed = 5.5f;
        }

        private void Update()
        {
            if (damageable != null && damageable.Dead) return;

            if (panicTimer > 0f)
            {
                panicTimer -= Time.deltaTime;
                Direction = (transform.position - panicOrigin).normalized;
            }
            else if (Random.value < 0.004f)
            {
                Direction = new Vector3(Random.Range(-1f, 1f), 0f, Random.Range(-1f, 1f)).normalized;
            }

            Vector3 next = transform.position + Direction * Speed * Time.deltaTime;
            if (Mathf.Abs(next.x) > CityWorld.CityRadius || Mathf.Abs(next.z) > CityWorld.CityRadius)
                Direction = -Direction;
            transform.position = next;
            transform.rotation = Quaternion.Slerp(transform.rotation,
                Quaternion.LookRotation(Direction), Time.deltaTime * 6f);

            if (visual != null)
            {
                stridePhase += Time.deltaTime * (2f + Speed * 4f);
                float bob = Mathf.Abs(Mathf.Sin(stridePhase)) * 0.035f;
                float sway = Mathf.Sin(stridePhase) * 0.025f;
                visual.localPosition = visualBase + new Vector3(sway, bob, 0f);
                visual.localRotation = Quaternion.Euler(0f, 0f, Mathf.Sin(stridePhase) * 2.2f);
            }
        }

        private void Killed(float amount, string source)
        {
            var bus = GameServices.Get<EventBus>();
            RecoveredWorldLoader.PlaySound(MissionTarget ? "vocalizeAgressiveMan1" : "hitManVocalize1",
                transform.position, 0.6f);
            Debug.Log(MissionTarget ? "Mission target down" : "Pedestrian down");
            int reward = MissionTarget ? 250 : 25;
            bus.Publish(new PedKilledEvent
            {
                Position = transform.position,
                Reward = reward,
                MissionTarget = MissionTarget
            });
            var player = GameServices.Get<GTA6.Player.PlayerState>();
            player.AddMoney(reward);
            if (MissionTarget) bus.Publish(new CrimeCommittedEvent
            {
                Type = "murder", Position = transform.position, Stars = 1
            });
            Destroy(gameObject, 0.2f);
        }
    }
}
