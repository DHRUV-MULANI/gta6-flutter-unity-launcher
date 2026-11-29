using System;
using System.Collections.Generic;
using UnityEngine;
using GTA6.Core;
using GTA6.Missions;
using GTA6.Police;
using GTA6.Player;
using GTA6.Weapons;
using GTA6.Vehicles;
using GTA6.World;

namespace GTA6.UI
{
    /// <summary>
    /// HUD rebuilt from the sprites recovered from the shipped game. The code
    /// is new, but the panels, bars, stars, minimap, weapon plate and control
    /// buttons use the original UI artwork.
    /// </summary>
    public sealed class GameHUD : MonoBehaviour
    {
        private Canvas canvas;
        private Font font;

        private UnityEngine.UI.Image hpFill;
        private UnityEngine.UI.Image armorFill;
        private UnityEngine.UI.Image staminaFill;
        private UnityEngine.UI.Text moneyText;
        private readonly UnityEngine.UI.Image[] stars = new UnityEngine.UI.Image[5];
        private UnityEngine.UI.Text missionTitle;
        private UnityEngine.UI.Text missionObjective;
        private UnityEngine.UI.Text weaponText;
        private UnityEngine.UI.Text speedText;
        private UnityEngine.UI.Text toastText;
        private RectTransform mapArrow;
        private RectTransform joystickKnob;
        private readonly List<RectTransform> mapBlips = new List<RectTransform>();

        private Action<MissionStartedEvent> missionStartedHandler;
        private Action<MissionCompletedEvent> missionCompletedHandler;
        private Action<MissionFailedEvent> missionFailedHandler;
        private Action<MissionProgressEvent> missionProgressHandler;
        private Action<WeaponSwitchedEvent> weaponSwitchedHandler;
        private Action<VehicleEnteredEvent> vehicleEnteredHandler;
        private Action<PoliceStarsChangeEvent> starsHandler;

        private string toast = string.Empty;
        private float toastTimer;

        private void Start()
        {
            missionStartedHandler = e => ShowToast("MISSION  " + e.Title);
            missionCompletedHandler = e => ShowToast("MISSION COMPLETE  +$" + e.Reward);
            missionFailedHandler = e => ShowToast("MISSION FAILED - " + e.Reason);
            missionProgressHandler = ShowMissionProgress;
            weaponSwitchedHandler = e => ShowToast(e.Name);
            vehicleEnteredHandler = e => ShowToast(e.Name);
            starsHandler = e => { if (e.Increase && e.Stars > 0) ShowToast("WANTED  " + e.Stars); };

            EventBus bus;
            if (GameServices.TryGet(out bus))
            {
                bus.Subscribe(missionStartedHandler);
                bus.Subscribe(missionCompletedHandler);
                bus.Subscribe(missionFailedHandler);
                bus.Subscribe(missionProgressHandler);
                bus.Subscribe(weaponSwitchedHandler);
                bus.Subscribe(vehicleEnteredHandler);
                bus.Subscribe(starsHandler);
            }
            BuildUi();
        }

        private void OnDestroy()
        {
            EventBus bus;
            if (!GameServices.TryGet(out bus)) return;
            bus.Unsubscribe(missionStartedHandler);
            bus.Unsubscribe(missionCompletedHandler);
            bus.Unsubscribe(missionFailedHandler);
            bus.Unsubscribe(missionProgressHandler);
            bus.Unsubscribe(weaponSwitchedHandler);
            bus.Unsubscribe(vehicleEnteredHandler);
            bus.Unsubscribe(starsHandler);
        }

        private void ShowMissionProgress(MissionProgressEvent e)
        {
            ShowToast(e.MissionId == "system" ? "GAME SAVED" : "TARGET DOWN  " + e.Current + "/" + e.Total);
        }

        private void ShowToast(string text)
        {
            toast = text;
            toastTimer = 2.5f;
        }

        private void BuildUi()
        {
            if (canvas != null) return;
            font = Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf");
            if (font == null)
            {
                try { font = Font.CreateDynamicFontFromOSFont(new[] { "Arial", "Liberation Sans", "Noto Sans" }, 32); }
                catch { font = null; }
            }

            GameObject canvasObject = new GameObject("RecoveredHUD", typeof(RectTransform), typeof(Canvas),
                typeof(UnityEngine.UI.CanvasScaler), typeof(UnityEngine.UI.GraphicRaycaster));
            canvasObject.transform.SetParent(transform, false);
            canvas = canvasObject.GetComponent<Canvas>();
            canvas.renderMode = RenderMode.ScreenSpaceOverlay;
            canvas.sortingOrder = 100;
            canvas.pixelPerfect = false;

            UnityEngine.UI.CanvasScaler scaler = canvasObject.GetComponent<UnityEngine.UI.CanvasScaler>();
            scaler.uiScaleMode = UnityEngine.UI.CanvasScaler.ScaleMode.ScaleWithScreenSize;
            scaler.referenceResolution = new Vector2(1920f, 1080f);
            scaler.matchWidthOrHeight = 0.5f;
            scaler.screenMatchMode = UnityEngine.UI.CanvasScaler.ScreenMatchMode.MatchWidthOrHeight;

            RectTransform root = canvasObject.GetComponent<RectTransform>();
            BuildVitals(root);
            BuildStars(root);
            BuildMission(root);
            BuildWeapon(root);
            BuildMinimap(root);
            BuildSpeed(root);
            BuildCrosshair(root);
            BuildToast(root);
            BuildControls(root);
        }

        private void BuildVitals(RectTransform root)
        {
            RectTransform panel = SpriteRect(root, "VitalsPanel", "main_panel", new Vector2(0f, 1f),
                new Vector2(0f, 1f), new Vector2(24f, -24f), new Vector2(390f, 172f),
                new Color(0.18f, 0.18f, 0.22f, 0.82f));

            SpriteRect(panel, "HealthIcon", "heal", new Vector2(0f, 1f), new Vector2(0f, 1f),
                new Vector2(14f, -14f), new Vector2(44f, 44f), Color.white);
            SpriteRect(panel, "ArmorIcon", "armor", new Vector2(0f, 1f), new Vector2(0f, 1f),
                new Vector2(14f, -58f), new Vector2(44f, 44f), Color.white);
            SpriteRect(panel, "StaminaIcon", "stamina", new Vector2(0f, 1f), new Vector2(0f, 1f),
                new Vector2(14f, -102f), new Vector2(44f, 44f), Color.white);

            hpFill = FillBar(panel, "HealthBar", "progress_bar_hp", new Vector2(70f, -24f), new Color(0.25f, 0.85f, 0.30f, 1f));
            armorFill = FillBar(panel, "ArmorBar", "progress_bar_hp", new Vector2(70f, -68f), new Color(0.28f, 0.60f, 1f, 1f));
            staminaFill = FillBar(panel, "StaminaBar", "progress_bar_hp", new Vector2(70f, -112f), new Color(1f, 0.82f, 0.18f, 1f));

            RectTransform moneyPlate = SpriteRect(root, "MoneyPlate", "money_back", new Vector2(0f, 1f),
                new Vector2(0f, 1f), new Vector2(24f, -210f), new Vector2(300f, 62f), new Color(1f, 1f, 1f, 0.92f));
            moneyText = Label(moneyPlate, "Money", "$500   LV 1", 30f, TextAnchor.MiddleCenter,
                new Color(1f, 0.90f, 0.35f, 1f), Vector2.zero, new Vector2(280f, 54f));
        }

        private void BuildStars(RectTransform root)
        {
            for (int i = 0; i < stars.Length; i++)
            {
                stars[i] = SpriteImage(root, "WantedStar" + i, "star-empty", new Vector2(1f, 1f),
                    new Vector2(1f, 1f), new Vector2(-24f - i * 46f, -28f), new Vector2(40f, 40f), Color.white);
            }
        }

        private void BuildMission(RectTransform root)
        {
            RectTransform panel = SpriteRect(root, "MissionPanel", "main_panel", new Vector2(0.5f, 1f),
                new Vector2(0.5f, 1f), new Vector2(0f, -24f), new Vector2(680f, 118f),
                new Color(0.10f, 0.12f, 0.18f, 0.78f));
            missionTitle = Label(panel, "MissionTitle", string.Empty, 30f, TextAnchor.MiddleCenter,
                new Color(1f, 0.84f, 0.25f, 1f), new Vector2(0f, 28f), new Vector2(640f, 40f));
            missionObjective = Label(panel, "MissionObjective", string.Empty, 24f, TextAnchor.MiddleCenter,
                Color.white, new Vector2(0f, -16f), new Vector2(640f, 50f));
        }

        private void BuildWeapon(RectTransform root)
        {
            RectTransform panel = SpriteRect(root, "WeaponPanel", "gun_panel", new Vector2(0f, 0f),
                new Vector2(0f, 0f), new Vector2(24f, 24f), new Vector2(340f, 114f), Color.white);
            SpriteRect(panel, "WeaponIcon", "P20PreviewImg", new Vector2(0f, 0.5f),
                new Vector2(0f, 0.5f), new Vector2(12f, 0f), new Vector2(84f, 84f), Color.white);
            weaponText = Label(panel, "WeaponAmmo", "PISTOL   30 / 180", 26f, TextAnchor.MiddleLeft,
                Color.white, new Vector2(104f, 0f), new Vector2(220f, 86f));
        }

        private void BuildMinimap(RectTransform root)
        {
            RectTransform map = SpriteRect(root, "Minimap", "circle", new Vector2(1f, 0f),
                new Vector2(1f, 0f), new Vector2(-24f, 164f), new Vector2(272f, 272f), Color.white);
            mapArrow = SpriteRect(map, "PlayerArrow", "arrow", new Vector2(0.5f, 0.5f),
                new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(36f, 36f), Color.white);
            for (int i = 0; i < 24; i++)
            {
                RectTransform blip = SpriteRect(map, "Blip" + i, "white_round", new Vector2(0.5f, 0.5f),
                    new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(20f, 20f), Color.white);
                blip.gameObject.SetActive(false);
                mapBlips.Add(blip);
            }
        }

        private void BuildSpeed(RectTransform root)
        {
            RectTransform plate = SpriteRect(root, "SpeedPlate", "indicator_car", new Vector2(1f, 0f),
                new Vector2(1f, 0f), new Vector2(-24f, 24f), new Vector2(220f, 124f), Color.white);
            speedText = Label(plate, "Speed", "0", 48f, TextAnchor.MiddleCenter,
                new Color(1f, 0.90f, 0.32f, 1f), Vector2.zero, new Vector2(210f, 110f));
            plate.gameObject.SetActive(false);
        }

        private void BuildCrosshair(RectTransform root)
        {
            UnityEngine.UI.Image crosshair = SpriteImage(root, "Crosshair", "aim_icon", new Vector2(0.5f, 0.5f),
                new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(26f, 26f), new Color(1f, 1f, 1f, 0.7f));
            crosshair.gameObject.SetActive(false);
        }

        private void BuildToast(RectTransform root)
        {
            RectTransform panel = Rect(root, "ToastPanel", new Vector2(0.5f, 0.78f), new Vector2(0.5f, 0.5f),
                Vector2.zero, new Vector2(840f, 58f));
            toastText = Label(panel, "Toast", string.Empty, 32f, TextAnchor.MiddleCenter,
                new Color(1f, 0.90f, 0.35f, 1f), Vector2.zero, new Vector2(840f, 58f));
        }

        private void BuildControls(RectTransform root)
        {
            RectTransform joy = ControlButton(root, "MoveControl", new Vector2(0.18f, 0.76f), 260f, "MOVE");
            joystickKnob = SpriteRect(joy, "JoystickKnob", "map_button_back", new Vector2(0.5f, 0.5f),
                new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(96f, 96f), new Color(1f, 1f, 1f, 0.55f));

            ControlButton(root, "FireControl", new Vector2(0.86f, 0.76f), 188f, "FIRE", "P20PreviewImg");
            ControlButton(root, "AimControl", new Vector2(0.86f, 0.56f), 132f, "AIM", "aim_icon");
            ControlButton(root, "JumpControl", new Vector2(0.68f, 0.88f), 136f, "JUMP", "main_button");
            ControlButton(root, "EnterControl", new Vector2(0.68f, 0.68f), 136f, "ENTER", "indicator_car");
            ControlButton(root, "WeaponControl", new Vector2(0.50f, 0.91f), 124f, "WEAPON", "P20PreviewImg");
            ControlButton(root, "WeaponPrevControl", new Vector2(0.42f, 0.91f), 90f, "PREV", "P20PreviewImg");
            ControlButton(root, "SprintControl", new Vector2(0.32f, 0.91f), 124f, "SPRINT", "indicator_car");
            ControlButton(root, "MissionControl", new Vector2(0.50f, 0.72f), 136f, "MISSION", "star_active");
            ControlButton(root, "ReloadControl", new Vector2(0.86f, 0.90f), 86f, "RELOAD", "round_back_for_ammo");
            ControlButton(root, "SaveControl", new Vector2(0.94f, 0.86f), 78f, "SAVE", "map_button_back");
            ControlButton(root, "PauseControl", new Vector2(0.94f, 0.64f), 78f, "PAUSE", "map_button_back");
        }

        private RectTransform ControlButton(RectTransform root, string name, Vector2 anchor, float size,
            string caption, string icon = null)
        {
            RectTransform button = SpriteRect(root, name, "map_button_back", anchor, new Vector2(0.5f, 0.5f),
                Vector2.zero, new Vector2(size, size), new Color(1f, 1f, 1f, 0.58f));
            if (!string.IsNullOrEmpty(icon))
            {
                SpriteRect(button, name + "Icon", icon, new Vector2(0.5f, 0.62f), new Vector2(0.5f, 0.5f),
                    Vector2.zero, new Vector2(size * 0.48f, size * 0.48f), Color.white);
            }
            Label(button, name + "Label", caption, 22f, TextAnchor.MiddleCenter,
                new Color(1f, 1f, 1f, 0.85f), new Vector2(0f, -size * 0.28f), new Vector2(size, 36f));
            return button;
        }

        private UnityEngine.UI.Image FillBar(RectTransform parent, string name, string sprite, Vector2 position, Color color)
        {
            SpriteRect(parent, name + "Back", "round_back_for_ammo", new Vector2(0f, 1f), new Vector2(0f, 1f),
                position, new Vector2(286f, 26f), new Color(0.05f, 0.05f, 0.07f, 0.85f));
            UnityEngine.UI.Image fill = SpriteImage(parent, name, sprite, new Vector2(0f, 1f), new Vector2(0f, 1f),
                position + new Vector2(4f, -4f), new Vector2(278f, 18f), color);
            fill.type = UnityEngine.UI.Image.Type.Filled;
            fill.fillMethod = UnityEngine.UI.Image.FillMethod.Horizontal;
            fill.fillOrigin = 0;
            fill.fillAmount = 1f;
            return fill;
        }

        private RectTransform SpriteRect(RectTransform parent, string name, string spriteName, Vector2 anchor,
            Vector2 pivot, Vector2 position, Vector2 size, Color color)
        {
            RectTransform rect = Rect(parent, name, anchor, pivot, position, size);
            SpriteImage(rect, name + "Image", spriteName, new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                Vector2.zero, size, color);
            return rect;
        }

        private UnityEngine.UI.Image SpriteImage(RectTransform parent, string name, string spriteName, Vector2 anchor,
            Vector2 pivot, Vector2 position, Vector2 size, Color color)
        {
            RectTransform rect = Rect(parent, name, anchor, pivot, position, size);
            UnityEngine.UI.Image image = rect.gameObject.AddComponent<UnityEngine.UI.Image>();
            image.sprite = RecoveredWorldLoader.GetSprite(spriteName);
            if (image.sprite == null)
            {
                // An Image with no sprite renders as a white block. Hide it so a
                // missing recovered sprite never floods the HUD.
                image.enabled = false;
                if (missingSprites.Add(spriteName))
                    Debug.LogWarning("Missing recovered HUD sprite: " + spriteName);
            }
            image.color = color;
            image.raycastTarget = false;
            image.preserveAspect = false;
            return image;
        }

        private UnityEngine.UI.Text Label(RectTransform parent, string name, string value, float size,
            TextAnchor alignment, Color color, Vector2 position, Vector2 rectSize)
        {
            RectTransform rect = Rect(parent, name, new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f),
                position, rectSize);
            UnityEngine.UI.Text text = rect.gameObject.AddComponent<UnityEngine.UI.Text>();
            text.font = font;
            text.text = value;
            text.fontSize = Mathf.RoundToInt(size);
            text.alignment = alignment;
            text.color = color;
            text.horizontalOverflow = HorizontalWrapMode.Wrap;
            text.verticalOverflow = VerticalWrapMode.Overflow;
            text.raycastTarget = false;
            return text;
        }

        private static readonly HashSet<string> missingSprites = new HashSet<string>();

        private static RectTransform Rect(RectTransform parent, string name, Vector2 anchor, Vector2 pivot,
            Vector2 position, Vector2 size)
        {
            GameObject go = new GameObject(name, typeof(RectTransform));
            RectTransform rect = go.GetComponent<RectTransform>();
            rect.SetParent(parent, false);
            rect.anchorMin = anchor;
            rect.anchorMax = anchor;
            rect.pivot = pivot;
            rect.anchoredPosition = position;
            rect.sizeDelta = size;
            rect.localScale = Vector3.one;
            return rect;
        }

        private void Update()
        {
            if (canvas == null) return;
            if (toastTimer > 0f) toastTimer -= Time.deltaTime;
            toastText.text = toastTimer > 0f ? toast : string.Empty;

            if (joystickKnob != null)
                joystickKnob.anchoredPosition = MobileControls.Move * 36f;

            PlayerState player;
            WantedSystem wanted;
            MissionSystem missions;
            WeaponSystem weapons;
            if (!GameServices.TryGet(out player) || !GameServices.TryGet(out wanted) ||
                !GameServices.TryGet(out missions) || !GameServices.TryGet(out weapons)) return;

            hpFill.fillAmount = Mathf.Clamp01(player.Health / Mathf.Max(1f, player.MaxHealth));
            armorFill.fillAmount = Mathf.Clamp01(player.Armor / Mathf.Max(1f, player.MaxArmor));
            staminaFill.fillAmount = Mathf.Clamp01(player.Stamina / Mathf.Max(1f, player.MaxStamina));
            moneyText.text = "$" + player.Money + "   LV " + player.Level;

            Sprite full = RecoveredWorldLoader.GetSprite("star-full", true);
            Sprite empty = RecoveredWorldLoader.GetSprite("star-empty", true);
            for (int i = 0; i < stars.Length; i++)
            {
                if (stars[i] == null) continue;
                stars[i].sprite = i < wanted.Stars ? full : empty;
                stars[i].color = i < wanted.Stars ? new Color(1f, 0.86f, 0.20f, 1f) : new Color(1f, 1f, 1f, 0.42f);
            }

            MissionDefinition mission = missions.Active;
            if (mission != null)
            {
                missionTitle.text = mission.Title.ToUpperInvariant();
                string objective = mission.Objective;
                if (missions.RequiredKills > 0) objective += "   (" + missions.Killed + "/" + missions.RequiredKills + ")";
                if (mission.TimeLimitSeconds > 0f)
                    objective += "   " + Mathf.CeilToInt(Mathf.Max(0f, mission.TimeLimitSeconds - missions.Elapsed)) + "s";
                missionObjective.text = objective;
            }
            else
            {
                missionTitle.text = string.Empty;
                missionObjective.text = string.Empty;
            }

            weaponText.text = weapons.Current.Name.ToUpperInvariant() + "   " + weapons.Ammo + " / " + weapons.ReserveAmmo;

            PlayerController controller = PlayerController.Instance;
            bool driving = controller != null && controller.IsDriving;
            speedText.transform.parent.gameObject.SetActive(driving);
            if (driving)
            {
                speedText.text = Mathf.RoundToInt(controller.DrivenVehicle.Speed * 3.6f).ToString();
            }

            UpdateMinimap(player, missions, driving);
        }

        private void UpdateMinimap(PlayerState player, MissionSystem missions, bool driving)
        {
            if (mapArrow == null) return;
            PlayerController controller = PlayerController.Instance;
            if (controller != null)
            {
                Vector3 forward = controller.transform.forward;
                float angle = Mathf.Atan2(forward.x, forward.z) * Mathf.Rad2Deg;
                mapArrow.localEulerAngles = new Vector3(0f, 0f, -angle);
            }

            if (Time.frameCount % 10 != 0) return;
            Vector3 origin = player.Position;
            int index = 0;
            if (missions.HasCheckpoint)
                index = SetBlip(index, missions.Checkpoint - origin, new Color(1f, 0.82f, 0.12f, 1f));
            foreach (PedestrianAI ped in UnityEngine.Object.FindObjectsByType<PedestrianAI>(FindObjectsSortMode.None))
            {
                if (ped == null || !ped.MissionTarget || index >= mapBlips.Count) continue;
                index = SetBlip(index, ped.transform.position - origin, new Color(1f, 0.28f, 0.24f, 1f));
            }
            foreach (PoliceOfficer cop in UnityEngine.Object.FindObjectsByType<PoliceOfficer>(FindObjectsSortMode.None))
            {
                if (cop == null || index >= mapBlips.Count) continue;
                index = SetBlip(index, cop.transform.position - origin, new Color(0.30f, 0.55f, 1f, 1f));
            }
            foreach (PolicePursuer car in UnityEngine.Object.FindObjectsByType<PolicePursuer>(FindObjectsSortMode.None))
            {
                if (car == null || index >= mapBlips.Count) continue;
                index = SetBlip(index, car.transform.position - origin, new Color(0.30f, 0.55f, 1f, 1f));
            }
            for (; index < mapBlips.Count; index++) mapBlips[index].gameObject.SetActive(false);
        }

        private int SetBlip(int index, Vector3 delta, Color color)
        {
            if (index >= mapBlips.Count) return index;
            RectTransform blip = mapBlips[index];
            float distance = new Vector2(delta.x, delta.z).magnitude;
            if (distance > 80f)
            {
                blip.gameObject.SetActive(false);
                return index;
            }
            blip.gameObject.SetActive(true);
            blip.anchoredPosition = new Vector2(delta.x / 80f, delta.z / 80f) * 112f;
            UnityEngine.UI.Image image = blip.GetComponent<UnityEngine.UI.Image>();
            if (image != null) image.color = color;
            return index + 1;
        }
    }
}
