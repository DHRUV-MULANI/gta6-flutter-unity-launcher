using System.Collections.Generic;
using UnityEngine;
using GTA6.Core;
using GTA6.Platform;
using GTA6.World;
using GTA6.Vehicles;
using GTA6.Player;

namespace GTA6.Police
{
    public sealed class WantedSystem
    {
        private readonly EventBus bus;
        private readonly List<GameObject> spawned = new List<GameObject>();
        private float decayTimer;
        private float spawnTimer;
        private int lastSpawnedStars;

        public int Stars { get; private set; }
        public Vector3 PlayerPosition { get; private set; }

        public WantedSystem(EventBus bus) { this.bus = bus; }

        public void SetStars(int stars)
        {
            int next = Mathf.Clamp(stars, 0, 5);
            if (next == Stars) return;
            Stars = next;
            Debug.Log("Wanted stars: " + Stars);
            decayTimer = 0f;
            bus.Publish(new PoliceStarsChangeEvent { Stars = Stars, Increase = true });
            if (Stars >= 2) AndroidBridge.RequestAd("game_wanted");
            if (Stars == 0) ClearVehicles();
        }

        public void AddStar() => SetStars(Stars + 1);

        public void Clear()
        {
            SetStars(0);
            ClearVehicles();
        }

        private void ClearVehicles()
        {
            foreach (var go in spawned) if (go != null) Object.Destroy(go);
            spawned.Clear();
        }

        public void Update(float deltaTime, Vector3 playerPosition)
        {
            PlayerPosition = playerPosition;
            if (Stars <= 0) return;

            decayTimer += deltaTime;
            float required = 45f + Stars * 30f;
            if (decayTimer >= required)
            {
                decayTimer = 0f;
                SetStars(Stars - 1);
                return;
            }

            spawnTimer += deltaTime;
            float interval = Mathf.Max(4f, 14f - Stars * 2f);
            if (spawnTimer >= interval && spawned.Count < Stars + 1)
            {
                spawnTimer = 0f;
                SpawnPursuer(playerPosition);
                if (Stars >= 3 && spawned.Count < Stars) SpawnOfficer(playerPosition);
            }

            for (int i = spawned.Count - 1; i >= 0; i--)
            {
                if (spawned[i] == null) spawned.RemoveAt(i);
                else if (Vector3.Distance(spawned[i].transform.position, playerPosition) > 220f)
                {
                    Object.Destroy(spawned[i]);
                    spawned.RemoveAt(i);
                }
            }
            lastSpawnedStars = Stars;
        }

        private void SpawnPursuer(Vector3 playerPosition)
        {
            Vector3 at = playerPosition + new Vector3(Random.Range(-30f, 30f), 0f, Random.Range(-30f, 30f));
            at = CityWorld.RandomRoadPoint(at);
            var definition = new VehicleDefinition
            {
                Id = 3, Name = "Police Cruiser", MaxSpeed = 28f + Stars * 3f,
                Accel = 22f, Steer = 110f, BodyColor = new Color(0.10f, 0.13f, 0.28f)
            };
            var car = PolicePursuer.Create(at, definition, playerPosition);
            spawned.Add(car.gameObject);
        }

        private void SpawnOfficer(Vector3 playerPosition)
        {
            Vector3 at = playerPosition + new Vector3(Random.Range(-18f, 18f), 0f, Random.Range(-18f, 18f));
            var officer = PoliceOfficer.Create(at, playerPosition);
            spawned.Add(officer.gameObject);
        }
    }

    public sealed class PolicePursuer : MonoBehaviour
    {
        public float MaxSpeed = 30f;
        public float Aggression = 1f;
        private Transform target;
        private float shootTimer;
        private Renderer lightBar;

        public static PolicePursuer Create(Vector3 at, VehicleDefinition definition, Vector3 playerPosition)
        {
            Material red = GameArt.Mat("police_red", new Color(1f, 0.08f, 0.05f), 0f, 0.8f, new Color(1f, 0.05f, 0.02f), 3f);

            VehicleController vehicle = VehicleController.Create(at, Quaternion.identity, definition, null);
            vehicle.enabled = false;
            GameObject car = vehicle.gameObject;
            car.name = "PoliceCruiser";

            var bar = GameArt.Primitive(PrimitiveType.Cube, "LightBar", car.transform,
                Vector3.up * 1.65f, new Vector3(1.3f, 0.18f, 0.42f), red, false);

            var pursuer = car.AddComponent<PolicePursuer>();
            pursuer.MaxSpeed = definition.MaxSpeed;
            pursuer.lightBar = bar.GetComponent<Renderer>();
            pursuer.target = PlayerController.Instance != null ? PlayerController.Instance.transform : null;
            return pursuer;
        }

        private void Update()
        {
            if (lightBar != null)
            {
                Material flash = Mathf.Repeat(Time.time * 2.2f, 2f) < 1f
                    ? GameArt.Mat("police_red", new Color(1f, 0.08f, 0.05f), 0f, 0.8f, new Color(1f, 0.05f, 0.02f), 3f)
                    : GameArt.Mat("police_blue", new Color(0.08f, 0.25f, 1f), 0f, 0.8f, new Color(0.05f, 0.2f, 1f), 3f);
                lightBar.sharedMaterial = flash;
            }

            if (target == null) return;
            Vector3 toPlayer = target.position - transform.position;
            float distance = toPlayer.magnitude;
            Vector3 direction = toPlayer.normalized;

            Vector3 step = direction * MaxSpeed * Time.deltaTime;
            transform.position += step;
            transform.rotation = Quaternion.Slerp(transform.rotation,
                Quaternion.LookRotation(direction), Time.deltaTime * 3f);

            if (distance > 6f) return;
            shootTimer -= Time.deltaTime;
            if (shootTimer > 0f) return;
            shootTimer = 1.1f;
            var player = GameServices.Get<PlayerState>();
            player.ApplyDamage(6f, "police", GameServices.Get<EventBus>());
        }
    }

    public sealed class PoliceOfficer : MonoBehaviour
    {
        public float Damage = 5f;
        private Transform target;
        private Transform visual;
        private Vector3 visualBase;
        private float stridePhase;
        private float fireTimer;

        public static PoliceOfficer Create(Vector3 at, Vector3 playerPosition)
        {
            GameObject root = new GameObject("PoliceOfficer");
            root.transform.position = at + Vector3.up * 0.9f;

            string[] models =
            {
                "Soldier_LOD_0", "Soldier_LOD_1", "Police_LOD_0", "Police_LOD_1", "Police_LOD_2"
            };
            GameObject model = null;
            int start = Random.Range(0, models.Length);
            for (int i = 0; i < models.Length; i++)
            {
                model = RecoveredWorldLoader.SpawnModel(models[(start + i) % models.Length],
                    root.transform.position, root.transform.rotation, root.transform, true);
                if (model != null) break;
            }
            if (model != null)
            {
                model.name = "OfficerBody";
                model.transform.localPosition = Vector3.zero;
                model.transform.localRotation = Quaternion.identity;
                RecoveredWorldLoader.TintModel(model, new Color(0.78f, 0.88f, 1.12f, 1f));
            }
            else
            {
                Material uniform = GameArt.Mat("police_uniform", new Color(0.12f, 0.16f, 0.32f), 0f, 0.4f);
                GameArt.Primitive(PrimitiveType.Capsule, "Body", root.transform,
                    Vector3.zero, new Vector3(0.55f, 0.7f, 0.55f), uniform, false);
            }
            CapsuleCollider capsule = root.AddComponent<CapsuleCollider>();
            capsule.height = 1.8f;
            capsule.radius = 0.36f;

            var officer = root.AddComponent<PoliceOfficer>();
            officer.target = PlayerController.Instance != null ? PlayerController.Instance.transform : null;
            officer.visual = model != null ? model.transform : root.transform.Find("Body");
            officer.visualBase = officer.visual != null ? officer.visual.localPosition : Vector3.zero;
            return officer;
        }

        private void Update()
        {
            if (target == null) return;
            Vector3 toPlayer = target.position - transform.position;
            float distance = toPlayer.magnitude;
            if (distance > 2.5f)
            {
                transform.position += toPlayer.normalized * 4f * Time.deltaTime;
                transform.rotation = Quaternion.Slerp(transform.rotation,
                    Quaternion.LookRotation(toPlayer), Time.deltaTime * 6f);
            }

            if (visual != null)
            {
                stridePhase += Time.deltaTime * 10f;
                visual.localPosition = visualBase + new Vector3(
                    Mathf.Sin(stridePhase) * 0.025f,
                    Mathf.Abs(Mathf.Sin(stridePhase)) * 0.04f, 0f);
                visual.localRotation = Quaternion.Euler(0f, 0f, Mathf.Sin(stridePhase) * 2f);
            }

            fireTimer -= Time.deltaTime;
            if (distance > 30f || fireTimer > 0f) return;
            fireTimer = 1.4f;
            var player = GameServices.Get<PlayerState>();
            player.ApplyDamage(Damage, "officer", GameServices.Get<EventBus>());
            Debug.DrawLine(transform.position + Vector3.up, target.position + Vector3.up, Color.yellow, 0.2f);
        }
    }
}
