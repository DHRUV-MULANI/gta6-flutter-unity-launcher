using UnityEngine;

namespace GTA6.World
{
    /// <summary>
    /// The original city is no longer generated from primitives. The shipped
    /// level data is rebuilt by RecoveredWorldLoader and this class exposes the
    /// road anchors that traffic, pedestrians and police use for navigation.
    /// </summary>
    public sealed class CityWorld : MonoBehaviour
    {
        public const float RoadSpacing = 30f;
        public const float RoadWidth = 10f;
        public const float CityRadius = 620f;

        private static CityWorld instance;
        private static RecoveredWorldLoader loader;

        public static CityWorld Instance
        {
            get
            {
                if (instance == null) instance = FindFirstObjectByType<CityWorld>();
                return instance;
            }
        }

        private void Awake()
        {
            instance = this;
            loader = RecoveredWorldLoader.Instance;
        }

        private void Update()
        {
            if (loader == null) loader = RecoveredWorldLoader.Instance;
        }

        /// <summary>A road anchor near [origin], taken from the original level geometry.</summary>
        public static Vector3 RandomRoadPoint(Vector3 origin)
        {
            if (loader == null) loader = RecoveredWorldLoader.Instance;
            if (loader != null && loader.Roads.Count > 0) return RecoveredWorldLoader.RandomRoadPoint(origin);

            float snapX = Mathf.Round(origin.x / RoadSpacing) * RoadSpacing;
            float snapZ = Mathf.Round(origin.z / RoadSpacing) * RoadSpacing;
            if (Random.value > 0.5f)
                return new Vector3(Mathf.Clamp(snapX + Random.Range(-2f, 2f), -CityRadius, CityRadius), 1f,
                    Mathf.Clamp(origin.z + Random.Range(-45f, 45f), -CityRadius, CityRadius));
            return new Vector3(Mathf.Clamp(origin.x + Random.Range(-45f, 45f), -CityRadius, CityRadius), 1f,
                Mathf.Clamp(snapZ + Random.Range(-2f, 2f), -CityRadius, CityRadius));
        }

        /// <summary>Driving direction along the recovered road nearest to [point].</summary>
        public static Vector3 RoadDirection(Vector3 point)
        {
            if (loader == null) loader = RecoveredWorldLoader.Instance;
            if (loader != null && loader.Roads.Count > 1) return RecoveredWorldLoader.RoadDirection(point);
            float dx = Mathf.Abs(point.x - Mathf.Round(point.x / RoadSpacing) * RoadSpacing);
            float dz = Mathf.Abs(point.z - Mathf.Round(point.z / RoadSpacing) * RoadSpacing);
            return dx < dz ? Vector3.forward : Vector3.right;
        }

        public static Vector3 StreetSpawn()
        {
            if (loader == null) loader = RecoveredWorldLoader.Instance;
            if (loader != null && loader.Roads.Count > 0) return RecoveredWorldLoader.NearestRoadPoint(Vector3.zero);
            return new Vector3(0f, 1f, 0f);
        }
    }
}
