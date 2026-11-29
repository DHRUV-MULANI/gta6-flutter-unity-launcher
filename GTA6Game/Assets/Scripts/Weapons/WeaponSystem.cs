using System.Collections.Generic;
using UnityEngine;
using GTA6.Core;
using GTA6.Player;

namespace GTA6.Weapons
{
    [System.Serializable]
    public class WeaponDefinition
    {
        public int Id;
        public string Name;
        public int Damage;
        public float Range = 80f;
        public float FireInterval = 0.15f;
        public int Magazine = 30;
        public int Reserve = 180;
        public int Pellets = 1;
        public float Spread = 0.01f;
        public Color TracerColor = new Color(1f, 0.85f, 0.3f);
    }

    public struct WeaponFiredEvent
    {
        public int WeaponId;
        public Vector3 Origin;
    }

    public sealed class WeaponSystem
    {
        private readonly EventBus bus;
        private readonly List<WeaponDefinition> database = new List<WeaponDefinition>();
        private readonly Dictionary<int, int> ammo = new Dictionary<int, int>();
        private readonly Dictionary<int, int> reserve = new Dictionary<int, int>();
        private float nextFire;
        private static int fireLogCount;

        public int EquippedId { get; private set; } = 1;

        public WeaponSystem(EventBus bus)
        {
            this.bus = bus;
            database.Add(new WeaponDefinition { Id = 1, Name = "Pistol", Damage = 20, FireInterval = 0.22f, Magazine = 12, Reserve = 96 });
            database.Add(new WeaponDefinition { Id = 2, Name = "SMG", Damage = 11, FireInterval = 0.08f, Magazine = 45, Reserve = 270, Spread = 0.025f });
            database.Add(new WeaponDefinition { Id = 3, Name = "Rifle", Damage = 32, FireInterval = 0.13f, Magazine = 30, Reserve = 180 });
            database.Add(new WeaponDefinition { Id = 4, Name = "Shotgun", Damage = 14, FireInterval = 0.7f, Magazine = 8, Reserve = 48, Range = 35f, Pellets = 7, Spread = 0.09f, TracerColor = new Color(1f, 0.5f, 0.15f) });
            foreach (var weapon in database) { ammo[weapon.Id] = weapon.Magazine; reserve[weapon.Id] = weapon.Reserve; }
        }

        public IReadOnlyList<WeaponDefinition> Database => database;

        public WeaponDefinition Current
        {
            get
            {
                foreach (var weapon in database) if (weapon.Id == EquippedId) return weapon;
                return database[0];
            }
        }

        public void Equip(int id)
        {
            if (ammo.ContainsKey(id)) EquippedId = id;
        }

        public int Ammo => ammo.ContainsKey(EquippedId) ? ammo[EquippedId] : 0;
        public int ReserveAmmo => reserve.ContainsKey(EquippedId) ? reserve[EquippedId] : 0;

        public void Reload()
        {
            var weapon = Current;
            if (ammo[weapon.Id] >= weapon.Magazine || reserve[weapon.Id] <= 0) return;
            int needed = weapon.Magazine - ammo[weapon.Id];
            int taken = Mathf.Min(needed, reserve[weapon.Id]);
            ammo[weapon.Id] += taken;
            reserve[weapon.Id] -= taken;
        }

        public bool Fire(Camera camera, out Vector3 hitPoint)
        {
            hitPoint = Vector3.zero;
            WeaponDefinition weapon = Current;
            if (Time.time < nextFire) return false;

            if (ammo[weapon.Id] <= 0)
            {
                Reload();
                nextFire = Time.time + 0.35f;
                if (ammo[weapon.Id] <= 0) return false;
            }

            nextFire = Time.time + weapon.FireInterval;
            ammo[weapon.Id]--;
            if (fireLogCount++ < 3) Debug.Log("Weapon fired: " + weapon.Name);

            for (int i = 0; i < weapon.Pellets; i++)
            {
                Vector3 spread = new Vector3(
                    Random.Range(-weapon.Spread, weapon.Spread),
                    Random.Range(-weapon.Spread, weapon.Spread), 0f);
                Vector3 direction = (camera.transform.forward + camera.transform.right * spread.x +
                                     camera.transform.up * spread.y).normalized;
                Ray ray = new Ray(camera.transform.position, direction);
                Vector3 end = ray.origin + direction * weapon.Range;

                // The camera sits behind the player, so a plain Raycast would hit
                // the player's own CharacterController first. Skip our own body
                // and use the nearest remaining impact.
                RaycastHit[] hits = Physics.RaycastAll(ray, weapon.Range);
                if (hits.Length > 1)
                    System.Array.Sort(hits, (a, b) => a.distance.CompareTo(b.distance));

                foreach (var hit in hits)
                {
                    if (IsOwnBody(hit.collider)) continue;
                    end = hit.point;
                    hitPoint = hit.point;
                    var target = hit.collider.GetComponent<Damageable>();
                    if (target != null) target.Apply(weapon.Damage, "weapon:" + weapon.Id);
                    else Sparks(hit.point);
                    break;
                }
                Tracer(ray.origin + direction * 0.6f, end, weapon.TracerColor);
            }

            bus.Publish(new WeaponFiredEvent { WeaponId = weapon.Id, Origin = camera.transform.position });
            return true;
        }

        private static bool IsOwnBody(Collider collider)
        {
            var player = PlayerController.Instance;
            return player != null && collider != null &&
                   (collider.transform == player.transform ||
                    collider.transform.IsChildOf(player.transform));
        }

        private static void Tracer(Vector3 from, Vector3 to, Color color)
        {
            GameObject line = new GameObject("Tracer");
            var renderer = line.AddComponent<LineRenderer>();
            renderer.positionCount = 2;
            renderer.SetPosition(0, from);
            renderer.SetPosition(1, to);
            renderer.startWidth = 0.035f;
            renderer.endWidth = 0.01f;
            renderer.startColor = color;
            renderer.endColor = color;
            Object.Destroy(line, 0.07f);
        }

        private static void Sparks(Vector3 at)
        {
            GameObject spark = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            spark.name = "Spark";
            spark.transform.position = at;
            spark.transform.localScale = Vector3.one * 0.18f;
            spark.GetComponent<Renderer>().material.color = new Color(1f, 0.9f, 0.5f);
            Object.Destroy(spark.GetComponent<Collider>());
            Object.Destroy(spark, 0.12f);
        }

        public void AddAmmo(int weaponId, int rounds)
        {
            if (reserve.ContainsKey(weaponId)) reserve[weaponId] += rounds;
        }
    }
}
