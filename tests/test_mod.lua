-- ============================================================================
-- Automated Test Suite for GWT_PerfOptimizer UE4SS Lua Mod
-- Runs against a mock UE4SS runtime under Lua 5.4.
-- ============================================================================

local passed = 0
local failed = 0

local function assert_eq(actual, expected, msg)
    if actual ~= expected then
        failed = failed + 1
        io.stderr:write(string.format("[FAIL] %s: expected=%s, actual=%s\n", msg, tostring(expected), tostring(actual)))
    else
        passed = passed + 1
    end
end

local function assert_true(cond, msg)
    if not cond then
        failed = failed + 1
        io.stderr:write(string.format("[FAIL] %s\n", msg))
    else
        passed = passed + 1
    end
end

-- Set up module search path to mod scripts
local mod_root = "ue4ss/Mods/GWT_PerfOptimizer/"
package.path = mod_root .. "Scripts/?.lua;" .. mod_root .. "?.lua;" .. package.path

-- ============================================================================
-- Mock UE4SS Globals
-- ============================================================================

local executed_cmds = {}
local registered_hooks = {}
local registered_keybinds = {}
local notify_callbacks = {}
local active_loops = {}
local mock_dt = 0.0166 -- ~60 FPS
local mock_kismet_mode = "3arg" -- "3arg", "4arg", or "pc_fallback"

Key = { F5 = 116, F6 = 117, F7 = 118, F8 = 119, F9 = 120, F10 = 121, F11 = 122 }
ModifierKey = { CONTROL = 1, SHIFT = 2, ALT = 4 }

local mock_hud = {
    bShowHUD = true,
    IsValid = function() return true end,
}

local mock_pc = {
    valid = true,
    MyHUD = mock_hud,
    IsValid = function(self) return self.valid end,
    ConsoleCommand = function(self, cmd, write_to_log)
        executed_cmds[#executed_cmds + 1] = { via = "pc", cmd = cmd }
    end,
}

local mock_kismet = {
    IsValid = function() return true end,
    ExecuteConsoleCommand = function(self, world_ctx, cmd, pc, write_to_log)
        if mock_kismet_mode == "3arg" then
            executed_cmds[#executed_cmds + 1] = { via = "kismet3", cmd = cmd }
        elseif mock_kismet_mode == "4arg" then
            if write_to_log == nil then
                error("Missing 4th argument")
            end
            executed_cmds[#executed_cmds + 1] = { via = "kismet4", cmd = cmd }
        else
            error("Kismet unavailable")
        end
    end,
}

local mock_gs = {
    IsValid = function() return true end,
    GetWorldDeltaSeconds = function(self, ctx)
        return mock_dt
    end,
}

function StaticFindObject(path)
    if path == "/Script/Engine.Default__KismetSystemLibrary" then
        return mock_kismet
    elseif path == "/Script/Engine.Default__GameplayStatics" then
        return mock_gs
    end
    return nil
end

function FindFirstOf(cls)
    if cls == "PlayerController" then
        return mock_pc
    end
    return nil
end

function ExecuteInGameThread(fn)
    fn()
end

function ExecuteWithDelay(ms, fn)
    fn()
end

function LoopAsync(ms, fn)
    active_loops[#active_loops + 1] = { ms = ms, fn = fn }
end

function RegisterHook(path, fn)
    registered_hooks[path] = fn
end

function NotifyOnNewObject(path, fn)
    notify_callbacks[path] = fn
end

function RegisterKeyBind(key, mods_or_fn, maybe_fn)
    if type(mods_or_fn) == "function" then
        registered_keybinds[key] = { mods = {}, fn = mods_or_fn }
    else
        registered_keybinds[key] = { mods = mods_or_fn, fn = maybe_fn }
    end
end

-- Suppress noisy prints during tests unless VERBOSE=1
local orig_print = print
if os.getenv("VERBOSE") ~= "1" then
    print = function() end
end

-- ============================================================================
-- Test 1: Config & Profiles Integrity
-- ============================================================================
local Config = dofile(mod_root .. "config.lua")
local Profiles = require("profiles")

assert_eq(Config.default_profile, "r7_3700x_rtx5070", "Default profile is r7_3700x_rtx5070")
assert_eq(Config.dynamic_scaler.target_fps, 100, "Default scaler target_fps is 100")
assert_true(Profiles.get("r7_3700x_rtx5070") ~= nil, "r7_3700x_rtx5070 profile exists")
assert_true(Profiles.get("balanced") ~= nil, "balanced profile exists")
assert_true(Profiles.get("rt_optimized") ~= nil, "rt_optimized profile exists")
assert_true(Profiles.get("high_fps") ~= nil, "high_fps profile exists")
assert_true(Profiles.get("stutter_only") ~= nil, "stutter_only profile exists")
assert_eq(Profiles.next_name("r7_3700x_rtx5070"), "balanced", "Cycle r7_3700x_rtx5070 -> balanced")
assert_eq(Profiles.next_name("balanced"), "rt_optimized", "Cycle balanced -> rt_optimized")
assert_eq(Profiles.next_name("stutter_only"), "r7_3700x_rtx5070", "Cycle wraps around to r7_3700x_rtx5070")

-- Ensure no UE5-only CVars exist in runtime profiles
for pname, pdef in pairs(Profiles.DEFINITIONS) do
    for _, pair in ipairs(pdef.cvars) do
        assert_true(not pair[1]:match("^r%.Lumen"), pname .. " has no UE5 Lumen CVars")
        assert_true(not pair[1]:match("^r%.Nanite"), pname .. " has no UE5 Nanite CVars")
    end
end

-- ============================================================================
-- Test 2: CVarEngine Execution, Caching, Deduplication & Fallbacks
-- ============================================================================
local CVarEngine = require("cvar_engine")
CVarEngine.reset_for_tests()
executed_cmds = {}

local count1 = CVarEngine.apply_batch({
    { "r.VolumetricFog.GridPixelSize", 12 },
    { "r.SceneColorFringeQuality", 0 },
}, { on_game_thread = true })
assert_eq(count1, 2, "First batch applies 2 CVars")
assert_eq(#executed_cmds, 2, "2 commands executed via Kismet 3-arg")
assert_eq(executed_cmds[1].via, "kismet3", "Uses 3-arg Kismet signature first")

-- Re-applying identical values without force should be deduplicated (0 commands)
local count2 = CVarEngine.apply_batch({
    { "r.VolumetricFog.GridPixelSize", 12 },
    { "r.SceneColorFringeQuality", 0 },
}, { on_game_thread = true })
assert_eq(count2, 0, "Identical CVars deduplicated without force")
assert_eq(#executed_cmds, 2, "No redundant commands sent")

-- Re-applying with force=true sends commands again
local count3 = CVarEngine.apply_batch({
    { "r.VolumetricFog.GridPixelSize", 12 },
}, { force = true, on_game_thread = true })
assert_eq(count3, 1, "Forced batch re-applies CVar")

-- Test 4-arg fallback
mock_kismet_mode = "4arg"
CVarEngine.invalidate_cache()
executed_cmds = {}
CVarEngine.apply_batch({ { "r.MaxAnisotropy", 16 } }, { on_game_thread = true })
assert_eq(executed_cmds[1].via, "kismet4", "Falls back cleanly to 4-arg Kismet signature")

-- Test PlayerController:ConsoleCommand fallback
mock_kismet_mode = "pc_fallback"
CVarEngine.invalidate_cache()
executed_cmds = {}
CVarEngine.apply_batch({ { "r.MaxAnisotropy", 16 } }, { on_game_thread = true })
assert_eq(executed_cmds[1].via, "pc", "Falls back cleanly to PlayerController:ConsoleCommand")

-- Restore 3-arg mode & test queueing when PlayerController is invalid
mock_kismet_mode = "3arg"
CVarEngine.reset_for_tests()
mock_pc.valid = false
executed_cmds = {}
CVarEngine.execute_raw("stat fps", true)
assert_eq(#executed_cmds, 0, "Command queued when PlayerController invalid")
mock_pc.valid = true
local flushed = CVarEngine.flush_pending(true)
assert_eq(flushed, 1, "Queued command flushed once PlayerController becomes valid")
assert_eq(#executed_cmds, 1, "Flushed command executed")

-- ============================================================================
-- Test 3: DynamicScaler Hysteresis, Spike Rejection & Tier Transitions
-- ============================================================================
local DynamicScaler = require("dynamic_scaler")
CVarEngine.reset_for_tests()
executed_cmds = {}

local rt_state = true
local scaler = DynamicScaler.new({
    dynamic_scaler = {
        enabled = true,
        target_fps = 60,
        downgrade_threshold_fps = 54,
        upgrade_threshold_fps = 63,
        sample_poll_ms = 250,
        evaluation_interval_ms = 1000,
        consecutive_samples_to_step = 3,
        ema_alpha = 0.5,
        adjust_volumetric_fog = true,
        adjust_shadows = true,
        adjust_rt_reflections = true,
        adjust_lod = true,
    },
}, Profiles, CVarEngine, {
    get_rt_enabled = function() return rt_state end,
})

assert_eq(scaler.current_tier, 0, "Scaler starts at Tier 0")

-- Loading screen spike (dt = 0.500s -> 2 FPS) must be ignored
for _ = 1, 20 do
    scaler:ingest_sample(0.500, 250, true)
end
assert_eq(scaler.current_tier, 0, "Loading/pause spikes (>250ms) ignored by scaler")

-- Sustained 45 FPS (dt = 0.0222s) for 3 evaluation intervals (12 polls @ 250ms) -> Tier 1
for _ = 1, 12 do
    scaler:ingest_sample(1.0 / 45.0, 250, true)
end
assert_eq(scaler.current_tier, 1, "Sustained 45 FPS steps down to Tier 1")

-- Deadband 58 FPS (between 54 and 63) must NOT change tier
for _ = 1, 20 do
    scaler:ingest_sample(1.0 / 58.0, 250, true)
end
assert_eq(scaler.current_tier, 1, "FPS inside deadband holds Tier 1 without oscillation")

-- Sustained 75 FPS recovers back up to Tier 0
for _ = 1, 16 do
    scaler:ingest_sample(1.0 / 75.0, 250, true)
end
assert_eq(scaler.current_tier, 0, "Sustained 75 FPS recovers back to Tier 0")

-- Verify RT CVars were included when rt_state=true
local saw_rt_cvar = false
for _, item in ipairs(executed_cmds) do
    if item.cmd:match("^r%.RayTracing%.Reflections%.ScreenPercentage") then
        saw_rt_cvar = true
        break
    end
end
assert_true(saw_rt_cvar, "Dynamic scaler adjusts RT reflections when RT is enabled")

-- ============================================================================
-- Test 4: Full main.lua Boot, Hooks, Hotkeys & Hot-Reload Safety
-- ============================================================================
CVarEngine.reset_for_tests()
executed_cmds = {}
registered_hooks = {}
registered_keybinds = {}
notify_callbacks = {}
active_loops = {}

dofile(mod_root .. "Scripts/main.lua")

assert_true(registered_hooks["/Script/Engine.PlayerController:ClientRestart"] ~= nil, "ClientRestart hook registered")
assert_true(notify_callbacks["/Script/Engine.PlayerController"] ~= nil, "PlayerController spawn notifier registered")
assert_true(registered_keybinds[Key.F5] ~= nil, "Ctrl+F5 reapply hotkey bound")
assert_true(registered_keybinds[Key.F6] ~= nil, "Ctrl+F6 cycle profile hotkey bound")
assert_true(registered_keybinds[Key.F7] ~= nil, "Ctrl+F7 RT toggle hotkey bound")
assert_true(registered_keybinds[Key.F8] ~= nil, "Ctrl+F8 dynamic scaler hotkey bound")
assert_true(registered_keybinds[Key.F9] ~= nil, "Ctrl+F9 perf overlay hotkey bound")
assert_true(#executed_cmds > 20, "Initial profile applied >20 CVars on startup")

local saw_max_fps_100 = false
local saw_dlss_auto_exp = false
local saw_dlss_sharp_zero = false
for _, item in ipairs(executed_cmds) do
    if item.cmd == "t.MaxFPS 100" then
        saw_max_fps_100 = true
    elseif item.cmd == "r.NGX.DLSS.AutoExposure 1" then
        saw_dlss_auto_exp = true
    elseif item.cmd == "r.NGX.DLSS.Sharpness 0" then
        saw_dlss_sharp_zero = true
    end
end
assert_true(saw_max_fps_100, "Custom CVar t.MaxFPS 100 applied on startup")
assert_true(saw_dlss_auto_exp, "UE4 DLSS AutoExposure anti-ghosting CVar applied on startup")
assert_true(saw_dlss_sharp_zero, "UE4 DLSS legacy Sharpness=0 CVar applied on startup")

-- Test cycling profile via Ctrl+F6 (r7_3700x_rtx5070 -> balanced -> rt_optimized)
registered_keybinds[Key.F6].fn()
executed_cmds = {}
registered_keybinds[Key.F6].fn()
local saw_rt_on = false
for _, item in ipairs(executed_cmds) do
    if item.cmd == "r.RayTracing.Reflections 1" then
        saw_rt_on = true
        break
    end
end
assert_true(saw_rt_on, "Ctrl+F6 twice switches r7_3700x_rtx5070 -> balanced -> rt_optimized")

-- Test toggling overlay via Ctrl+F9
executed_cmds = {}
registered_keybinds[Key.F9].fn()
assert_eq(#executed_cmds, 2, "Ctrl+F9 toggles stat fps and stat unit")

-- Test QoL hotkeys (Ctrl+F10 HUD toggle & Ctrl+F11 reduced rain/VFX particles)
assert_true(registered_keybinds[Key.F10] ~= nil, "Ctrl+F10 HUD toggle hotkey bound")
assert_true(registered_keybinds[Key.F11] ~= nil, "Ctrl+F11 reduced particles hotkey bound")
assert_eq(mock_hud.bShowHUD, true, "HUD starts visible")
registered_keybinds[Key.F10].fn()
assert_eq(mock_hud.bShowHUD, false, "Ctrl+F10 hides HUD via MyHUD.bShowHUD")
registered_keybinds[Key.F10].fn()
assert_eq(mock_hud.bShowHUD, true, "Second Ctrl+F10 restores HUD visibility")

executed_cmds = {}
registered_keybinds[Key.F11].fn()
local saw_reduced_emitter = false
for _, item in ipairs(executed_cmds) do
    if item.cmd == "r.EmitterSpawnRateScale 0.4" then
        saw_reduced_emitter = true
        break
    end
end
assert_true(saw_reduced_emitter, "Ctrl+F11 reduces rain & VFX particle spawn rate to 0.4")

-- Test QoL module custom FOV + vignette + DoF overrides
local QoL = require("qol_tweaks")
CVarEngine.reset_for_tests()
executed_cmds = {}
local qol_custom = QoL.new({
    qol = {
        custom_fov = 100,
        disable_vignette = true,
        disable_depth_of_field = true,
        disable_bloom = false,
        reduce_rain_particles = true,
    },
}, CVarEngine)
qol_custom:apply_all({ force = true, on_game_thread = true })
local saw_fov = false
local saw_vignette = false
local saw_dof_off = false
for _, item in ipairs(executed_cmds) do
    if item.cmd == "fov 100" then saw_fov = true end
    if item.cmd == "r.Tonemapper.Quality 3" then saw_vignette = true end
    if item.cmd == "r.DepthOfFieldQuality 0" then saw_dof_off = true end
end
assert_true(saw_fov, "QoL applies custom_fov = 100")
assert_true(saw_vignette, "QoL disable_vignette sets r.Tonemapper.Quality 3")
assert_true(saw_dof_off, "QoL disable_depth_of_field sets r.DepthOfFieldQuality 0")

-- Test hot-reload cleanup
assert_true(type(_G.__GWT_PERF_OPTIMIZER_CLEANUP) == "function", "Hot-reload cleanup registered")
dofile(mod_root .. "Scripts/main.lua")
assert_true(type(_G.__GWT_PERF_OPTIMIZER_CLEANUP) == "function", "Hot-reload succeeded cleanly")

-- Summary
print = orig_print
print(string.format("Lua Test Suite Summary: %d passed, %d failed", passed, failed))
if failed > 0 then
    os.exit(1)
end
