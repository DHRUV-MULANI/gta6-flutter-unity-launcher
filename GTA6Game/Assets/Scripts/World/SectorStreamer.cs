using System.Collections.Generic;
using UnityEngine;

namespace GTA6.World
{
    /// <summary>Activates only nearby city sectors, mirroring SectorManager.</summary>
    public sealed class SectorStreamer
    {
        private readonly List<GameObject> sectors;
        private readonly Transform spawn;

        public SectorStreamer(List<GameObject> sectors, Transform spawn)
        {
            this.sectors = sectors ?? new List<GameObject>();
            this.spawn = spawn;
        }

        public void Update(Vector3 focus)
        {
            if (sectors.Count == 0) return;
            for (int i = 0; i < sectors.Count; i++)
            {
                GameObject sector = sectors[i];
                if (sector == null) continue;
                float distance = Vector3.Distance(sector.transform.position, focus);
                bool active = distance < 120f;
                if (sector.activeSelf != active) sector.SetActive(active);
            }
        }

        public Vector3 SpawnPoint => spawn != null ? spawn.position : Vector3.zero;
    }
}
