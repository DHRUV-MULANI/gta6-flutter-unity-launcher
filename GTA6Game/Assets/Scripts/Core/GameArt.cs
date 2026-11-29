using System.Collections.Generic;
using UnityEngine;

namespace GTA6.Core
{
    /// <summary>
    /// Shared material/primitive helpers. Everything in the city is generated
    /// at runtime, so materials are cached by key instead of duplicating one per
    /// object. This keeps the reconstructed city cheap enough for a phone.
    /// </summary>
    public static class GameArt
    {
        private static readonly Dictionary<string, Material> Materials = new Dictionary<string, Material>();

        public static Material Mat(string key, Color color, float metallic = 0f, float smoothness = 0.25f,
            Color? emission = null, float emissionStrength = 1f)
        {
            if (Materials.TryGetValue(key, out Material existing) && existing != null) return existing;

            Shader shader = Shader.Find("Universal Render Pipeline/Lit");
            if (shader == null)
            {
                // IL2CPP strips shaders that no asset references. The export
                // step writes this material into Resources so the URP Lit shader
                // is always present in the shipped player.
                Material resource = Resources.Load<Material>("GTA6Lit");
                if (resource != null) shader = resource.shader;
            }
            if (shader == null) shader = Shader.Find("Standard");
            if (shader == null) shader = Shader.Find("Hidden/InternalErrorShader");
            if (shader == null) return null;
            var material = new Material(shader) { name = "MAT_" + key };
            material.color = color;
            if (material.HasProperty("_Metallic")) material.SetFloat("_Metallic", metallic);
            if (material.HasProperty("_Smoothness")) material.SetFloat("_Smoothness", smoothness);
            if (emission.HasValue && material.HasProperty("_EmissionColor"))
            {
                material.EnableKeyword("_EMISSION");
                material.SetColor("_EmissionColor", emission.Value * emissionStrength);
            }

            Materials[key] = material;
            return material;
        }

        public static GameObject Primitive(PrimitiveType type, string name, Transform parent,
            Vector3 position, Vector3 scale, Material material, bool collider = true)
        {
            GameObject go = GameObject.CreatePrimitive(type);
            go.name = name;
            go.transform.SetParent(parent, false);
            if (parent != null) go.transform.localPosition = position;
            else go.transform.position = position;
            go.transform.localScale = scale;
            var renderer = go.GetComponent<Renderer>();
            if (renderer != null) renderer.sharedMaterial = material;
            if (!collider)
            {
                var c = go.GetComponent<Collider>();
                if (c != null) Object.Destroy(c);
            }
            return go;
        }

        public static readonly Color Asphalt = new Color(0.055f, 0.06f, 0.075f);
        public static readonly Color Concrete = new Color(0.30f, 0.31f, 0.32f);
        public static readonly Color LanePaint = new Color(0.95f, 0.82f, 0.30f);
        public static readonly Color WindowWarm = new Color(1f, 0.78f, 0.42f);
        public static readonly Color WindowCool = new Color(0.45f, 0.78f, 1f);
        public static readonly Color NeonPink = new Color(1f, 0.20f, 0.55f);
        public static readonly Color NeonBlue = new Color(0.15f, 0.65f, 1f);
    }
}
