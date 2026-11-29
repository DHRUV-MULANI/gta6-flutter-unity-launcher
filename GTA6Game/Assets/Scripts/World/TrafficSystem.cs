using System.Collections.Generic;
using UnityEngine;
using GTA6.Core;
using GTA6.Vehicles;

namespace GTA6.World
{
    /// <summary>Spawns and drives civilian traffic on the procedural road grid.</summary>
    public sealed class TrafficSystem : MonoBehaviour
    {
        public Transform Player;
        public float SpawnInterval = 3.4f;
        public int MaxCars = 6;
        public float DespawnDistance = 110f;

        private readonly List<TrafficCar> cars = new List<TrafficCar>();
        private float timer;

        private void Update()
        {
            if (Player == null) return;
            for (int i = cars.Count - 1; i >= 0; i--)
            {
                if (cars[i] == null) { cars.RemoveAt(i); continue; }
                if (Vector3.Distance(cars[i].transform.position, Player.position) > DespawnDistance)
                {
                    Destroy(cars[i].gameObject);
                    cars.RemoveAt(i);
                }
            }

            timer += Time.deltaTime;
            if (timer < SpawnInterval || cars.Count >= MaxCars) return;
            timer = 0f;

            var system = GTA6.Core.GameServices.Get<VehicleSystem>();
            var definition = system.Get(Random.Range(1, 5));
            Vector3 position = CityWorld.RandomRoadPoint(Player.position);
            Vector3 direction = CityWorld.RoadDirection(position);
            if (Random.value > 0.5f) direction = -direction;

            cars.Add(TrafficCar.Create(position, direction, definition, transform));
        }
    }

    public sealed class TrafficCar : MonoBehaviour
    {
        public Vector3 Direction;
        public float Speed = 12f;
        private float nextDecision;

        public static TrafficCar Create(Vector3 position, Vector3 direction, VehicleDefinition definition, Transform parent)
        {
            string model;
            switch (definition.Id)
            {
                case 2: model = "ferrari_sport_Body_LOD_0"; break;
                case 3: model = "Police_LOD_0"; break;
                case 4: model = "ford_gt_sport_body_LOD_0"; break;
                default: model = "Hyundai_ elantra_body_LOD_0"; break;
            }

            Quaternion rotation = Quaternion.LookRotation(direction);
            GameObject car = RecoveredWorldLoader.SpawnModel(model, position + Vector3.up * 0.25f, rotation, parent, true);
            if (car == null)
                car = RecoveredWorldLoader.SpawnModel(model, position + Vector3.up * 0.25f, rotation, parent);
            if (car == null)
            {
                car = GameArt.Primitive(PrimitiveType.Cube, "Traffic_" + definition.Name, parent,
                    position + Vector3.up * 0.65f, new Vector3(1.8f, 0.85f, 3.8f),
                    GameArt.Mat("traffic_body_" + definition.Id, definition.BodyColor, 0.5f, 0.65f));
                car.transform.rotation = rotation;
            }
            car.name = "Traffic_" + definition.Name;

            BoxCollider collider = car.AddComponent<BoxCollider>();
            collider.center = new Vector3(0f, 0.7f, 0f);
            collider.size = new Vector3(1.9f, 1.4f, 4.2f);

            var driver = car.AddComponent<TrafficCar>();
            driver.Direction = direction.normalized;
            driver.Speed = Random.Range(9f, 16f);
            return driver;
        }

        private void Update()
        {
            transform.position += Direction * Speed * Time.deltaTime;
            transform.rotation = Quaternion.Slerp(transform.rotation,
                Quaternion.LookRotation(Direction), Time.deltaTime * 4f);

            if (Time.time < nextDecision) return;
            nextDecision = Time.time + Random.Range(0.5f, 1.2f);

            // At an intersection, sometimes turn.
            float grid = CityWorld.RoadSpacing;
            bool nearIntersection =
                Mathf.Abs(Mathf.Repeat(transform.position.x + grid / 2f, grid) - grid / 2f) < 2.5f ||
                Mathf.Abs(Mathf.Repeat(transform.position.z + grid / 2f, grid) - grid / 2f) < 2.5f;
            if (!nearIntersection || Random.value > 0.45f) return;

            Vector3 turn = Random.value > 0.5f
                ? new Vector3(Direction.z, 0f, -Direction.x)
                : new Vector3(-Direction.z, 0f, Direction.x);
            Direction = turn.normalized;

            // Snap to the road line after turning.
            Vector3 p = transform.position;
            if (Mathf.Abs(Direction.x) > 0.5f) p.z = Mathf.Round(p.z / grid) * grid;
            else p.x = Mathf.Round(p.x / grid) * grid;
            transform.position = p + Vector3.up * 0.65f;
        }
    }
}
