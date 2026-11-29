using System.Collections.Generic;
using UnityEngine;
using GTA6.Core;
using GTA6.Player;
using GTA6.UI;
using GTA6.World;

namespace GTA6.Vehicles
{
    [System.Serializable]
    public class VehicleDefinition
    {
        public int Id;
        public string Name;
        public float MaxSpeed = 28f;
        public float Accel = 16f;
        public float Steer = 95f;
        public float Brake = 24f;
        public Color BodyColor = Color.white;
    }

    public sealed class VehicleSystem
    {
        private readonly List<VehicleDefinition> database = new List<VehicleDefinition>();

        public int ActiveVehicleId { get; private set; }
        public bool IsDriving { get; private set; }

        public VehicleSystem()
        {
            database.Add(new VehicleDefinition { Id = 1, Name = "Sedan", MaxSpeed = 27f, BodyColor = new Color(0.75f, 0.22f, 0.20f) });
            database.Add(new VehicleDefinition { Id = 2, Name = "Sports", MaxSpeed = 44f, Accel = 24f, Steer = 110f, BodyColor = new Color(0.95f, 0.55f, 0.10f) });
            database.Add(new VehicleDefinition { Id = 3, Name = "Police Cruiser", MaxSpeed = 36f, Accel = 19f, BodyColor = new Color(0.12f, 0.16f, 0.32f) });
            database.Add(new VehicleDefinition { Id = 4, Name = "Muscle", MaxSpeed = 38f, Accel = 20f, BodyColor = new Color(0.20f, 0.55f, 0.30f) });
        }

        public IReadOnlyList<VehicleDefinition> Database => database;

        public void SetActiveVehicle(int id)
        {
            foreach (var v in database) if (v.Id == id) { ActiveVehicleId = id; return; }
            ActiveVehicleId = 1;
        }

        public VehicleDefinition Active
        {
            get
            {
                foreach (var v in database) if (v.Id == ActiveVehicleId) return v;
                return database[0];
            }
        }

        public VehicleDefinition Get(int id)
        {
            foreach (var v in database) if (v.Id == id) return v;
            return database[0];
        }

        public void Enter(int id) { SetActiveVehicle(id); IsDriving = true; }
        public void Exit() { IsDriving = false; }
    }

    [RequireComponent(typeof(Rigidbody))]
    public sealed class VehicleController : MonoBehaviour
    {
        private static readonly List<VehicleController> All = new List<VehicleController>();

        public int VehicleId = 1;
        public string DisplayName = "Sedan";
        public float MaxSpeed = 27f;
        public float Accel = 16f;
        public float Steer = 95f;
        public float Brake = 24f;

        public bool IsOccupied { get; private set; }
        public float Speed => body != null ? body.linearVelocity.magnitude : 0f;
        public string VehicleName => DisplayName;

        private Rigidbody body;
        private PlayerController driver;
        private float inputThrottle;
        private float inputSteer;
        private bool inputBoost;

        public static VehicleController FindNearest(Vector3 origin, float radius)
        {
            VehicleController best = null;
            float bestDistance = radius;
            foreach (var vehicle in All)
            {
                if (vehicle == null || vehicle.IsOccupied) continue;
                float distance = Vector3.Distance(vehicle.transform.position, origin);
                if (distance < bestDistance) { bestDistance = distance; best = vehicle; }
            }
            return best;
        }

        private void Awake()
        {
            body = GetComponent<Rigidbody>();
            body.mass = 900f;
            body.linearDamping = 0.35f;
            body.angularDamping = 2.5f;
            body.centerOfMass = new Vector3(0f, -0.4f, 0f);
            All.Add(this);
        }

        private void OnDestroy() => All.Remove(this);

        public void Enter(PlayerController player)
        {
            driver = player;
            IsOccupied = true;
            RecoveredWorldLoader.PlaySound("enterCar", transform.position, 0.7f);
        }

        public void Exit()
        {
            driver = null;
            IsOccupied = false;
            RecoveredWorldLoader.PlaySound("enterCar", transform.position, 0.5f);
        }

        public void SetInput(float throttle, float steerInput, bool boost)
        {
            inputThrottle = throttle;
            inputSteer = steerInput;
            inputBoost = boost;
        }

        private void FixedUpdate()
        {
            if (!IsOccupied || body == null) return;
            float speedMultiplier = inputBoost ? 1.35f : 1f;
            float forwardSpeed = Vector3.Dot(body.linearVelocity, transform.forward);

            if (Mathf.Abs(inputThrottle) > 0.05f)
            {
                float force = inputThrottle > 0f ? Accel * inputThrottle * speedMultiplier : Brake * inputThrottle;
                if (inputThrottle > 0f && forwardSpeed > MaxSpeed * speedMultiplier) force = 0f;
                body.AddForce(transform.forward * force, ForceMode.Acceleration);
            }
            else body.AddForce(-body.linearVelocity * 0.6f, ForceMode.Acceleration);

            float steerForce = inputSteer * Steer * Mathf.Clamp01(Mathf.Abs(forwardSpeed) / 8f + 0.25f);
            body.AddTorque(Vector3.up * steerForce * Time.fixedDeltaTime * 8f, ForceMode.VelocityChange);

            if (transform.up.y < 0.2f)
            {
                Quaternion upright = Quaternion.Euler(0f, transform.eulerAngles.y, 0f);
                transform.rotation = Quaternion.Slerp(transform.rotation, upright, Time.fixedDeltaTime * 3f);
            }
        }

        public void Configure(VehicleDefinition definition)
        {
            VehicleId = definition.Id;
            DisplayName = definition.Name;
            MaxSpeed = definition.MaxSpeed;
            Accel = definition.Accel;
            Steer = definition.Steer;
            Brake = definition.Brake;
        }

        public static VehicleController Create(Vector3 position, Quaternion rotation, VehicleDefinition definition, Transform parent)
        {
            string bodyModel;
            string wheelModel;
            switch (definition.Id)
            {
                case 2: bodyModel = "ferrari_sport_Body_LOD_0"; wheelModel = "ferrari_Wheel_LOD_0"; break;
                case 3: bodyModel = "Police_LOD_0"; wheelModel = "Cadillac_Wheel_LOD_0"; break;
                case 4: bodyModel = "ford_gt_sport_body_LOD_0"; wheelModel = "ford_gt_wheel_LOD_0"; break;
                default: bodyModel = "Hyundai_ elantra_body_LOD_0"; wheelModel = "Hyundai_ elantra_Wheel_LOD_0"; break;
            }

            GameObject car = RecoveredWorldLoader.SpawnModel(bodyModel, position + Vector3.up * 0.25f,
                rotation, parent, true);
            if (car == null)
                car = RecoveredWorldLoader.SpawnModel(bodyModel, position + Vector3.up * 0.25f, rotation, parent);
            if (car == null)
            {
                car = GameArt.Primitive(PrimitiveType.Cube, "Vehicle_" + definition.Name, parent,
                    position + Vector3.up * 0.75f, new Vector3(1.9f, 0.85f, 4.2f),
                    GameArt.Mat("veh_body_" + definition.Id, definition.BodyColor, 0.55f, 0.7f));
                car.transform.rotation = rotation;
            }
            car.name = "Vehicle_" + definition.Name;

            for (int i = 0; i < 4; i++)
            {
                Vector3 local = new Vector3(i % 2 == 0 ? -0.95f : 0.95f, 0.35f, i < 2 ? 1.35f : -1.35f);
                GameObject wheel = RecoveredWorldLoader.SpawnModel(wheelModel,
                    car.transform.TransformPoint(local),
                    car.transform.rotation * Quaternion.Euler(0f, 0f, 90f), car.transform, true);
                if (wheel != null)
                {
                    wheel.name = "Wheel";
                    wheel.transform.localPosition = local;
                    wheel.transform.localRotation = Quaternion.Euler(0f, 0f, 90f);
                }
            }

            BoxCollider collider = car.AddComponent<BoxCollider>();
            collider.center = new Vector3(0f, 0.75f, 0f);
            collider.size = new Vector3(2f, 1.5f, 4.4f);

            var rigidbody = car.AddComponent<Rigidbody>();
            rigidbody.mass = 900f;
            rigidbody.linearDamping = 0.35f;
            rigidbody.angularDamping = 2.5f;
            rigidbody.centerOfMass = new Vector3(0f, -0.4f, 0f);

            var controller = car.AddComponent<VehicleController>();
            controller.Configure(definition);
            return controller;
        }
    }
}
