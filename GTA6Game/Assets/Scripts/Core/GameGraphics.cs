using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace GTA6.Core
{
    /// <summary>
    /// Cinematic look for the reconstructed city: warm sun, blue ambient bounce,
    /// distance fog, ACES tonemapping, bloom and a soft vignette. Runs entirely
    /// from code so the single APK needs no imported art assets.
    /// </summary>
    public sealed class GameGraphics : MonoBehaviour
    {
        private void Awake()
        {
            // Mobile frame-rate first: the recovered city has thousands of
            // meshes, so dynamic shadows and bloom are not worth their cost.
            QualitySettings.shadows = UnityEngine.ShadowQuality.Disable;
            QualitySettings.antiAliasing = 0;

            // No skybox asset exists in this asset-free project. A missing
            // skybox renders magenta in a stripped URP player, so clear to a
            // warm haze colour instead and fog blends the horizon into it.
            RenderSettings.skybox = null;
            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.ExponentialSquared;
            RenderSettings.fogDensity = 0.0035f;
            RenderSettings.fogColor = new Color(0.42f, 0.55f, 0.72f);
            RenderSettings.ambientMode = AmbientMode.Trilight;
            RenderSettings.ambientSkyColor = new Color(0.55f, 0.68f, 0.88f);
            RenderSettings.ambientEquatorColor = new Color(0.38f, 0.38f, 0.42f);
            RenderSettings.ambientGroundColor = new Color(0.16f, 0.16f, 0.18f);
            RenderSettings.reflectionIntensity = 0.7f;

            Camera camera = Camera.main;
            if (camera != null)
            {
                camera.clearFlags = CameraClearFlags.SolidColor;
                camera.backgroundColor = new Color(0.42f, 0.55f, 0.72f);
                var data = camera.GetUniversalAdditionalCameraData();
                data.renderPostProcessing = true;
                data.antialiasing = AntialiasingMode.FastApproximateAntialiasing;
                camera.allowHDR = true;
            }

            var volumeObject = new GameObject("Post FX");
            volumeObject.transform.SetParent(transform, false);
            var volume = volumeObject.AddComponent<Volume>();
            volume.isGlobal = true;
            volume.priority = 10f;

            VolumeProfile profile = ScriptableObject.CreateInstance<VolumeProfile>();
            profile.name = "GTA6 City Grade";

            var tonemap = profile.Add<Tonemapping>(true);
            tonemap.mode.Override(TonemappingMode.ACES);

            // Bloom is disabled: it needs extra render targets and blurs on
            // every frame, which is the second biggest cost after shadows.

            var color = profile.Add<ColorAdjustments>(true);
            color.postExposure.Override(0.15f);
            color.contrast.Override(12f);
            color.saturation.Override(8f);

            var vignette = profile.Add<Vignette>(true);
            vignette.intensity.Override(0.22f);
            vignette.smoothness.Override(0.5f);

            volume.profile = profile;
        }
    }
}
