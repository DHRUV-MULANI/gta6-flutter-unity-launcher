using UnityEngine;

using GTA6.Missions;
using GTA6.Police;
using GTA6.World;

namespace GTA6.Core
{
    /// <summary>Ticks the pure-C# systems that are not MonoBehaviours.</summary>
    public sealed class GameLoop : MonoBehaviour
    {
        private void Update()
        {
            var player = GameServices.Get<GTA6.Player.PlayerState>();
            var missions = GameServices.Get<MissionSystem>();
            var wanted = GameServices.Get<WantedSystem>();
            var sectors = GameServices.Get<SectorStreamer>();

            missions.Update(Time.deltaTime);
            wanted.Update(Time.deltaTime, player.Position);
            sectors.Update(player.Position);
        }
    }
}
