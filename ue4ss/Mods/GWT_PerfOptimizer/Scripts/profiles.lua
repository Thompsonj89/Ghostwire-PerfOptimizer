-- ============================================================================
-- GWT_PerfOptimizer - Runtime CVar Profiles & Dynamic Scaling Tiers
--
-- Note: Startup-only CVars (e.g. r.CreateShadersOnLoad, s.AsyncLoadingThreadEnabled)
-- are handled by Engine.ini. This module contains ONLY runtime-safe UE4.26/4.27
-- CVars that can be changed cleanly without crashes or pipeline stalls.
-- ============================================================================

local Profiles = {}

Profiles.ORDER = { "r7_3700x_rtx5070", "balanced", "rt_optimized", "high_fps", "stutter_only" }

-- Common runtime streaming & frame-pacing CVars shared across all profiles
local COMMON_RUNTIME_STUTTER_CVARS = {
    { "r.Streaming.LimitPoolSizeToVRAM", 1 },
    { "r.Streaming.FramesForFullUpdate", 5 },
    { "r.Streaming.Boost", 1 },
    { "r.Streaming.AmortizeCPUToGPUCopy", 1 },
    { "r.Streaming.MaxNumTexturesToStreamPerFrame", 2 },
    { "r.Streaming.NumStaticComponentsProcessedPerFrame", 35 },
    { "r.OneFrameThreadLag", 1 },
    { "r.FinishCurrentFrame", 0 },
    { "r.RHICmdBypass", 0 },
    { "r.ParallelBasePass", 1 },
    { "r.ParallelShadows", 1 },
    { "r.ParallelTranslucency", 1 },
    { "r.ParallelVelocity", 1 },
    { "r.GTSyncType", 0 },
    { "a.ParallelAnimUpdate", 1 },
    { "a.ParallelAnimEvaluation", 1 },
    { "gc.AllowParallelGC", 1 },
    { "gc.IncrementalBeginDestroyEnabled", 1 },
    { "gc.MultithreadedDestructionEnabled", 1 },
    { "s.AsyncLoadingTimeLimit", 2.0 },
    { "s.LevelStreamingActorsUpdateTimeLimit", 2.0 },
    { "s.LevelStreamingComponentsRegistrationGranularity", 4 },
    { "s.LevelStreamingComponentsUnregistrationGranularity", 4 },
    { "s.UnregisterComponentsTimeLimit", 1.0 },
    -- UE4 DLSS anti-ghosting & legacy sharpening cleanup
    { "r.NGX.DLSS.AutoExposure", 1 },
    { "r.NGX.DLSS.EnableAutoExposure", 1 },
    { "r.NGX.DLSS.DilateMotionVectors", 1 },
    { "r.NGX.DLSS.Sharpness", 0 },
    { "r.NGX.DLSS.PreferNISSharpen", 0 },
}

local function merge_lists(base, extra)
    local result = {}
    for _, item in ipairs(base) do
        result[#result + 1] = { item[1], item[2] }
    end
    for _, item in ipairs(extra) do
        local replaced = false
        for i, existing in ipairs(result) do
            if existing[1] == item[1] then
                result[i] = { item[1], item[2] }
                replaced = true
                break
            end
        end
        if not replaced then
            result[#result + 1] = { item[1], item[2] }
        end
    end
    return result
end

Profiles.DEFINITIONS = {
    r7_3700x_rtx5070 = {
        label = "Ryzen 7 3700X + RTX 5070 (100 FPS Target)",
        rt_enabled = false,
        cvars = merge_lists(COMMON_RUNTIME_STUTTER_CVARS, {
            -- Tighter 1% low streaming limits (prevents Shibuya boundary spikes)
            { "s.AsyncLoadingTimeLimit", 1.5 },
            { "s.LevelStreamingActorsUpdateTimeLimit", 1.5 },
            { "s.LevelStreamingComponentsRegistrationGranularity", 3 },
            { "s.LevelStreamingComponentsUnregistrationGranularity", 3 },
            { "s.UnregisterComponentsTimeLimit", 0.8 },
            { "r.Streaming.NumStaticComponentsProcessedPerFrame", 25 },
            { "r.Streaming.DefragDynamicBounds", 1 },
            -- 8C/16T Zen 2 parallelization & 1% low stabilization (HZB=0 avoids camera-pan draw bursts)
            { "r.RHICmdUseThread", 1 },
            { "r.RHICmdUseParallelAlgorithms", 1 },
            { "r.ParallelInitViews", 1 },
            { "r.AllowOcclusionQueries", 1 },
            { "r.HZBOcclusion", 0 },
            { "a.URO.Enable", 1 },
            -- RT OFF by default for 100 FPS CPU headroom (Ctrl+F7 toggles optimized RT)
            { "r.RayTracing.Reflections", 0 },
            { "r.RayTracing.Shadows", 0 },
            { "r.RayTracing.GlobalIllumination", 0 },
            { "r.RayTracing.Culling", 3 },
            { "r.RayTracing.Culling.Radius", 4500 },
            { "r.RayTracing.Culling.Angle", 3.0 },
            -- High GPU visuals driven easily by RTX 5070
            { "r.VolumetricFog", 1 },
            { "r.VolumetricFog.GridPixelSize", 10 },
            { "r.VolumetricFog.GridSizeZ", 64 },
            { "r.VolumetricFog.HistoryMissSupersampleCount", 4 },
            { "r.VolumetricFog.TemporalReprojection", 1 },
            { "r.SSR.Quality", 3 },
            { "r.SSR.HalfResSceneColor", 0 },
            { "r.SSR.Temporal", 1 },
            { "r.SSR.MaxRoughness", 0.8 },
            { "r.AmbientOcclusionLevels", 3 },
            { "r.AmbientOcclusionMipLevelFactor", 0.5 },
            { "r.MaxAnisotropy", 16 },
            -- 3 crisp 2048px shadow cascades (~25% fewer CPU draw calls)
            { "r.Shadow.CSM.MaxCascades", 3 },
            { "r.Shadow.MaxCSMResolution", 2048 },
            { "r.Shadow.MaxResolution", 2048 },
            { "r.Shadow.DistanceScale", 0.85 },
            { "r.Shadow.CacheWholeSceneShadows", 1 },
            { "r.Shadow.CachedShadowsCastFromMovablePrimitives", 0 },
            { "r.ContactShadows", 1 },
            -- Clean post-processing
            { "r.SceneColorFringeQuality", 0 },
            { "r.MotionBlurQuality", 0 },
            { "r.LensFlareQuality", 0 },
            { "r.DepthOfFieldQuality", 2 },
            { "r.BloomQuality", 4 },
            { "r.FastBlurThreshold", 3 },
            { "r.Tonemapper.GrainQuantization", 0 },
            -- CPU draw-call friendly LOD/foliage, high GPU translucency
            { "r.StaticMeshLODDistanceScale", 1.1 },
            { "foliage.LODDistanceScale", 0.8 },
            { "r.Shadow.RadiusThreshold", 0.04 },
            { "r.MinScreenRadiusForLights", 0.035 },
            { "r.TranslucencyLightingVolumeDim", 64 },
            { "fx.Niagara.QualityLevel", 2 },
            { "fx.MaxCPUParticlesPerEmitter", 256 },
            { "r.EmitterSpawnRateScale", 0.85 },
        }),
    },

    stutter_only = {
        label = "Stutter Fix Only",
        rt_enabled = false,
        cvars = merge_lists(COMMON_RUNTIME_STUTTER_CVARS, {}),
    },

    balanced = {
        label = "Balanced (Minimal Visual Loss)",
        rt_enabled = false,
        cvars = merge_lists(COMMON_RUNTIME_STUTTER_CVARS, {
            -- Volumetric fog
            { "r.VolumetricFog", 1 },
            { "r.VolumetricFog.GridPixelSize", 12 },
            { "r.VolumetricFog.GridSizeZ", 64 },
            { "r.VolumetricFog.HistoryMissSupersampleCount", 4 },
            { "r.VolumetricFog.TemporalReprojection", 1 },
            -- Rasterized reflections & AO
            { "r.RayTracing.Reflections", 0 },
            { "r.RayTracing.Shadows", 0 },
            { "r.RayTracing.GlobalIllumination", 0 },
            { "r.SSR.Quality", 3 },
            { "r.SSR.HalfResSceneColor", 1 },
            { "r.SSR.Temporal", 1 },
            { "r.AmbientOcclusionLevels", 2 },
            { "r.AmbientOcclusionMipLevelFactor", 0.5 },
            { "r.MaxAnisotropy", 16 },
            -- Shadows
            { "r.Shadow.CSM.MaxCascades", 4 },
            { "r.Shadow.MaxCSMResolution", 2048 },
            { "r.Shadow.MaxResolution", 2048 },
            { "r.Shadow.DistanceScale", 1.0 },
            { "r.Shadow.CacheWholeSceneShadows", 1 },
            { "r.Shadow.CachedShadowsCastFromMovablePrimitives", 0 },
            { "r.ContactShadows", 1 },
            -- Post-processing cleanup
            { "r.SceneColorFringeQuality", 0 },
            { "r.MotionBlurQuality", 0 },
            { "r.LensFlareQuality", 0 },
            { "r.DepthOfFieldQuality", 2 },
            { "r.BloomQuality", 4 },
            { "r.FastBlurThreshold", 3 },
            { "r.Tonemapper.GrainQuantization", 0 },
            -- Geometry & VFX
            { "r.StaticMeshLODDistanceScale", 1.0 },
            { "foliage.LODDistanceScale", 0.9 },
            { "r.TranslucencyLightingVolumeDim", 48 },
            { "fx.Niagara.QualityLevel", 2 },
            { "r.EmitterSpawnRateScale", 1.0 },
        }),
    },

    rt_optimized = {
        label = "RT Optimized (Tuned Ray Tracing)",
        rt_enabled = true,
        cvars = merge_lists(COMMON_RUNTIME_STUTTER_CVARS, {
            -- Optimized RT reflections & BVH culling
            { "r.RayTracing.Culling", 3 },
            { "r.RayTracing.Culling.Radius", 6000 },
            { "r.RayTracing.Culling.Angle", 2.5 },
            { "r.RayTracing.Reflections", 1 },
            { "r.RayTracing.Reflections.MaxRoughness", 0.45 },
            { "r.RayTracing.Reflections.MaxBounces", 1 },
            { "r.RayTracing.Reflections.SamplesPerPixel", 1 },
            { "r.RayTracing.Reflections.ScreenPercentage", 65 },
            { "r.RayTracing.Reflections.ReflectionCaptures", 1 },
            { "r.RayTracing.Reflections.Shadows", 0 },
            { "r.RayTracing.Reflections.Translucency", 0 },
            { "r.RayTracing.Reflections.SortMaterials", 1 },
            { "r.RayTracing.GlobalIllumination", 0 },
            { "r.RayTracing.Shadows.MaxBatchSize", 64 },
            -- Volumetric fog
            { "r.VolumetricFog", 1 },
            { "r.VolumetricFog.GridPixelSize", 14 },
            { "r.VolumetricFog.GridSizeZ", 64 },
            { "r.VolumetricFog.HistoryMissSupersampleCount", 4 },
            { "r.VolumetricFog.TemporalReprojection", 1 },
            -- Fallback SSR & AO
            { "r.SSR.Quality", 2 },
            { "r.SSR.HalfResSceneColor", 1 },
            { "r.SSR.Temporal", 1 },
            { "r.AmbientOcclusionLevels", 2 },
            { "r.AmbientOcclusionMipLevelFactor", 0.5 },
            { "r.MaxAnisotropy", 16 },
            -- Shadows
            { "r.Shadow.CSM.MaxCascades", 3 },
            { "r.Shadow.MaxCSMResolution", 2048 },
            { "r.Shadow.MaxResolution", 2048 },
            { "r.Shadow.DistanceScale", 0.95 },
            { "r.Shadow.CacheWholeSceneShadows", 1 },
            { "r.Shadow.CachedShadowsCastFromMovablePrimitives", 0 },
            { "r.ContactShadows", 1 },
            -- Post-processing cleanup
            { "r.SceneColorFringeQuality", 0 },
            { "r.MotionBlurQuality", 0 },
            { "r.LensFlareQuality", 0 },
            { "r.DepthOfFieldQuality", 2 },
            { "r.BloomQuality", 4 },
            { "r.FastBlurThreshold", 3 },
            { "r.Tonemapper.GrainQuantization", 0 },
            -- Geometry & VFX
            { "r.StaticMeshLODDistanceScale", 1.0 },
            { "foliage.LODDistanceScale", 0.85 },
            { "r.TranslucencyLightingVolumeDim", 48 },
            { "fx.Niagara.QualityLevel", 2 },
            { "r.EmitterSpawnRateScale", 0.9 },
        }),
    },

    high_fps = {
        label = "High FPS (120+ Hz Target)",
        rt_enabled = false,
        cvars = merge_lists(COMMON_RUNTIME_STUTTER_CVARS, {
            { "s.AsyncLoadingTimeLimit", 2.0 },
            { "s.LevelStreamingActorsUpdateTimeLimit", 2.0 },
            -- Volumetric fog
            { "r.VolumetricFog", 1 },
            { "r.VolumetricFog.GridPixelSize", 16 },
            { "r.VolumetricFog.GridSizeZ", 64 },
            { "r.VolumetricFog.HistoryMissSupersampleCount", 2 },
            { "r.VolumetricFog.TemporalReprojection", 1 },
            -- Reflections & AO
            { "r.RayTracing.Reflections", 0 },
            { "r.RayTracing.Shadows", 0 },
            { "r.RayTracing.GlobalIllumination", 0 },
            { "r.SSR.Quality", 2 },
            { "r.SSR.HalfResSceneColor", 1 },
            { "r.SSR.Temporal", 1 },
            { "r.AmbientOcclusionLevels", 1 },
            { "r.AmbientOcclusionMipLevelFactor", 0.5 },
            { "r.MaxAnisotropy", 16 },
            -- Shadows
            { "r.Shadow.CSM.MaxCascades", 3 },
            { "r.Shadow.MaxCSMResolution", 1536 },
            { "r.Shadow.MaxResolution", 1536 },
            { "r.Shadow.DistanceScale", 0.85 },
            { "r.Shadow.CacheWholeSceneShadows", 1 },
            { "r.Shadow.CachedShadowsCastFromMovablePrimitives", 0 },
            { "r.ContactShadows", 1 },
            -- Post-processing cleanup
            { "r.SceneColorFringeQuality", 0 },
            { "r.MotionBlurQuality", 0 },
            { "r.LensFlareQuality", 0 },
            { "r.DepthOfFieldQuality", 1 },
            { "r.BloomQuality", 3 },
            { "r.FastBlurThreshold", 2 },
            { "r.Tonemapper.GrainQuantization", 0 },
            -- Geometry & VFX
            { "r.StaticMeshLODDistanceScale", 1.15 },
            { "foliage.LODDistanceScale", 0.75 },
            { "r.TranslucencyLightingVolumeDim", 32 },
            { "fx.Niagara.QualityLevel", 1 },
            { "r.EmitterSpawnRateScale", 0.8 },
        }),
    },
}

-- Quick live RT reflection toggle bundles (Ctrl+F7)
Profiles.RT_TOGGLE = {
    on = {
        { "r.RayTracing.Culling", 3 },
        { "r.RayTracing.Culling.Radius", 4500 },
        { "r.RayTracing.Culling.Angle", 3.0 },
        { "r.RayTracing.Reflections", 1 },
        { "r.RayTracing.Reflections.MaxRoughness", 0.45 },
        { "r.RayTracing.Reflections.MaxBounces", 1 },
        { "r.RayTracing.Reflections.SamplesPerPixel", 1 },
        { "r.RayTracing.Reflections.ScreenPercentage", 75 },
        { "r.RayTracing.Reflections.Shadows", 0 },
        { "r.RayTracing.Reflections.Translucency", 0 },
    },
    off = {
        { "r.RayTracing.Reflections", 0 },
        { "r.RayTracing.Shadows", 0 },
        { "r.SSR.Quality", 3 },
        { "r.SSR.HalfResSceneColor", 0 },
        { "r.SSR.Temporal", 1 },
    },
}

-- Dynamic scaler tiers (0 = full profile baseline, 1..3 = progressive lightweight trims)
-- Designed to avoid any pipeline-rebuilding CVars (like shadow map reallocation)
-- so stepping between tiers never causes micro-stutter.
Profiles.DYNAMIC_TIERS = {
    [0] = {
        name = "Tier 0 (Baseline)",
        volumetric_fog = {
            { "r.VolumetricFog.GridPixelSize", 12 },
            { "r.VolumetricFog.HistoryMissSupersampleCount", 4 },
        },
        shadows = {
            { "r.Shadow.DistanceScale", 0.85 },
        },
        rt_reflections = {
            { "r.RayTracing.Reflections.ScreenPercentage", 75 },
            { "r.RayTracing.Reflections.MaxRoughness", 0.45 },
            { "r.RayTracing.Culling.Radius", 4500 },
            { "r.RayTracing.Culling.Angle", 3.0 },
        },
        lod = {
            { "r.StaticMeshLODDistanceScale", 1.1 },
            { "foliage.LODDistanceScale", 0.8 },
        },
    },
    [1] = {
        name = "Tier 1 (Light Trim)",
        volumetric_fog = {
            { "r.VolumetricFog.GridPixelSize", 16 },
            { "r.VolumetricFog.HistoryMissSupersampleCount", 2 },
        },
        shadows = {
            { "r.Shadow.DistanceScale", 0.78 },
        },
        rt_reflections = {
            { "r.RayTracing.Reflections.ScreenPercentage", 65 },
            { "r.RayTracing.Reflections.MaxRoughness", 0.35 },
            { "r.RayTracing.Culling.Radius", 3800 },
            { "r.RayTracing.Culling.Angle", 3.5 },
        },
        lod = {
            { "r.StaticMeshLODDistanceScale", 1.2 },
            { "foliage.LODDistanceScale", 0.72 },
        },
    },
    [2] = {
        name = "Tier 2 (Medium Trim)",
        volumetric_fog = {
            { "r.VolumetricFog.GridPixelSize", 20 },
            { "r.VolumetricFog.HistoryMissSupersampleCount", 2 },
        },
        shadows = {
            { "r.Shadow.DistanceScale", 0.70 },
        },
        rt_reflections = {
            { "r.RayTracing.Reflections.ScreenPercentage", 55 },
            { "r.RayTracing.Reflections.MaxRoughness", 0.25 },
            { "r.RayTracing.Culling.Radius", 3000 },
            { "r.RayTracing.Culling.Angle", 4.5 },
        },
        lod = {
            { "r.StaticMeshLODDistanceScale", 1.3 },
            { "foliage.LODDistanceScale", 0.65 },
        },
    },
    [3] = {
        name = "Tier 3 (Heavy Trim)",
        volumetric_fog = {
            { "r.VolumetricFog.GridPixelSize", 24 },
            { "r.VolumetricFog.HistoryMissSupersampleCount", 1 },
        },
        shadows = {
            { "r.Shadow.DistanceScale", 0.60 },
        },
        rt_reflections = {
            { "r.RayTracing.Reflections.ScreenPercentage", 45 },
            { "r.RayTracing.Reflections.MaxRoughness", 0.2 },
            { "r.RayTracing.Culling.Radius", 2200 },
            { "r.RayTracing.Culling.Angle", 6.0 },
        },
        lod = {
            { "r.StaticMeshLODDistanceScale", 1.45 },
            { "foliage.LODDistanceScale", 0.55 },
        },
    },
}

function Profiles.get(name)
    return Profiles.DEFINITIONS[name]
end

function Profiles.next_name(current_name)
    for i, name in ipairs(Profiles.ORDER) do
        if name == current_name then
            local next_idx = (i % #Profiles.ORDER) + 1
            return Profiles.ORDER[next_idx]
        end
    end
    return Profiles.ORDER[1]
end

return Profiles
