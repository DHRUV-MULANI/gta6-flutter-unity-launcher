using System;
using System.Collections.Generic;

namespace GTA6.Core
{
    /// <summary>Minimal dependency container; replaces Naxeex.Injectro in the original.</summary>
    public static class GameServices
    {
        private static readonly Dictionary<Type, object> Services = new Dictionary<Type, object>();

        public static void Register<T>(T instance)
        {
            Services[typeof(T)] = instance;
        }

        public static T Get<T>()
        {
            object value;
            if (!Services.TryGetValue(typeof(T), out value))
                throw new InvalidOperationException("Service not registered: " + typeof(T).Name);
            return (T)value;
        }

        public static bool TryGet<T>(out T value)
        {
            object raw;
            if (Services.TryGetValue(typeof(T), out raw))
            {
                value = (T)raw;
                return true;
            }
            value = default(T);
            return false;
        }

        public static void Clear()
        {
            Services.Clear();
        }
    }

    /// <summary>Event bus matching the original *Event / *Parameters architecture.</summary>
    public sealed class EventBus
    {
        private readonly Dictionary<Type, List<Delegate>> handlers = new Dictionary<Type, List<Delegate>>();

        public void Subscribe<T>(Action<T> handler)
        {
            List<Delegate> list;
            if (!handlers.TryGetValue(typeof(T), out list))
            {
                list = new List<Delegate>();
                handlers[typeof(T)] = list;
            }
            list.Add(handler);
        }

        public void Unsubscribe<T>(Action<T> handler)
        {
            List<Delegate> list;
            if (handlers.TryGetValue(typeof(T), out list)) list.Remove(handler);
        }

        public void Publish<T>(T payload)
        {
            List<Delegate> list;
            if (!handlers.TryGetValue(typeof(T), out list)) return;
            var snapshot = list.ToArray();
            foreach (var handler in snapshot) ((Action<T>)handler)(payload);
        }
    }

    public struct PlayerDamageEvent
    {
        public float Amount;
        public string Source;
    }

    public struct PoliceStarsChangeEvent
    {
        public int Stars;
        public bool Increase;
    }

    public struct MissionCompletedEvent
    {
        public string MissionId;
        public int Reward;
    }
}
