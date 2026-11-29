using System;
using System.Collections.Generic;
using UnityEngine;
using GTA6.Core;
using GTA6.Player;

namespace GTA6.World
{
    /// <summary>
    /// Rebuilds the shipped game's real Unity scene from the assets recovered
    /// from the APK. Materials, meshes, sprites and transforms come from the
    /// original serialized scene data; gameplay systems stay in their original
    /// class roles but run against this reconstructed world.
    /// </summary>
    public sealed class RecoveredWorldLoader : MonoBehaviour
    {
        public string SceneName = "level8";
        public bool BuildColliders = true;
        public bool BuildSprites = false;
        public bool BuildLights = true;

        // The shipped level8 scene contains ~9,500 objects. Keeping every
        // renderer and decorative collider alive is the main source of frame
        // drops on phones, so visuals are culled by distance in ~48 m cells and
        // only the ground keeps a physics collider.
        private const float CellSize = 48f;
        private const float DrawDistance = 165f;
        private const float CullInterval = 0.35f;

        private readonly Dictionary<Vector2Int, List<Renderer>> renderCells =
            new Dictionary<Vector2Int, List<Renderer>>();
        private Vector2Int lastFocusCell = new Vector2Int(int.MaxValue, int.MaxValue);
        private float cullTimer;

        private static RecoveredWorldLoader instance;
        private static ResourceIndex resourceIndex;
        private static readonly Dictionary<string, Mesh> MeshCache = new Dictionary<string, Mesh>();
        private static readonly Dictionary<string, UnityEngine.Material> MaterialCache = new Dictionary<string, UnityEngine.Material>();
        private static readonly Dictionary<string, Sprite> SpriteCache = new Dictionary<string, Sprite>();
        private static readonly Dictionary<string, AudioClip> AudioCache = new Dictionary<string, AudioClip>();
        private static readonly List<Vector3> RoadPoints = new List<Vector3>();

        public static RecoveredWorldLoader Instance
        {
            get
            {
                if (instance == null) instance = FindFirstObjectByType<RecoveredWorldLoader>();
                return instance;
            }
        }

        public int WorldObjectCount { get; private set; }
        public IReadOnlyList<Vector3> Roads => RoadPoints;

        private void Awake()
        {
            instance = this;
            Load();
        }

        public void Load()
        {
            TextAsset sceneAsset = Resources.Load<TextAsset>("Recovered/SceneData/" + SceneName);
            if (sceneAsset == null)
            {
                Debug.LogError("Recovered scene data not found: " + SceneName);
                return;
            }

            RecoveredSceneFile scene;
            try
            {
                scene = JsonUtility.FromJson<RecoveredSceneFile>(sceneAsset.text);
            }
            catch (Exception e)
            {
                Debug.LogError("Could not parse recovered scene " + SceneName + ": " + e.Message);
                return;
            }
            if (scene == null || scene.gameObjects == null)
            {
                Debug.LogError("Recovered scene " + SceneName + " has no game objects.");
                return;
            }

            RoadPoints.Clear();
            Dictionary<string, GameObject> objects = new Dictionary<string, GameObject>(scene.gameObjects.Count);
            foreach (RecoveredNode node in scene.gameObjects)
            {
                if (node == null || string.IsNullOrEmpty(node.id)) continue;
                GameObject go = new GameObject(string.IsNullOrEmpty(node.name) ? "Recovered" : node.name);
                objects[node.id] = go;
                go.transform.SetParent(transform, false);
                ApplyTransform(go.transform, node);
                go.SetActive(node.active);
            }

            foreach (RecoveredNode node in scene.gameObjects)
            {
                if (node == null || string.IsNullOrEmpty(node.id) || !objects.TryGetValue(node.id, out GameObject go)) continue;
                if (!string.IsNullOrEmpty(node.parentGameObject) && objects.TryGetValue(node.parentGameObject, out GameObject parent))
                    go.transform.SetParent(parent.transform, false);
            }

            foreach (RecoveredNode node in scene.gameObjects)
            {
                if (node == null || string.IsNullOrEmpty(node.id) || !objects.TryGetValue(node.id, out GameObject go)) continue;
                if (node.components != null)
                    foreach (RecoveredComponent component in node.components)
                        ApplyComponent(go, component);
                CollectRoadPoint(go, node);
            }

            WorldObjectCount = objects.Count;
            BuildCulling(objects.Values);
            Debug.Log("Recovered original scene loaded: " + SceneName + " (" + WorldObjectCount +
                      " objects, " + RoadPoints.Count + " road anchors)");
        }

        /// <summary>Buckets recovered renderers by world position so only the
        /// cells around the player are drawn. Colliders are intentionally left
        /// out: ground stays solid, while decorative physics is not needed by
        /// gameplay and was costing thousands of broad-phase checks per frame.
        /// </summary>
        private void BuildCulling(IEnumerable<GameObject> objects)
        {
            renderCells.Clear();
            foreach (GameObject go in objects)
            {
                if (go == null) continue;
                Renderer renderer = go.GetComponent<Renderer>();
                if (renderer == null) continue;
                Vector3 p = go.transform.position;
                Vector2Int cell = new Vector2Int(
                    Mathf.FloorToInt(p.x / CellSize), Mathf.FloorToInt(p.z / CellSize));
                if (!renderCells.TryGetValue(cell, out List<Renderer> list))
                {
                    list = new List<Renderer>();
                    renderCells.Add(cell, list);
                }
                list.Add(renderer);
            }
        }

        private static Vector2Int CellOf(Vector3 point) => new Vector2Int(
            Mathf.FloorToInt(point.x / CellSize), Mathf.FloorToInt(point.z / CellSize));

        private void Update()
        {
            if (renderCells.Count == 0) return;
            cullTimer -= Time.deltaTime;
            if (cullTimer > 0f) return;
            cullTimer = CullInterval;

            Transform focus = PlayerController.Instance != null
                ? PlayerController.Instance.transform
                : (Camera.main != null ? Camera.main.transform : null);
            if (focus == null) return;
            Vector2Int center = CellOf(focus.position);
            if (center == lastFocusCell) return;
            lastFocusCell = center;

            foreach (KeyValuePair<Vector2Int, List<Renderer>> pair in renderCells)
            {
                Vector2Int delta = pair.Key - center;
                bool visible = delta.x * delta.x + delta.y * delta.y <=
                               (DrawDistance / CellSize) * (DrawDistance / CellSize);
                List<Renderer> list = pair.Value;
                for (int i = 0; i < list.Count; i++)
                    if (list[i] != null && list[i].enabled != visible) list[i].enabled = visible;
            }
        }

        private static void ApplyTransform(Transform target, RecoveredNode node)
        {
            target.localPosition = ToVector3(node.position);
            target.localRotation = ToQuaternion(node.rotation);
            target.localScale = node.scale != null && node.scale.Length == 3
                ? new Vector3(node.scale[0], node.scale[1], node.scale[2]) : Vector3.one;
        }

        private void ApplyComponent(GameObject go, RecoveredComponent component)
        {
            if (component == null || string.IsNullOrEmpty(component.type)) return;
            switch (component.type)
            {
                case "MeshFilter":
                {
                    Mesh mesh = ResolveMesh(component.mesh, component.meshName);
                    if (mesh == null) return;
                    MeshFilter filter = go.GetComponent<MeshFilter>();
                    if (filter == null) filter = go.AddComponent<MeshFilter>();
                    filter.sharedMesh = mesh;

                    // The recovered scene serialises terrain as Chunk_* renderers
                    // without standalone colliders. Give the player a physical
                    // ground surface instead of letting the CharacterController
                    // fall through the city.
                    if (BuildColliders && IsGroundMesh(component.meshName, go.name) &&
                        go.GetComponent<MeshCollider>() == null)
                    {
                        MeshCollider collider = go.AddComponent<MeshCollider>();
                        collider.sharedMesh = mesh;
                    }
                    break;
                }
                case "MeshRenderer":
                case "SkinnedMeshRenderer":
                {
                    // The shipped scene encloses the camera in opaque sky-dome
                    // meshes. With imported materials they hide the whole city,
                    // so keep the geometry out of the reconstructed world.
                    if (IsSkyDome(go, component)) break;
                    MeshRenderer renderer = go.GetComponent<MeshRenderer>();
                    if (renderer == null) renderer = go.AddComponent<MeshRenderer>();
                    renderer.sharedMaterials = ResolveMaterials(component.materials);
                    // Per-object shadows over thousands of recovered meshes are
                    // too expensive on mobile; the grade and fog carry depth.
                    renderer.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
                    renderer.receiveShadows = false;
                    break;
                }
                case "BoxCollider":
                case "SphereCollider":
                case "CapsuleCollider":
                {
                    // Recovered decorative colliders are not used by gameplay:
                    // traffic, pedestrians and weapons create their own. Keeping
                    // ~6,000 of them was the largest physics cost in level8.
                    break;
                }
                case "SpriteRenderer":
                {
                    if (!BuildSprites) break;
                    Sprite sprite = ResolveSprite(component.sprite, component.spriteName);
                    if (sprite == null) break;
                    SpriteRenderer renderer = go.GetComponent<SpriteRenderer>();
                    if (renderer == null) renderer = go.AddComponent<SpriteRenderer>();
                    renderer.sprite = sprite;
                    if (component.color != null && component.color.Length >= 4)
                        renderer.color = new Color(component.color[0], component.color[1], component.color[2], component.color[3]);
                    break;
                }
                case "Light":
                {
                    if (!BuildLights) break;
                    Light existing = go.GetComponent<Light>();
                    if (existing != null) break;
                    Light light = go.AddComponent<Light>();
                    light.type = component.lightType == 2 ? LightType.Spot : LightType.Point;
                    light.range = 12f;
                    light.intensity = 1.2f;
                    break;
                }
            }
        }

        private static bool IsSkyDome(GameObject go, RecoveredComponent component)
        {
            string name = go != null ? go.name ?? string.Empty : string.Empty;
            string mesh = component != null ? component.meshName ?? string.Empty : string.Empty;
            if (string.Equals(name, "Space", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(name, "Clouds", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(name, "Atmosphere", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(name, "Stars", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(name, "Clear", StringComparison.OrdinalIgnoreCase)) return true;
            if (mesh.IndexOf("Sky_LOD", StringComparison.OrdinalIgnoreCase) >= 0 ||
                mesh.IndexOf("Clouds_LOD", StringComparison.OrdinalIgnoreCase) >= 0 ||
                mesh.IndexOf("Stars_LOD", StringComparison.OrdinalIgnoreCase) >= 0) return true;

            // The original sky dome is a 1710x parent with giant cloud billboard
            // children. Imported, they enclose the camera and hide the city.
            for (Transform parent = go != null ? go.transform.parent : null;
                 parent != null; parent = parent.parent)
            {
                string parentName = parent.name ?? string.Empty;
                if (parentName.IndexOf("Sky Dome", StringComparison.OrdinalIgnoreCase) >= 0 ||
                    parentName.IndexOf("Billboards", StringComparison.OrdinalIgnoreCase) >= 0) return true;
            }
            if (name.IndexOf("Cloud Billboard", StringComparison.OrdinalIgnoreCase) >= 0 ||
                name.IndexOf("Sky Dome", StringComparison.OrdinalIgnoreCase) >= 0 ||
                name.IndexOf("Billboard", StringComparison.OrdinalIgnoreCase) >= 0) return true;
            return mesh.IndexOf("Billboard_", StringComparison.OrdinalIgnoreCase) >= 0;
        }

        private static bool IsGroundMesh(string meshName, string objectName)
        {
            string mesh = meshName ?? string.Empty;
            string name = objectName ?? string.Empty;
            return mesh.StartsWith("Chunk_", StringComparison.OrdinalIgnoreCase) ||
                   name.StartsWith("Chunk_", StringComparison.OrdinalIgnoreCase) ||
                   mesh.IndexOf("Terrain", StringComparison.OrdinalIgnoreCase) >= 0 ||
                   mesh.IndexOf("Ground", StringComparison.OrdinalIgnoreCase) >= 0 ||
                   name.IndexOf("Terrain", StringComparison.OrdinalIgnoreCase) >= 0 ||
                   name.IndexOf("Ground", StringComparison.OrdinalIgnoreCase) >= 0;
        }

        private void CollectRoadPoint(GameObject go, RecoveredNode node)
        {
            bool road = false;
            if (!string.IsNullOrEmpty(go.name) &&
                (go.name.IndexOf("road", StringComparison.OrdinalIgnoreCase) >= 0 ||
                 go.name.StartsWith("Chunk_", StringComparison.OrdinalIgnoreCase))) road = true;
            if (!road && node.components != null)
            {
                foreach (RecoveredComponent component in node.components)
                {
                    if (component == null) continue;
                    string meshName = component.meshName ?? string.Empty;
                    if (meshName.IndexOf("Road", StringComparison.OrdinalIgnoreCase) >= 0 ||
                        meshName.IndexOf("Chunk_", StringComparison.OrdinalIgnoreCase) >= 0)
                    {
                        road = true;
                        break;
                    }
                }
            }
            if (!road) return;
            Vector3 p = go.transform.position;
            if (p.y < 0f || p.y > 30f) p.y = 0f;
            RoadPoints.Add(p);
        }

        private static Vector3 ToVector3(float[] values)
        {
            if (values == null || values.Length < 3) return Vector3.zero;
            return new Vector3(values[0], values[1], values[2]);
        }

        private static Quaternion ToQuaternion(float[] values)
        {
            if (values == null || values.Length < 4) return Quaternion.identity;
            return new Quaternion(values[0], values[1], values[2], values[3]);
        }

        private static void EnsureIndex()
        {
            if (resourceIndex != null) return;
            TextAsset asset = Resources.Load<TextAsset>("Recovered/runtime_index");
            if (asset == null)
            {
                Debug.LogError("Recovered runtime index is missing. Run GTA6 > Import Recovered Original Assets.");
                resourceIndex = new ResourceIndex();
                return;
            }
            resourceIndex = JsonUtility.FromJson<ResourceIndex>(asset.text) ?? new ResourceIndex();
        }

        private static Mesh ResolveMesh(string key, string fallbackName)
        {
            EnsureIndex();
            if (!string.IsNullOrEmpty(key) && MeshCache.TryGetValue(key, out Mesh cached)) return cached;
            RecoveredResourceEntry entry = Find(resourceIndex.meshes, key, fallbackName);
            if (entry == null) return null;
            if (MeshCache.TryGetValue(entry.key, out cached)) return cached;
            GameObject prefab = Resources.Load<GameObject>(entry.path);
            MeshFilter filter = prefab != null ? prefab.GetComponent<MeshFilter>() : null;
            Mesh mesh = filter != null ? filter.sharedMesh : null;
            if (mesh != null)
            {
                MeshCache[entry.key] = mesh;
                if (!string.IsNullOrEmpty(key)) MeshCache[key] = mesh;
            }
            return mesh;
        }

        private static UnityEngine.Material ResolveMaterial(string key)
        {
            EnsureIndex();
            if (string.IsNullOrEmpty(key)) return DefaultMaterial();
            if (MaterialCache.TryGetValue(key, out UnityEngine.Material cached)) return cached;
            RecoveredResourceEntry entry = Find(resourceIndex.materials, key, null);
            UnityEngine.Material material = entry == null ? null : Resources.Load<UnityEngine.Material>(entry.path);
            if (material == null) material = DefaultMaterial();
            MaterialCache[key] = material;
            return material;
        }

        private static UnityEngine.Material[] ResolveMaterials(List<string> keys)
        {
            if (keys == null || keys.Count == 0) return new[] { DefaultMaterial() };
            UnityEngine.Material[] result = new UnityEngine.Material[keys.Count];
            for (int i = 0; i < keys.Count; i++) result[i] = ResolveMaterial(keys[i]);
            return result;
        }

        private static Sprite ResolveSprite(string key, string fallbackName)
        {
            EnsureIndex();
            if (!string.IsNullOrEmpty(key) && SpriteCache.TryGetValue(key, out Sprite cached)) return cached;
            RecoveredResourceEntry entry = Find(resourceIndex.sprites, key, fallbackName);
            if (entry == null) return null;
            if (SpriteCache.TryGetValue(entry.key, out cached)) return cached;
            Sprite sprite = Resources.Load<Sprite>(entry.path);
            if (sprite != null)
            {
                SpriteCache[entry.key] = sprite;
                if (!string.IsNullOrEmpty(key)) SpriteCache[key] = sprite;
            }
            return sprite;
        }

        private static UnityEngine.Material defaultMaterial;
        private static UnityEngine.Material DefaultMaterial()
        {
            if (defaultMaterial == null) defaultMaterial = Resources.Load<UnityEngine.Material>("Recovered/GTA6RecoveredDefault");
            if (defaultMaterial == null) defaultMaterial = GameArt.Mat("recovered_fallback", Color.gray, 0f, 0.25f);
            return defaultMaterial;
        }

        private static RecoveredResourceEntry Find(List<RecoveredResourceEntry> entries, string key, string name)
        {
            if (entries == null) return null;
            if (!string.IsNullOrEmpty(key))
            {
                foreach (RecoveredResourceEntry entry in entries)
                    if (entry != null && string.Equals(entry.key, key, StringComparison.Ordinal)) return entry;
            }
            if (string.IsNullOrEmpty(name)) return null;

            RecoveredResourceEntry best = null;
            int bestScore = int.MaxValue;
            foreach (RecoveredResourceEntry entry in entries)
            {
                if (entry == null || string.IsNullOrEmpty(entry.name)) continue;
                if (!string.Equals(entry.name, name, StringComparison.OrdinalIgnoreCase) &&
                    entry.name.IndexOf(name, StringComparison.OrdinalIgnoreCase) < 0) continue;
                int score = string.Equals(entry.name, name, StringComparison.OrdinalIgnoreCase) ? 0 : 100;
                if (entry.name.IndexOf("LOD_0", StringComparison.OrdinalIgnoreCase) >= 0) score -= 20;
                score += entry.name.Length;
                if (score < bestScore) { bestScore = score; best = entry; }
            }
            return best;
        }

        public static Vector3 NearestRoadPoint(Vector3 origin)
        {
            if (RoadPoints.Count == 0) return new Vector3(origin.x, 1f, origin.z);
            Vector3 best = RoadPoints[0];
            float bestDistance = float.MaxValue;
            foreach (Vector3 point in RoadPoints)
            {
                float distance = (point - origin).sqrMagnitude;
                if (distance < bestDistance) { bestDistance = distance; best = point; }
            }
            return best;
        }

        public static Vector3 RandomRoadPoint(Vector3 origin)
        {
            if (RoadPoints.Count == 0) return new Vector3(origin.x, 1f, origin.z);
            Vector3 fallback = NearestRoadPoint(origin);
            for (int i = 0; i < 24; i++)
            {
                Vector3 candidate = RoadPoints[UnityEngine.Random.Range(0, RoadPoints.Count)];
                float distance = Vector3.Distance(candidate, origin);
                if (distance > 12f && distance < 170f) return candidate;
            }
            return fallback;
        }

        public static Vector3 RoadDirection(Vector3 point)
        {
            if (RoadPoints.Count < 2) return UnityEngine.Random.value > 0.5f ? Vector3.forward : Vector3.right;
            int first = -1, second = -1;
            float firstDistance = float.MaxValue, secondDistance = float.MaxValue;
            for (int i = 0; i < RoadPoints.Count; i++)
            {
                float distance = (RoadPoints[i] - point).sqrMagnitude;
                if (distance < firstDistance)
                {
                    second = first; secondDistance = firstDistance;
                    first = i; firstDistance = distance;
                }
                else if (distance < secondDistance)
                {
                    second = i; secondDistance = distance;
                }
            }
            if (first < 0 || second < 0) return Vector3.forward;
            Vector3 direction = RoadPoints[second] - RoadPoints[first];
            direction.y = 0f;
            if (direction.sqrMagnitude < 0.01f) return Vector3.forward;
            return direction.normalized;
        }

        public static Sprite GetSprite(string name, bool exact = false)
        {
            if (string.IsNullOrEmpty(name)) return null;
            EnsureIndex();
            RecoveredResourceEntry entry = exact ? FindExact(resourceIndex.sprites, name) : Find(resourceIndex.sprites, null, name);
            if (entry == null) return null;
            if (SpriteCache.TryGetValue(entry.key, out Sprite cached)) return cached;
            Sprite sprite = Resources.Load<Sprite>(entry.path);
            if (sprite != null) SpriteCache[entry.key] = sprite;
            return sprite;
        }

        public static GameObject SpawnModel(string name, Vector3 position, Quaternion rotation, Transform parent, bool exact = false)
        {
            EnsureIndex();
            RecoveredResourceEntry entry = exact ? FindExact(resourceIndex.meshes, name) : Find(resourceIndex.meshes, null, name);
            if (entry == null) return null;
            GameObject prefab = Resources.Load<GameObject>(entry.path);
            if (prefab == null) return null;
            GameObject instance = Instantiate(prefab, position, rotation, parent);
            instance.name = entry.name;
            return instance;
        }

        /// <summary>
        /// Gives one spawned character its own clothing colour without changing
        /// the shared recovered material assets.
        /// </summary>
        public static void TintModel(GameObject model, Color tint)
        {
            if (model == null) return;
            foreach (Renderer renderer in model.GetComponentsInChildren<Renderer>())
            {
                Material material = renderer.material;
                if (material == null || !material.HasProperty("_Color")) continue;
                Color baseColor = material.color;
                material.color = new Color(
                    baseColor.r * tint.r,
                    baseColor.g * tint.g,
                    baseColor.b * tint.b,
                    baseColor.a);
            }
        }

        private static RecoveredResourceEntry FindExact(List<RecoveredResourceEntry> entries, string name)
        {
            if (entries == null) return null;
            foreach (RecoveredResourceEntry entry in entries)
                if (entry != null && string.Equals(entry.name, name, StringComparison.OrdinalIgnoreCase)) return entry;
            return null;
        }

        public static void PlaySound(string name, Vector3 position, float volume = 1f)
        {
            EnsureIndex();
            RecoveredResourceEntry entry = Find(resourceIndex.audio, null, name);
            if (entry == null) return;
            if (!AudioCache.TryGetValue(entry.key, out AudioClip clip))
            {
                clip = Resources.Load<AudioClip>(entry.path);
                if (clip == null) return;
                AudioCache[entry.key] = clip;
            }
            AudioSource.PlayClipAtPoint(clip, position, volume);
        }

        [Serializable]
        private class ResourceIndex
        {
            public List<RecoveredResourceEntry> materials;
            public List<RecoveredResourceEntry> meshes;
            public List<RecoveredResourceEntry> audio;
            public List<RecoveredResourceEntry> sprites;
        }

        [Serializable]
        private class RecoveredResourceEntry
        {
            public string key;
            public string name;
            public string path;
        }

        [Serializable]
        private class RecoveredSceneFile
        {
            public List<RecoveredNode> gameObjects;
        }

        [Serializable]
        private class RecoveredNode
        {
            public string id;
            public string name;
            public string parentGameObject;
            public float[] position;
            public float[] rotation;
            public float[] scale;
            public bool active = true;
            public List<RecoveredComponent> components;
        }

        [Serializable]
        private class RecoveredComponent
        {
            public string type;
            public string key;
            public string mesh;
            public string meshName;
            public string script;
            public string sprite;
            public string spriteName;
            public List<string> materials;
            public float[] center;
            public float[] size;
            public float[] color;
            public float radius;
            public float height;
            public float mass;
            public int lightType;
        }
    }
}
