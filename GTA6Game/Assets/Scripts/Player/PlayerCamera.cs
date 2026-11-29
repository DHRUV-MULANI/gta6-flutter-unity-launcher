using UnityEngine;
using GTA6.UI;

namespace GTA6.Player
{
    /// <summary>
    /// Third-person orbit camera with mouse/touch look, smoothing, obstacle
    /// avoidance and an over-the-shoulder aim mode. Follows the player on foot
    /// or the active vehicle when driving.
    /// </summary>
    public sealed class PlayerCamera : MonoBehaviour
    {
        public Transform Target;
        public float Distance = 6.5f;
        public float AimDistance = 3.2f;
        public float Height = 1.6f;
        public float Sensitivity = 1f;
        public float MinPitch = -25f;
        public float MaxPitch = 70f;
        public LayerMask ObstacleMask = ~0;

        private float yaw = 0f;
        private float pitch = 12f;
        private float currentDistance;
        private Camera cam;

        public float Yaw => yaw;
        public Vector3 FlatForward => new Vector3(Mathf.Sin(yaw * Mathf.Deg2Rad), 0f, Mathf.Cos(yaw * Mathf.Deg2Rad));
        public Vector3 FlatRight => new Vector3(FlatForward.z, 0f, -FlatForward.x);

        private void Awake()
        {
            cam = GetComponent<Camera>();
            currentDistance = Distance;
        }

        private void LateUpdate()
        {
            if (Target == null) return;

            yaw += MobileControls.Look.x * Sensitivity;
            pitch = Mathf.Clamp(pitch - MobileControls.Look.y * Sensitivity, MinPitch, MaxPitch);

            float targetDistance = MobileControls.AimHeld ? AimDistance : Distance;
            currentDistance = Mathf.Lerp(currentDistance, targetDistance, Time.deltaTime * 8f);
            cam.fieldOfView = Mathf.Lerp(cam.fieldOfView, MobileControls.AimHeld ? 48f : 65f, Time.deltaTime * 8f);

            Vector3 focus = Target.position + Vector3.up * Height;
            Quaternion rotation = Quaternion.Euler(pitch, yaw, 0f);
            Vector3 offset = rotation * new Vector3(0f, 0f, -currentDistance);

            // Keep the camera out of walls/buildings.
            RaycastHit hit;
            if (Physics.Linecast(focus, focus + offset, out hit, ObstacleMask))
            {
                offset = offset.normalized * Mathf.Max(1f, hit.distance - 0.35f);
            }

            Vector3 desired = focus + offset;
            transform.position = Vector3.Lerp(transform.position, desired, Time.deltaTime * 14f);
            transform.rotation = Quaternion.LookRotation(focus - transform.position, Vector3.up);
        }

        public void SnapBehind(Vector3 forward)
        {
            yaw = Mathf.Atan2(forward.x, forward.z) * Mathf.Rad2Deg;
            pitch = 12f;
        }
    }
}
