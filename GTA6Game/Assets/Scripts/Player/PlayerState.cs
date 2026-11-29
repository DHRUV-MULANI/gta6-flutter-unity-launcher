using UnityEngine;
using GTA6.Core;

namespace GTA6.Player
{
    [System.Serializable]
    public class PlayerState
    {
        public float MaxHealth = 100f;
        public float Health = 100f;
        public float MaxArmor = 100f;
        public float Armor;
        public float MaxStamina = 100f;
        public float Stamina = 100f;
        public int Money = 500;
        public int Level = 1;
        public int Experience;
        public Vector3 Position;

        public void Restore(SaveData data)
        {
            if (data == null) return;
            Money = data.money;
            Position = new Vector3(data.playerX, data.playerY, data.playerZ);
            Level = Mathf.Max(1, data.version);
        }

        public void ApplyDamage(float amount, string source, EventBus bus)
        {
            if (amount <= 0f || Health <= 0f) return;
            float remaining = amount;
            if (Armor > 0f)
            {
                float absorbed = Mathf.Min(Armor, remaining);
                Armor -= absorbed;
                remaining -= absorbed;
            }
            Health = Mathf.Max(0f, Health - remaining);
            bus.Publish(new PlayerDamageEvent { Amount = amount, Source = source });
            if (Health <= 0f) bus.Publish(new PlayerDiedEvent { Position = Position });
        }

        public void Heal(float amount) => Health = Mathf.Min(MaxHealth, Health + amount);
        public void AddArmor(float amount) => Armor = Mathf.Min(MaxArmor, Armor + amount);
        public void AddMoney(int amount)
        {
            Money += amount;
            Experience += Mathf.Abs(amount) / 10;
            while (Experience >= Level * 200) { Experience -= Level * 200; Level++; Health = MaxHealth; }
        }

        public void Respawn(Vector3 spawn)
        {
            Health = MaxHealth;
            Armor = 0f;
            Stamina = MaxStamina;
            Position = spawn;
        }
    }
}
