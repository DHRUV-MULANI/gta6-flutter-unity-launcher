using UnityEngine;
using GTA6.Player;

namespace GTA6.Core
{
    /// <summary>
    /// Hit bridge for raycasts and explosions. Player damage goes through the
    /// PlayerState armor model; AI entities set OnKilled to handle their death.
    /// </summary>
    public sealed class Damageable : MonoBehaviour
    {
        public PlayerState State;
        public float Health = 100f;
        public bool Dead;
        public System.Action<float, string> OnKilled;

        public void Apply(float amount, string source)
        {
            if (Dead || amount <= 0f) return;

            if (State != null)
            {
                State.ApplyDamage(amount, source, GameServices.Get<EventBus>());
                return;
            }

            Health -= amount;
            if (Health > 0f) return;
            Dead = true;
            if (OnKilled != null) OnKilled(amount, source);
        }
    }
}
