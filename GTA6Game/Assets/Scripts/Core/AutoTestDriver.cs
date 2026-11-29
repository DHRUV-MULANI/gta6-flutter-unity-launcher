using System.Collections;
using System.IO;
using UnityEngine;

using GTA6.Core;
using GTA6.Player;
using GTA6.UI;
using GTA6.Vehicles;

namespace GTA6.Core
{
    /// <summary>
    /// Optional smoke-test driver. It is enabled only when a marker file is
    /// present in the app's external files directory, so normal launches are
    /// untouched. It exercises movement, weapons, missions, vehicles and saves
    /// and writes the results to logcat for automated verification.
    /// </summary>
    public sealed class AutoTestDriver : MonoBehaviour
    {
        private PlayerController player;

        private void Start()
        {
            string marker = Path.Combine(Application.persistentDataPath, "gta6_auto_test.txt");
            if (!File.Exists(marker))
            {
                Destroy(this);
                return;
            }

            player = FindFirstObjectByType<PlayerController>();
            StartCoroutine(Run());
        }

        private IEnumerator Run()
        {
            Debug.Log("AUTOTEST begin");
            yield return new WaitForSeconds(1f);

            Vector3 start = player != null ? player.transform.position : Vector3.zero;
            Debug.Log("AUTOTEST start_pos=" + start);

            MobileControls.DebugOverride = true;
            MobileControls.DebugMove = new Vector2(0f, 1f);
            MobileControls.DebugSprintHeld = true;
            yield return new WaitForSeconds(2f);
            MobileControls.DebugMove = Vector2.zero;
            MobileControls.DebugSprintHeld = false;

            Vector3 moved = player != null ? player.transform.position : Vector3.zero;
            Debug.Log("AUTOTEST move_delta=" + Vector3.Distance(start, moved));

            MobileControls.DebugFireHeld = true;
            yield return new WaitForSeconds(1f);
            MobileControls.DebugFireHeld = false;

            MobileControls.DebugMissionDown = true;
            yield return new WaitForSeconds(0.2f);
            MobileControls.DebugMissionDown = false;

            VehicleController nearest = VehicleController.FindNearest(start, 40f);
            if (nearest != null && player != null)
            {
                player.transform.position = nearest.transform.position + nearest.transform.right * 1.5f;
                yield return new WaitForSeconds(0.2f);
                MobileControls.DebugEnterDown = true;
                yield return new WaitForSeconds(0.2f);
                MobileControls.DebugEnterDown = false;
                yield return new WaitForSeconds(0.5f);
                Debug.Log("AUTOTEST driving=" + player.IsDriving);

                MobileControls.DebugMove = new Vector2(0f, 1f);
                yield return new WaitForSeconds(2f);
                MobileControls.DebugMove = Vector2.zero;
                Debug.Log("AUTOTEST vehicle_pos=" + nearest.transform.position);
            }
            else
            {
                Debug.Log("AUTOTEST vehicle=missing");
            }

            MobileControls.DebugSaveDown = true;
            yield return new WaitForSeconds(0.2f);
            MobileControls.DebugSaveDown = false;

            var wanted = GameServices.Get<Police.WantedSystem>();
            if (wanted != null)
            {
                wanted.AddStar();
                Debug.Log("AUTOTEST wanted_stars=" + wanted.Stars);
            }

            MobileControls.DebugOverride = false;
            Debug.Log("AUTOTEST end");
        }
    }
}
