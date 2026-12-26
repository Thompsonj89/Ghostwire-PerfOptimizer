-- ============================================================================
-- Ghostwire: Tokyo - Performance & Stutter Fix Mod (GWT_PerfOptimizer)
-- User Configuration File
--
-- Edit values below with any text editor, then restart the game (or press
-- UE4SS hot-reload Ctrl+R if EnableHotReloadSystem=1 in UE4SS-settings.ini).
-- ============================================================================

return {
    -- Active runtime profile applied on startup and level transitions:
    --   "r7_3700x_rtx5070" : Tuned for Ryzen 7 3700X + RTX 5070 @ 100 FPS (CPU-light, high GPU quality)
    --   "balanced"         : Stutter fix + high FPS with minimal visual loss (RT Off)
    --   "rt_optimized"     : Stutter fix + optimized Ray Tracing (BVH culling, 65% res RT)
    --   "high_fps"         : Stutter fix + aggressive high-FPS tuning (120+ FPS target)
    --   "stutter_only"     : Streaming & shader-pacing fixes only; leaves visuals untouched
    default_profile = "r7_3700x_rtx5070",

    -- Re-apply active profile automatically after every level load / respawn
    -- (prevents Ghostwire's menus or level blueprints from resetting CVars).
    reapply_on_level_load = true,

    -- Delay (ms) after level load before enforcing CVars so the game finishes
    -- its own post-load initialization first.
    reapply_delay_ms = 1500,

    -- Optional periodic re-enforcement interval in ms (0 = disabled).
    -- Leave at 0 for minimal overhead; set e.g. 15000 if another mod resets CVars.
    periodic_enforce_interval_ms = 0,

    -- Optional FPS-aware Dynamic Quality Scaler (0 per-frame hooks; polls at 4 Hz).
    -- Tuned for 100 FPS target on Ryzen 7 3700X + RTX 5070: trims CPU-bound
    -- settings (shadow distance, LOD/foliage draw calls, RT BVH radius if RT is
    -- toggled ON) while leaving GPU-cheap Volumetric Fog untouched.
    -- Toggle live in-game anytime with Ctrl+F8.
    dynamic_scaler = {
        enabled = true,
        target_fps = 100,
        downgrade_threshold_fps = 88,    -- Step down CPU load if EMA FPS < 88
        upgrade_threshold_fps = 96,      -- Step up once EMA FPS > 96 (safe with 95-100 FPS cap)
        sample_poll_ms = 250,            -- 4 Hz delta-time polling (virtually 0 overhead)
        evaluation_interval_ms = 1000,   -- Evaluate tier transitions once per second
        consecutive_samples_to_step = 2, -- Respond within 2s of sustained Shibuya CPU load
        ema_alpha = 0.25,                -- Smoothing factor for frame time EMA
        adjust_volumetric_fog = false,   -- RTX 5070 easily handles full fog at 100 FPS
        adjust_shadows = true,           -- Reduces 3700X shadow draw calls under load
        adjust_rt_reflections = true,    -- Tightens RT BVH culling if RT is toggled ON
        adjust_lod = true,               -- Reduces 3700X static mesh & foliage draw calls
    },

    -- Extra Quality of Life (QoL) overrides applied alongside your active profile:
    qol = {
        custom_fov = 0,              -- 0 = vanilla in-game FOV; set 60..130 (e.g. 95 or 100) to override
        disable_vignette = false,    -- true = removes dark screen-edge vignette (sets Tonemapper.Quality=3)
        disable_depth_of_field = false, -- true = completely disables DoF blur (even in cutscenes)
        disable_bloom = false,       -- true = removes all neon bloom glow
        reduce_rain_particles = false, -- true = trims heavy rain/VFX particle density for smoother feel
    },

    -- In-game hotkeys (UE4SS Key & ModifierKey names).
    -- Set any binding to nil to disable it.
    hotkeys = {
        reapply_now              = { key = "F5",  modifiers = { "CONTROL" } },
        cycle_profile            = { key = "F6",  modifiers = { "CONTROL" } },
        toggle_rt_reflections    = { key = "F7",  modifiers = { "CONTROL" } },
        toggle_dynamic_scaler    = { key = "F8",  modifiers = { "CONTROL" } },
        toggle_perf_overlay      = { key = "F9",  modifiers = { "CONTROL" } },
        toggle_hud               = { key = "F10", modifiers = { "CONTROL" } },
        toggle_reduced_particles = { key = "F11", modifiers = { "CONTROL" } },
    },

    -- Extra user-defined CVars applied after the active profile.
    -- Locks frame pacing cleanly to 100 FPS (set to 0 if capping via NVIDIA App/RTSS).
    custom_cvars = {
        { "t.MaxFPS", 100 },
    },

    -- Print detailed CVar application & scaler transitions to UE4SS.log
    verbose_logging = false,
}
