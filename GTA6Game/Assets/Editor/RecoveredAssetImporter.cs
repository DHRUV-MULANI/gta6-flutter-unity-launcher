using System;
using System.Collections.Generic;
using System.IO;
using UnityEditor;
using UnityEngine;

namespace GTA6.Editor
{
    /// <summary>
    /// Converts the assets extracted from the shipped APK data into native Unity
    /// assets inside the existing project. The Python exporter writes raw PNG,
    /// OBJ, WAV/OGG and JSON under Assets/Resources/Recovered. This importer
    /// creates the Unity Material, Prefab, Sprite and index assets that the
    /// runtime world loader consumes.
    /// </summary>
    public static class RecoveredAssetImporter
    {
        private const string Root = "Assets/Resources/Recovered";
        private const string MaterialFolder = Root + "/Materials";
        private const string PrefabFolder = Root + "/MeshPrefabs";
        private const string SpriteFolder = Root + "/Sprites";

        [MenuItem("GTA6/Import Recovered Original Assets")]
        public static void Run()
        {
            string indexPath = Root + "/resource_index.json";
            TextAsset indexAsset = AssetDatabase.LoadAssetAtPath<TextAsset>(indexPath);
            if (indexAsset == null)
            {
                Debug.LogError("Recovered resource index missing: " + indexPath);
                return;
            }

            SourceIndex source = JsonUtility.FromJson<SourceIndex>(indexAsset.text);
            if (source == null || source.assets == null)
            {
                Debug.LogError("Recovered resource index could not be parsed.");
                return;
            }

            EnsureFolder("Assets/Resources");
            EnsureFolder(Root);
            EnsureFolder(MaterialFolder);
            EnsureFolder(PrefabFolder);
            EnsureFolder(SpriteFolder);

            Shader lit = Shader.Find("Universal Render Pipeline/Lit");
            if (lit == null) lit = Shader.Find("Standard");
            Shader unlit = Shader.Find("Universal Render Pipeline/Unlit");
            if (unlit == null) unlit = lit;

            string fallbackPath = Root + "/GTA6RecoveredDefault.mat";
            Material fallback = AssetDatabase.LoadAssetAtPath<Material>(fallbackPath);
            if (fallback == null)
            {
                fallback = new Material(lit != null ? lit : Shader.Find("Hidden/InternalErrorShader"))
                {
                    name = "GTA6RecoveredDefault"
                };
                AssetDatabase.CreateAsset(fallback, fallbackPath);
            }

            BuiltIndex built = new BuiltIndex
            {
                materials = new List<ResourceEntry>(),
                meshes = new List<ResourceEntry>(),
                audio = new List<ResourceEntry>(),
                sprites = new List<ResourceEntry>()
            };

            foreach (SourceEntry entry in source.assets)
            {
                if (entry == null || string.IsNullOrEmpty(entry.key) || string.IsNullOrEmpty(entry.file)) continue;
                try
                {
                    switch (entry.type)
                    {
                        case "Material":
                            ImportMaterial(entry, lit, unlit, built);
                            break;
                        case "Mesh":
                            ImportMesh(entry, fallback, built);
                            break;
                        case "AudioClip":
                            AddAudio(entry, built);
                            break;
                        case "Sprite":
                            ImportSprite(entry, built);
                            break;
                    }
                }
                catch (Exception e)
                {
                    Debug.LogWarning("Recovered import failed for " + entry.type + " " + entry.name + ": " + e.Message);
                }
            }

            string builtPath = Root + "/runtime_index.json";
            TextAsset existingIndex = AssetDatabase.LoadAssetAtPath<TextAsset>(builtPath);
            if (existingIndex != null) AssetDatabase.DeleteAsset(builtPath);
            File.WriteAllText(Path.Combine(Application.dataPath, "Resources/Recovered/runtime_index.json"),
                JsonUtility.ToJson(built, true));

            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            Debug.Log("Recovered assets ready: " + built.materials.Count + " materials, " +
                      built.meshes.Count + " mesh prefabs, " + built.audio.Count + " sounds, " +
                      built.sprites.Count + " sprites.");
        }

        private static void ImportMaterial(SourceEntry entry, Shader lit, Shader unlit, BuiltIndex built)
        {
            string sourcePath = Root + "/" + entry.file;
            TextAsset json = AssetDatabase.LoadAssetAtPath<TextAsset>(sourcePath);
            if (json == null) return;
            MaterialData data = JsonUtility.FromJson<MaterialData>(json.text);
            if (data == null) return;

            string fileName = Path.GetFileNameWithoutExtension(entry.file);
            string path = MaterialFolder + "/" + fileName + ".mat";
            Material material = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (material == null)
            {
                material = new Material(lit != null ? lit : Shader.Find("Hidden/InternalErrorShader"));
                AssetDatabase.CreateAsset(material, path);
            }

            string shaderPath = (data.shader ?? string.Empty).ToLowerInvariant();
            bool wantUnlit = shaderPath.Contains("unlit") || shaderPath.Contains("ui") ||
                             shaderPath.Contains("hud") || shaderPath.Contains("particle");
            Shader shader = wantUnlit && unlit != null ? unlit : lit;
            if (shader != null) material.shader = shader;
            material.name = string.IsNullOrEmpty(data.name) ? fileName : data.name;

            bool alphaBlend = ContainsKeyword(data.keywords, "_ALPHABLEND_ON") ||
                              ContainsKeyword(data.keywords, "_SURFACE_TYPE_TRANSPARENT") ||
                              shaderPath.Contains("transparent") || data.renderQueue >= 3000;
            bool alphaTest = ContainsKeyword(data.keywords, "_ALPHATEST_ON");

            ConfigureSurface(material, alphaBlend, alphaTest, data.renderQueue);

            if (data.colors != null)
            {
                foreach (ColorEntry color in data.colors)
                {
                    if (color == null || color.value == null || color.value.Length < 4) continue;
                    Color value = new Color(color.value[0], color.value[1], color.value[2], color.value[3]);
                    string target = MapProperty(color.name);
                    if (string.IsNullOrEmpty(target)) continue;
                    if (material.HasProperty(target)) material.SetColor(target, value);
                    else material.color = value;
                }
            }

            if (data.floats != null)
            {
                foreach (FloatEntry number in data.floats)
                {
                    if (number == null || string.IsNullOrEmpty(number.name)) continue;
                    string target = MapProperty(number.name);
                    if (material.HasProperty(target)) material.SetFloat(target, number.value);
                }
            }

            bool hasNormalMap = false;
            if (data.texEnvs != null)
            {
                foreach (TexEnvEntry texEnv in data.texEnvs)
                {
                    if (texEnv == null || string.IsNullOrEmpty(texEnv.file)) continue;
                    Texture2D texture = AssetDatabase.LoadAssetAtPath<Texture2D>(Root + "/" + texEnv.file);
                    if (texture == null) continue;
                    string target = MapProperty(texEnv.name);
                    if (string.IsNullOrEmpty(target) || !material.HasProperty(target)) continue;
                    material.SetTexture(target, texture);
                    Vector2 offset = texEnv.offset != null && texEnv.offset.Length >= 2
                        ? new Vector2(texEnv.offset[0], texEnv.offset[1]) : Vector2.zero;
                    Vector2 scale = texEnv.scale != null && texEnv.scale.Length >= 2
                        ? new Vector2(texEnv.scale[0], texEnv.scale[1]) : Vector2.one;
                    material.SetTextureOffset(target, offset);
                    material.SetTextureScale(target, scale);
                    if (target == "_BumpMap") hasNormalMap = true;
                }
            }

            if (hasNormalMap && !material.IsKeywordEnabled("_NORMALMAP")) material.EnableKeyword("_NORMALMAP");
            if (material.HasProperty("_EmissionColor"))
            {
                Color emission = material.GetColor("_EmissionColor");
                if (emission.maxColorComponent > 0.01f) material.EnableKeyword("_EMISSION");
                else material.DisableKeyword("_EMISSION");
            }

            EditorUtility.SetDirty(material);
            built.materials.Add(new ResourceEntry { key = entry.key, name = entry.name, path = "Recovered/Materials/" + fileName });
        }

        private static void ConfigureSurface(Material material, bool blend, bool cutout, int renderQueue)
        {
            if (material.HasProperty("_Surface")) material.SetFloat("_Surface", blend ? 1f : 0f);
            if (material.HasProperty("_Blend")) material.SetFloat("_Blend", 0f);
            if (material.HasProperty("_AlphaClip")) material.SetFloat("_AlphaClip", cutout ? 1f : 0f);
            if (material.HasProperty("_Cutoff")) material.SetFloat("_Cutoff", 0.5f);

            if (blend)
            {
                material.SetOverrideTag("RenderType", "Transparent");
                if (material.HasProperty("_SrcBlend")) material.SetInt("_SrcBlend", (int)UnityEngine.Rendering.BlendMode.SrcAlpha);
                if (material.HasProperty("_DstBlend")) material.SetInt("_DstBlend", (int)UnityEngine.Rendering.BlendMode.OneMinusSrcAlpha);
                if (material.HasProperty("_ZWrite")) material.SetInt("_ZWrite", 0);
                material.EnableKeyword("_SURFACE_TYPE_TRANSPARENT");
                material.renderQueue = renderQueue >= 3000 ? renderQueue : 3000;
            }
            else
            {
                material.SetOverrideTag("RenderType", cutout ? "TransparentCutout" : "Opaque");
                if (material.HasProperty("_SrcBlend")) material.SetInt("_SrcBlend", (int)UnityEngine.Rendering.BlendMode.One);
                if (material.HasProperty("_DstBlend")) material.SetInt("_DstBlend", (int)UnityEngine.Rendering.BlendMode.Zero);
                if (material.HasProperty("_ZWrite")) material.SetInt("_ZWrite", 1);
                material.DisableKeyword("_SURFACE_TYPE_TRANSPARENT");
                if (cutout)
                {
                    material.EnableKeyword("_ALPHATEST_ON");
                    material.renderQueue = renderQueue >= 2450 && renderQueue < 3000 ? renderQueue : 2450;
                }
                else material.renderQueue = -1;
            }
        }

        private static void ImportMesh(SourceEntry entry, Material fallback, BuiltIndex built)
        {
            string assetPath = Root + "/" + entry.file;
            ModelImporter importer = AssetImporter.GetAtPath(assetPath) as ModelImporter;
            if (importer != null && importer.importAnimation)
            {
                importer.importAnimation = false;
                importer.materialImportMode = ModelImporterMaterialImportMode.None;
                importer.meshCompression = ModelImporterMeshCompression.Off;
                importer.isReadable = true;
                importer.SaveAndReimport();
            }

            UnityEngine.Object[] objects = AssetDatabase.LoadAllAssetsAtPath(assetPath);
            Mesh best = null;
            foreach (UnityEngine.Object obj in objects)
            {
                Mesh candidate = obj as Mesh;
                if (candidate == null) continue;
                if (best == null || candidate.vertexCount > best.vertexCount) best = candidate;
            }
            if (best == null) return;

            string fileName = Path.GetFileNameWithoutExtension(entry.file);
            string path = PrefabFolder + "/" + fileName + ".prefab";
            GameObject root = AssetDatabase.LoadAssetAtPath<GameObject>(path);
            if (root == null)
            {
                GameObject temp = new GameObject(fileName);
                MeshFilter filter = temp.AddComponent<MeshFilter>();
                filter.sharedMesh = best;
                MeshRenderer renderer = temp.AddComponent<MeshRenderer>();
                renderer.sharedMaterial = fallback;
                root = PrefabUtility.SaveAsPrefabAsset(temp, path);
                UnityEngine.Object.DestroyImmediate(temp);
            }
            else
            {
                MeshFilter filter = root.GetComponent<MeshFilter>();
                if (filter == null) filter = root.AddComponent<MeshFilter>();
                if (filter.sharedMesh != best)
                {
                    filter.sharedMesh = best;
                    EditorUtility.SetDirty(root);
                }
            }
            built.meshes.Add(new ResourceEntry { key = entry.key, name = entry.name, path = "Recovered/MeshPrefabs/" + fileName });
        }

        private static void AddAudio(SourceEntry entry, BuiltIndex built)
        {
            string fileName = Path.GetFileNameWithoutExtension(entry.file);
            string path = "Recovered/Audio/" + fileName;
            if (AssetDatabase.LoadAssetAtPath<AudioClip>(Root + "/Audio/" + fileName + ".wav") == null &&
                AssetDatabase.LoadAssetAtPath<AudioClip>(Root + "/Audio/" + fileName + ".ogg") == null &&
                AssetDatabase.LoadAssetAtPath<AudioClip>(Root + "/Audio/" + fileName + ".mp3") == null) return;
            built.audio.Add(new ResourceEntry { key = entry.key, name = entry.name, path = path });
        }

        private static void ImportSprite(SourceEntry entry, BuiltIndex built)
        {
            string jsonPath = Root + "/" + entry.file;
            TextAsset json = AssetDatabase.LoadAssetAtPath<TextAsset>(jsonPath);
            if (json == null) return;
            SpriteData data = JsonUtility.FromJson<SpriteData>(json.text);
            if (data == null || data.rect == null || string.IsNullOrEmpty(data.textureFile)) return;
            Texture2D texture = AssetDatabase.LoadAssetAtPath<Texture2D>(Root + "/" + data.textureFile);
            if (texture == null) return;

            string fileName = Path.GetFileNameWithoutExtension(entry.file);
            string path = SpriteFolder + "/" + fileName + ".asset";
            Sprite sprite = AssetDatabase.LoadAssetAtPath<Sprite>(path);
            if (sprite == null)
            {
                float x = Mathf.Clamp(data.rect.x, 0f, Mathf.Max(0f, texture.width - 1f));
                float y = Mathf.Clamp(data.rect.y, 0f, Mathf.Max(0f, texture.height - 1f));
                float width = Mathf.Clamp(data.rect.width, 1f, texture.width - x);
                float height = Mathf.Clamp(data.rect.height, 1f, texture.height - y);
                Rect rect = new Rect(x, y, width, height);
                Vector2 pivot = data.pivot == null ? new Vector2(0.5f, 0.5f) : new Vector2(data.pivot.x, data.pivot.y);
                sprite = Sprite.Create(texture, rect, pivot, data.pixelsPerUnit <= 0f ? 100f : data.pixelsPerUnit);
                sprite.name = string.IsNullOrEmpty(data.name) ? fileName : data.name;
                AssetDatabase.CreateAsset(sprite, path);
            }
            built.sprites.Add(new ResourceEntry { key = entry.key, name = entry.name, path = "Recovered/Sprites/" + fileName });
        }

        private static bool ContainsKeyword(List<string> keywords, string needle)
        {
            if (keywords == null) return false;
            foreach (string keyword in keywords)
                if (!string.IsNullOrEmpty(keyword) && keyword.IndexOf(needle, StringComparison.OrdinalIgnoreCase) >= 0) return true;
            return false;
        }

        private static string MapProperty(string original)
        {
            if (string.IsNullOrEmpty(original)) return string.Empty;
            switch (original)
            {
                case "_MainTex": return "_BaseMap";
                case "_Color": return "_BaseColor";
                case "_Glossiness": return "_Smoothness";
                default: return original;
            }
        }

        private static void EnsureFolder(string assetPath)
        {
            if (AssetDatabase.IsValidFolder(assetPath)) return;
            string[] parts = assetPath.Split('/');
            string current = parts[0];
            for (int i = 1; i < parts.Length; i++)
            {
                string next = current + "/" + parts[i];
                if (!AssetDatabase.IsValidFolder(next)) AssetDatabase.CreateFolder(current, parts[i]);
                current = next;
            }
        }

        [Serializable]
        public class SourceIndex { public List<SourceEntry> assets; }

        [Serializable]
        public class SourceEntry { public string key; public string type; public string name; public string file; }

        [Serializable]
        public class BuiltIndex
        {
            public List<ResourceEntry> materials;
            public List<ResourceEntry> meshes;
            public List<ResourceEntry> audio;
            public List<ResourceEntry> sprites;
        }

        [Serializable]
        public class ResourceEntry { public string key; public string name; public string path; }

        [Serializable]
        public class MaterialData
        {
            public string name;
            public string shader;
            public List<ColorEntry> colors;
            public List<FloatEntry> floats;
            public List<TexEnvEntry> texEnvs;
            public int renderQueue;
            public List<string> keywords;
        }

        [Serializable]
        public class ColorEntry { public string name; public float[] value; }

        [Serializable]
        public class FloatEntry { public string name; public float value; }

        [Serializable]
        public class TexEnvEntry
        {
            public string name;
            public string key;
            public string textureName;
            public string file;
            public float[] offset;
            public float[] scale;
        }

        [Serializable]
        public class SpriteData
        {
            public string name;
            public string textureKey;
            public string textureFile;
            public RectData rect;
            public Vector2Data pivot;
            public float pixelsPerUnit;
        }

        [Serializable]
        public class RectData { public float x; public float y; public float width; public float height; }

        [Serializable]
        public class Vector2Data { public float x; public float y; }
    }
}
