using UnityEngine;
using GTA6.Core;
using GTA6.Missions;
using GTA6.UI;
using GTA6.Vehicles;
using GTA6.Weapons;
using GTA6.World;

namespace GTA6.Player
{
    [RequireComponent(typeof(CharacterController))]
    public sealed class PlayerController : MonoBehaviour
    {
        [Header("Movement")]
        public float WalkSpeed = 5.5f;
        public float SprintSpeed = 10f;
        public float AimSpeed = 3f;
        public float JumpHeight = 1.4f;
        public float Gravity = -24f;
        public float RotationSpeed = 14f;

        [Header("References")]
        public PlayerCamera PlayerCamera;
        public Camera MainCamera;
        public Transform VisualRoot;

        private CharacterController controller;
        private PlayerState state;
        private EventBus bus;
        private WeaponSystem weapons;
        private VehicleController drivenVehicle;
        private float verticalVelocity;
        private float fireTimer;
        private bool isDead;
        private float respawnTimer;
        private GameObject weaponModel;
        private float stridePhase;
        private Vector3 visualBasePosition;

        public bool IsDriving => drivenVehicle != null;
        public VehicleController DrivenVehicle => drivenVehicle;
        public static PlayerController Instance { get; private set; }

        private void Awake()
        {
            controller = GetComponent<CharacterController>();
            Instance = this;
        }

        private void Start()
        {
            state = GameServices.Get<PlayerState>();
            bus = GameServices.Get<EventBus>();
            weapons = GameServices.Get<WeaponSystem>();

            Damageable damageable = GetComponent<Damageable>();
            if (damageable == null) damageable = gameObject.AddComponent<Damageable>();
            damageable.State = state;

            bus.Subscribe<PlayerDiedEvent>(OnPlayerDied);
            if (VisualRoot != null) visualBasePosition = VisualRoot.localPosition;
            RefreshWeaponVisual();
        }

        private void OnDestroy()
        {
            if (bus != null) bus.Unsubscribe<PlayerDiedEvent>(OnPlayerDied);
        }

        private void Update()
        {
            if (state.Health <= 0f)
            {
                respawnTimer -= Time.deltaTime;
                if (respawnTimer <= 0f)
                {
                    var bootstrap = GameServices.Get<GameBootstrap>();
                    state.Respawn(bootstrap.playerSpawn.position);
                    controller.enabled = false;
                    transform.position = state.Position;
                    controller.enabled = true;
                    if (VisualRoot != null) VisualRoot.gameObject.SetActive(true);
                    isDead = false;
                }
                return;
            }

            if (MobileControls.SaveDown)
            {
                GameServices.Get<GameBootstrap>().SaveCurrent(1);
                bus.Publish(new MissionProgressEvent { MissionId = "system", Current = 1, Total = 1 });
            }

            if (MobileControls.MissionDown)
            {
                MissionSystem missions;
                if (GameServices.TryGet(out missions)) missions.StartNext();
            }

            if (MobileControls.WeaponNextDown) NextWeapon(1);
            if (MobileControls.WeaponPrevDown) NextWeapon(-1);
            if (MobileControls.ReloadDown) weapons.Reload();

            if (MobileControls.EnterDown)
            {
                if (drivenVehicle != null) ExitVehicle();
                else TryEnterVehicle();
            }

            if (drivenVehicle != null)
            {
                if (VisualRoot != null && VisualRoot.gameObject.activeSelf) VisualRoot.gameObject.SetActive(false);
                drivenVehicle.SetInput(MobileControls.Move.y, MobileControls.Move.x, MobileControls.SprintHeld);
                state.Position = drivenVehicle.transform.position;
                return;
            }

            MoveOnFoot();
            UpdateActions();
            state.Position = transform.position;
        }

        private void MoveOnFoot()
        {
            Vector3 camForward = PlayerCamera != null ? PlayerCamera.FlatForward : transform.forward;
            Vector3 camRight = PlayerCamera != null ? PlayerCamera.FlatRight : transform.right;
            Vector3 direction = camForward * MobileControls.Move.y + camRight * MobileControls.Move.x;
            if (direction.sqrMagnitude > 1f) direction.Normalize();

            bool sprint = MobileControls.SprintHeld && state.Stamina > 1f && !MobileControls.AimHeld;
            state.Stamina = Mathf.Clamp(state.Stamina + (sprint ? -20f : 12f) * Time.deltaTime, 0f, state.MaxStamina);

            float speed = MobileControls.AimHeld ? AimSpeed : (sprint ? SprintSpeed : WalkSpeed);

            if (controller.isGrounded)
            {
                verticalVelocity = -2f;
                if (MobileControls.JumpDown && state.Stamina > 12f)
                {
                    verticalVelocity = Mathf.Sqrt(JumpHeight * -2f * Gravity);
                    state.Stamina -= 12f;
                }
            }
            else verticalVelocity += Gravity * Time.deltaTime;

            controller.Move((direction * speed + Vector3.up * verticalVelocity) * Time.deltaTime);

            if (direction.sqrMagnitude > 0.02f)
            {
                Quaternion target = Quaternion.LookRotation(direction);
                transform.rotation = Quaternion.Slerp(transform.rotation, target, RotationSpeed * Time.deltaTime);
            }

            AnimateVisual(direction, speed, sprint);
        }

        /// <summary>
        /// The recovered characters are single static meshes, so the shipped
        /// animation clips contain no usable curves. This adds an original GTA
        /// style run bob, sway and lean so movement is immediately visible.
        /// </summary>
        private void AnimateVisual(Vector3 direction, float speed, bool sprint)
        {
            if (VisualRoot == null) return;

            float motion = new Vector2(direction.x, direction.z).magnitude;
            if (motion > 0.02f)
            {
                stridePhase += Time.deltaTime * (sprint ? 14f : 9f) * Mathf.Clamp01(speed / WalkSpeed);
                float bob = Mathf.Abs(Mathf.Sin(stridePhase)) * 0.055f;
                float sway = Mathf.Sin(stridePhase) * 0.035f;
                float pitch = Mathf.Sin(stridePhase * 2f) * 1.8f;
                float roll = Mathf.Sin(stridePhase) * 2.4f;
                float lean = MobileControls.AimHeld ? -8f : 0f;

                Vector3 target = visualBasePosition + new Vector3(sway, bob, 0f);
                VisualRoot.localPosition = Vector3.Lerp(VisualRoot.localPosition, target, Time.deltaTime * 12f);
                VisualRoot.localRotation = Quaternion.Slerp(VisualRoot.localRotation,
                    Quaternion.Euler(pitch, 0f, lean + roll), Time.deltaTime * 10f);
            }
            else
            {
                VisualRoot.localPosition = Vector3.Lerp(VisualRoot.localPosition,
                    visualBasePosition, Time.deltaTime * 10f);
                float lean = MobileControls.AimHeld ? -8f : 0f;
                VisualRoot.localRotation = Quaternion.Slerp(VisualRoot.localRotation,
                    Quaternion.Euler(0f, 0f, lean), Time.deltaTime * 8f);
            }
        }

        private void UpdateActions()
        {
            fireTimer -= Time.deltaTime;
            if (MobileControls.FireHeld && fireTimer <= 0f && MainCamera != null)
            {
                Vector3 point;
                if (weapons.Fire(MainCamera, out point)) fireTimer = 0.02f;
            }
        }

        private void NextWeapon(int delta)
        {
            var database = weapons.Database;
            int index = 0;
            for (int i = 0; i < database.Count; i++) if (database[i].Id == weapons.EquippedId) index = i;
            int next = (index + delta + database.Count) % database.Count;
            weapons.Equip(database[next].Id);
            RefreshWeaponVisual();
            bus.Publish(new WeaponSwitchedEvent { WeaponId = database[next].Id, Name = database[next].Name });
        }

        private void TryEnterVehicle()
        {
            VehicleController nearest = VehicleController.FindNearest(transform.position, 4.5f);
            if (nearest == null) return;
            drivenVehicle = nearest;
            if (VisualRoot != null) VisualRoot.gameObject.SetActive(false);
            Debug.Log("Entered vehicle: " + nearest.VehicleName);
            nearest.Enter(this);
            GameServices.Get<VehicleSystem>().Enter(nearest.VehicleId);
            controller.enabled = false;
            bus.Publish(new VehicleEnteredEvent { VehicleId = nearest.VehicleId, Name = nearest.VehicleName });
            if (PlayerCamera != null) PlayerCamera.SnapBehind(nearest.transform.forward);
        }

        private void ExitVehicle()
        {
            if (drivenVehicle == null) return;
            Vector3 exit = drivenVehicle.transform.position + drivenVehicle.transform.right * 2.2f;
            drivenVehicle.Exit();
            drivenVehicle = null;
            if (VisualRoot != null) VisualRoot.gameObject.SetActive(true);
            GameServices.Get<VehicleSystem>().Exit();
            controller.enabled = true;
            transform.position = exit;
            state.Position = exit;
            if (PlayerCamera != null) PlayerCamera.SnapBehind(transform.forward);
        }

        public void RefreshWeaponVisual()
        {
            if (weaponModel != null) Destroy(weaponModel);
            weaponModel = null;
            if (VisualRoot == null) return;

            string model;
            switch (weapons != null ? weapons.EquippedId : 1)
            {
                case 2: model = "Automat1"; break;
                case 3: model = "Ak_74"; break;
                case 4: model = "Automat2"; break;
                default: model = "mesh_cutscene_Pistol"; break;
            }

            Vector3 hand = VisualRoot.position + VisualRoot.right * 0.46f +
                           VisualRoot.up * 1.15f + VisualRoot.forward * 0.38f;
            Quaternion rotation = VisualRoot.rotation * Quaternion.Euler(0f, 90f, -90f);
            weaponModel = RecoveredWorldLoader.SpawnModel(model, hand, rotation, VisualRoot, true);
            if (weaponModel == null) weaponModel = RecoveredWorldLoader.SpawnModel(model, hand, rotation, VisualRoot);
            if (weaponModel != null) weaponModel.name = "EquippedWeapon";
        }

        private void OnPlayerDied(PlayerDiedEvent _)
        {
            if (isDead) return;
            isDead = true;
            respawnTimer = 3f;
            if (drivenVehicle != null) ExitVehicle();
            bus.Publish(new CrimeCommittedEvent { Type = "death", Position = transform.position, Stars = 0 });
        }
    }
}
