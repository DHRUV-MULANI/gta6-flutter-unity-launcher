using System;
using System.Collections.Generic;
using UnityEngine;

namespace GTA6.UI
{
    /// <summary>
    /// Touch + keyboard input layer. Flutter captures touches on the embedded
    /// platform view and forwards normalised pointer events here; native Unity
    /// touches and keyboard/mouse remain fallbacks for editor and standalone
    /// builds. Gameplay scripts read the static properties, so this is the
    /// single input source.
    /// </summary>
    public sealed class MobileControls : MonoBehaviour
    {
        public static Vector2 Move;
        public static Vector2 Look;
        public static bool FireHeld;
        public static bool AimHeld;
        public static bool SprintHeld;
        public static bool JumpDown;
        public static bool EnterDown;
        public static bool WeaponNextDown;
        public static bool WeaponPrevDown;
        public static bool ReloadDown;
        public static bool SaveDown;
        public static bool PauseDown;
        public static bool MissionDown;

        // Optional overrides used by the marker-file smoke test. Normal input
        // is untouched unless DebugOverride is explicitly enabled.
        public static bool DebugOverride;
        public static Vector2 DebugMove;
        public static bool DebugFireHeld;
        public static bool DebugAimHeld;
        public static bool DebugSprintHeld;
        public static bool DebugJumpDown;
        public static bool DebugEnterDown;
        public static bool DebugWeaponNextDown;
        public static bool DebugWeaponPrevDown;
        public static bool DebugReloadDown;
        public static bool DebugSaveDown;
        public static bool DebugPauseDown;
        public static bool DebugMissionDown;

        private static bool jumpLatch, enterLatch, weaponNextLatch, weaponPrevLatch,
            reloadLatch, saveLatch, pauseLatch, missionLatch;

        private int joyTouch = -1;
        private Vector2 joyOrigin;
        private int lookTouch = -1;
        private Vector2 lookPrev;
        private bool fireTouch, aimTouch, sprintTouch;

        private enum Role
        {
            None,
            Move,
            Look,
            Fire,
            Aim,
            Sprint,
            Button,
        }

        private sealed class Pointer
        {
            public Role Role;
            public Vector2 Origin;
            public Vector2 Position;
            public Vector2 Previous;
        }

        [Serializable]
        private sealed class PointerEventData
        {
            public int id;
            public string phase;
            public float x;
            public float y;
        }

        private static readonly Dictionary<int, Pointer> Forwarded = new Dictionary<int, Pointer>();
        private static Vector2 pendingLook;
        private static bool warnedAboutPointer;

        private static Vector2 JoyCenter => new Vector2(Screen.width * 0.18f, Screen.height * 0.76f);
        private static float JoyRadius => Mathf.Max(60f, Screen.width * 0.10f);
        private static Vector2 FireCenter => new Vector2(Screen.width * 0.86f, Screen.height * 0.76f);
        private static float FireRadius => Mathf.Max(48f, Screen.width * 0.075f);
        private static Vector2 AimCenter => new Vector2(Screen.width * 0.86f, Screen.height * 0.56f);
        private static float AimRadius => Mathf.Max(36f, Screen.width * 0.055f);
        private static Vector2 JumpCenter => new Vector2(Screen.width * 0.68f, Screen.height * 0.88f);
        private static float JumpRadius => Mathf.Max(34f, Screen.width * 0.052f);
        private static Vector2 EnterCenter => new Vector2(Screen.width * 0.68f, Screen.height * 0.68f);
        private static float EnterRadius => Mathf.Max(34f, Screen.width * 0.052f);
        private static Vector2 WeaponCenter => new Vector2(Screen.width * 0.50f, Screen.height * 0.91f);
        private static float WeaponRadius => Mathf.Max(30f, Screen.width * 0.045f);
        private static Vector2 WeaponPrevCenter => new Vector2(Screen.width * 0.42f, Screen.height * 0.91f);
        private static float WeaponPrevRadius => Mathf.Max(28f, Screen.width * 0.042f);
        private static Vector2 SprintCenter => new Vector2(Screen.width * 0.32f, Screen.height * 0.91f);
        private static float SprintRadius => Mathf.Max(30f, Screen.width * 0.045f);
        private static Vector2 MissionCenter => new Vector2(Screen.width * 0.50f, Screen.height * 0.72f);
        private static float MissionRadius => Mathf.Max(34f, Screen.width * 0.052f);
        private static Vector2 ReloadCenter => new Vector2(Screen.width * 0.86f, Screen.height * 0.90f);
        private static float ReloadRadius => Mathf.Max(30f, Screen.width * 0.040f);
        private static Vector2 SaveCenter => new Vector2(Screen.width * 0.94f, Screen.height * 0.86f);
        private static float SaveRadius => Mathf.Max(28f, Screen.width * 0.038f);
        private static Vector2 PauseCenter => new Vector2(Screen.width * 0.94f, Screen.height * 0.64f);
        private static float PauseRadius => Mathf.Max(26f, Screen.width * 0.035f);

        /// <summary>Called by Gta6FlutterBridge.SetTouch with JSON pointer data.</summary>
        public static void HandlePointer(string payload)
        {
            if (string.IsNullOrEmpty(payload)) return;
            PointerEventData data;
            try
            {
                data = JsonUtility.FromJson<PointerEventData>(payload);
            }
            catch (Exception)
            {
                data = null;
            }

            if (data == null || string.IsNullOrEmpty(data.phase))
            {
                if (!warnedAboutPointer)
                {
                    warnedAboutPointer = true;
                    Debug.LogWarning("GTA6: invalid pointer payload from Flutter.");
                }
                return;
            }

            string phase = data.phase.ToLowerInvariant();
            Vector2 point = new Vector2(
                data.x * Mathf.Max(1f, Screen.width),
                data.y * Mathf.Max(1f, Screen.height));

            if (phase == "up" || phase == "cancel")
            {
                Forwarded.Remove(data.id);
                return;
            }

            if (phase == "down")
            {
                Pointer pointer = new Pointer
                {
                    Role = RoleFor(point, out bool latchButton),
                    Origin = point,
                    Position = point,
                    Previous = point,
                };
                Forwarded[data.id] = pointer;
                return;
            }

            if (phase != "move") return;
            Pointer active;
            if (!Forwarded.TryGetValue(data.id, out active)) return;
            active.Position = point;
            if (active.Role == Role.Look)
            {
                pendingLook += (point - active.Previous) * 0.16f;
                active.Previous = point;
            }
        }

        private static Role RoleFor(Vector2 point, out bool latchButton)
        {
            latchButton = false;
            if (Vector2.Distance(point, JoyCenter) < JoyRadius * 1.35f) return Role.Move;
            if (Vector2.Distance(point, FireCenter) < FireRadius) return Role.Fire;
            if (Vector2.Distance(point, AimCenter) < AimRadius) return Role.Aim;
            if (Vector2.Distance(point, SprintCenter) < SprintRadius) return Role.Sprint;

            if (Vector2.Distance(point, JumpCenter) < JumpRadius)
            {
                jumpLatch = true;
                latchButton = true;
                return Role.Button;
            }
            if (Vector2.Distance(point, EnterCenter) < EnterRadius)
            {
                enterLatch = true;
                latchButton = true;
                return Role.Button;
            }
            if (Vector2.Distance(point, WeaponCenter) < WeaponRadius)
            {
                weaponNextLatch = true;
                latchButton = true;
                return Role.Button;
            }
            if (Vector2.Distance(point, WeaponPrevCenter) < WeaponPrevRadius)
            {
                weaponPrevLatch = true;
                latchButton = true;
                return Role.Button;
            }
            if (Vector2.Distance(point, MissionCenter) < MissionRadius)
            {
                missionLatch = true;
                latchButton = true;
                return Role.Button;
            }
            if (Vector2.Distance(point, ReloadCenter) < ReloadRadius)
            {
                reloadLatch = true;
                latchButton = true;
                return Role.Button;
            }
            if (Vector2.Distance(point, SaveCenter) < SaveRadius)
            {
                saveLatch = true;
                latchButton = true;
                return Role.Button;
            }
            if (Vector2.Distance(point, PauseCenter) < PauseRadius)
            {
                pauseLatch = true;
                latchButton = true;
                return Role.Button;
            }

            // Anything else on the right side becomes camera look.
            return point.x > Screen.width * 0.35f ? Role.Look : Role.None;
        }

        private void Update()
        {
            Move = Vector2.zero;
            Look = Vector2.zero;
            JumpDown = EnterDown = WeaponNextDown = WeaponPrevDown = false;
            ReloadDown = SaveDown = PauseDown = MissionDown = false;

            if (DebugOverride)
            {
                Move = DebugMove;
                FireHeld = DebugFireHeld;
                AimHeld = DebugAimHeld;
                SprintHeld = DebugSprintHeld;
                JumpDown = DebugJumpDown;
                EnterDown = DebugEnterDown;
                WeaponNextDown = DebugWeaponNextDown;
                WeaponPrevDown = DebugWeaponPrevDown;
                ReloadDown = DebugReloadDown;
                SaveDown = DebugSaveDown;
                PauseDown = DebugPauseDown;
                MissionDown = DebugMissionDown;
                DebugJumpDown = DebugEnterDown = DebugWeaponNextDown = DebugWeaponPrevDown = false;
                DebugReloadDown = DebugSaveDown = DebugPauseDown = DebugMissionDown = false;
                pendingLook = Vector2.zero;
                return;
            }

            if (Forwarded.Count > 0)
            {
                ApplyForwarded();
            }
            else if (Input.touchCount > 0)
            {
                ReadTouches();
            }
            else
            {
                pendingLook = Vector2.zero;
                ReadKeyboardMouse();
            }
        }

        private static void ApplyForwarded()
        {
            FireHeld = AimHeld = SprintHeld = false;
            Look = pendingLook;
            pendingLook = Vector2.zero;

            foreach (Pointer pointer in Forwarded.Values)
            {
                switch (pointer.Role)
                {
                    case Role.Move:
                        Move = Vector2.ClampMagnitude((pointer.Position - pointer.Origin) / JoyRadius, 1f);
                        break;
                    case Role.Fire:
                        FireHeld = true;
                        break;
                    case Role.Aim:
                        AimHeld = true;
                        break;
                    case Role.Sprint:
                        SprintHeld = true;
                        break;
                }
            }

            JumpDown = Consume(ref jumpLatch);
            EnterDown = Consume(ref enterLatch);
            WeaponNextDown = Consume(ref weaponNextLatch);
            WeaponPrevDown = Consume(ref weaponPrevLatch);
            ReloadDown = Consume(ref reloadLatch);
            SaveDown = Consume(ref saveLatch);
            PauseDown = Consume(ref pauseLatch);
            MissionDown = Consume(ref missionLatch);
        }

        private void ReadTouches()
        {
            foreach (Touch touch in Input.touches)
            {
                Vector2 p = touch.position;
                bool consumed = false;

                if (touch.fingerId == joyTouch)
                {
                    if (touch.phase == TouchPhase.Ended || touch.phase == TouchPhase.Canceled) joyTouch = -1;
                    else { Move = Vector2.ClampMagnitude((p - joyOrigin) / JoyRadius, 1f); consumed = true; }
                }
                if (!consumed && touch.phase == TouchPhase.Began && joyTouch < 0 &&
                    Vector2.Distance(p, JoyCenter) < JoyRadius * 1.35f)
                {
                    joyTouch = touch.fingerId;
                    joyOrigin = p;
                    consumed = true;
                }

                if (touch.fingerId == lookTouch)
                {
                    if (touch.phase == TouchPhase.Ended || touch.phase == TouchPhase.Canceled) lookTouch = -1;
                    else { Look += (p - lookPrev) * 0.16f; lookPrev = p; consumed = true; }
                }

                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, FireCenter) < FireRadius) { fireTouch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, AimCenter) < AimRadius) { aimTouch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, JumpCenter) < JumpRadius) { jumpLatch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, EnterCenter) < EnterRadius) { enterLatch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, WeaponCenter) < WeaponRadius) { weaponNextLatch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, WeaponPrevCenter) < WeaponPrevRadius) { weaponPrevLatch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, SprintCenter) < SprintRadius) { sprintTouch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, MissionCenter) < MissionRadius) { missionLatch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, ReloadCenter) < ReloadRadius) { reloadLatch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, SaveCenter) < SaveRadius) { saveLatch = true; consumed = true; }
                if (!consumed && touch.phase == TouchPhase.Began &&
                    Vector2.Distance(p, PauseCenter) < PauseRadius) { pauseLatch = true; consumed = true; }

                // Anything else on the right side becomes camera look.
                if (!consumed && p.x > Screen.width * 0.35f && touch.phase == TouchPhase.Began)
                {
                    lookTouch = touch.fingerId;
                    lookPrev = p;
                }
                else if (!consumed && p.x > Screen.width * 0.35f &&
                         (touch.phase == TouchPhase.Moved || touch.phase == TouchPhase.Stationary))
                {
                    Look += touch.deltaPosition * 0.16f;
                }
            }

            FireHeld = fireTouch;
            AimHeld = aimTouch;
            SprintHeld = sprintTouch;
            JumpDown = Consume(ref jumpLatch);
            EnterDown = Consume(ref enterLatch);
            WeaponNextDown = Consume(ref weaponNextLatch);
            WeaponPrevDown = Consume(ref weaponPrevLatch);
            ReloadDown = Consume(ref reloadLatch);
            SaveDown = Consume(ref saveLatch);
            PauseDown = Consume(ref pauseLatch);
            MissionDown = Consume(ref missionLatch);

            // release latches when no finger remains on a button
            bool anyFire = false, anyAim = false, anySprint = false;
            foreach (Touch t in Input.touches)
            {
                if (Vector2.Distance(t.position, FireCenter) < FireRadius * 1.5f) anyFire = true;
                if (Vector2.Distance(t.position, AimCenter) < AimRadius * 1.5f) anyAim = true;
                if (Vector2.Distance(t.position, SprintCenter) < SprintRadius * 1.5f) anySprint = true;
            }
            if (!anyFire) fireTouch = false;
            if (!anyAim) aimTouch = false;
            if (!anySprint) sprintTouch = false;
        }

        private void ReadKeyboardMouse()
        {
            Move = new Vector2(Input.GetAxis("Horizontal"), Input.GetAxis("Vertical"));
            Look = new Vector2(Input.GetAxis("Mouse X") * 3f, Input.GetAxis("Mouse Y") * 3f);
            FireHeld = Input.GetMouseButton(0);
            AimHeld = Input.GetMouseButton(1);
            SprintHeld = Input.GetKey(KeyCode.LeftShift);
            JumpDown = Input.GetKeyDown(KeyCode.Space);
            EnterDown = Input.GetKeyDown(KeyCode.E);
            WeaponNextDown = Input.GetKeyDown(KeyCode.Q);
            WeaponPrevDown = Input.GetKeyDown(KeyCode.R);
            ReloadDown = Input.GetKeyDown(KeyCode.F);
            SaveDown = Input.GetKeyDown(KeyCode.F5);
            PauseDown = Input.GetKeyDown(KeyCode.Escape);
            MissionDown = Input.GetKeyDown(KeyCode.M);
        }

        private static bool Consume(ref bool latch)
        {
            bool value = latch;
            latch = false;
            return value;
        }

        // The original-style touch controls are drawn by GameHUD with the
        // recovered sprite artwork; input hit zones stay here.
    }
}
