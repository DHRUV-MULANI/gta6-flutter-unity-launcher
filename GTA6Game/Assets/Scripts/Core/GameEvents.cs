using UnityEngine;

namespace GTA6.Core
{
    /// <summary>Events used by the reconstructed systems.</summary>

    public struct PedKilledEvent { public Vector3 Position; public int Reward; public bool MissionTarget; }
    public struct CrimeCommittedEvent { public string Type; public Vector3 Position; public int Stars; }
    public struct VehicleEnteredEvent { public int VehicleId; public string Name; }
    public struct MissionProgressEvent { public string MissionId; public int Current; public int Total; }
    public struct MissionStartedEvent { public string MissionId; public string Title; }
    public struct MissionFailedEvent { public string MissionId; public string Reason; }
    public struct WeaponSwitchedEvent { public int WeaponId; public string Name; }
    public struct PlayerDiedEvent { public Vector3 Position; }
    public struct CheckpointReachedEvent { public Vector3 Position; public string Id; }
}
