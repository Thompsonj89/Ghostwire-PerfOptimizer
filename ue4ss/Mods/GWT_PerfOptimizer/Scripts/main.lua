-- ============================================================================
-- Ghostwire: Tokyo - Performance & Stutter Fix Mod (GWT_PerfOptimizer)
-- UE4SS Lua Runtime Entry Point
--
-- Features:
--   - Applies tuned UE4 runtime CVar profiles on startup & every level load
--   - Prevents Ghostwire menus/cutscenes from resetting optimization CVars
--   - Live hotkeys to cycle profiles, toggle RT reflections, toggle dynamic
--     FPS-aware quality scaling, and toggle UE4's built-in FPS/frametime overlay
--   - Zero per-frame hooks; hot-reload safe
-- ============================================================================

local MOD_VERSION = "1.1.0"

-- Resolve mod base directory so require() works cleanly across UE4SS v2 and v3
local function get_script_dir()
    local info = debug.getinfo(1, "S")
    local src = info and info.source or ""
    if src:sub(1, 1) == "@" then
        src = src:sub(2)
    end
    return src:match("^(.*[/\\])") or "./"
end

local script_dir = get_script_dir()
local mod_root = script_dir:gsub("[/\\]Scripts[/\\]?$", "/")
package.path = script_dir .. "?.lua;" .. mod_root .. "?.lua;" .. package.path

-- Stop any previous instance cleanly if UE4SS hot-reloaded this script
if _G.__GWT_PERF_OPTIMIZER_CLEANUP then
    pcall(_G.__GWT_PERF_OPTIMIZER_CLEANUP)
    _G.__GWT_PERF_OPTIMIZER_CLEANUP = nil
end

local Config = dofile(mod_root .. "config.lua")
local Profiles = require("profiles")
local CVarEngine = require("cvar_engine")
local DynamicScaler = require("dynamic_scaler")
local QoL = require("qol_tweaks")

CVarEngine.set_verbose(Config.verbose_logging == true)

local function log(msg)
    print(string.format("[GWT_PerfOptimizer v%s] %s\n", MOD_VERSION, tostring(msg)))
end

-- Runtime state
local active_profile_name = Profiles.get(Config.default_profile) and Config.default_profile or "balanced"
local active_profile = Profiles.get(active_profile_name)
local rt_reflections_enabled = active_profile.rt_enabled == true
local perf_overlay_enabled = false
local restart_hook_registered = false
local mod_stopped = false

local scaler = DynamicScaler.new(Config, Profiles, CVarEngine, {
    get_rt_enabled = function()
        return rt_reflections_enabled
    end,
})
local qol = QoL.new(Config, CVarEngine)

local function apply_active_profile(opts)
    opts = opts or {}
    local prof = Profiles.get(active_profile_name)
    if not prof then
        log("ERROR: Unknown profile '" .. tostring(active_profile_name) .. "', falling back to 'balanced'.")
        active_profile_name = "balanced"
        prof = Profiles.get("balanced")
    end
    active_profile = prof
    rt_reflections_enabled = prof.rt_enabled == true

    CVarEngine.apply_batch(prof.cvars, {
        force = opts.force == true,
        on_game_thread = opts.on_game_thread == true,
        label = prof.label,
    })

    qol:apply_all({
        force = opts.force == true,
        on_game_thread = opts.on_game_thread == true,
    })

    if type(Config.custom_cvars) == "table" and #Config.custom_cvars > 0 then
        CVarEngine.apply_batch(Config.custom_cvars, {
            force = opts.force == true,
            on_game_thread = opts.on_game_thread == true,
            label = "User Custom CVars",
        })
    end

    if scaler.enabled and scaler.current_tier > 0 then
        scaler:apply_tier(scaler.current_tier, {
            force = true,
            on_game_thread = opts.on_game_thread == true,
        })
    end
end

local function schedule_reapply(reason)
    local delay_ms = math.max(100, Config.reapply_delay_ms or 1500)
    if type(ExecuteWithDelay) == "function" then
        ExecuteWithDelay(delay_ms, function()
            if mod_stopped then return end
            CVarEngine.invalidate_cache()
            CVarEngine.flush_pending(false)
            apply_active_profile({ force = true, on_game_thread = false })
            if Config.verbose_logging then
                log("Re-applied profile after " .. tostring(reason) .. ".")
            end
        end)
    else
        CVarEngine.invalidate_cache()
        apply_active_profile({ force = true, on_game_thread = true })
    end
end

local function try_register_level_hook()
    if restart_hook_registered or not Config.reapply_on_level_load then
        return
    end
    if type(RegisterHook) ~= "function" then
        return
    end
    local ok = pcall(RegisterHook, "/Script/Engine.PlayerController:ClientRestart", function(Context)
        if mod_stopped then return end
        local pc = Context and Context:get() or nil
        if pc then
            CVarEngine.set_player_controller(pc)
        end
        schedule_reapply("ClientRestart / level load")
    end)
    if ok then
        restart_hook_registered = true
        log("Registered level-load hook (PlayerController:ClientRestart).")
    end
end

-- Helper to resolve UE4SS Key / ModifierKey enums safely
local function bind_hotkey(binding, callback, description)
    if type(binding) ~= "table" or not binding.key then
        return
    end
    if type(RegisterKeyBind) ~= "function" or type(Key) ~= "table" then
        return
    end
    local key_val = Key[binding.key]
    if not key_val then
        log("WARNING: Unknown hotkey '" .. tostring(binding.key) .. "' for " .. description)
        return
    end

    local mods = {}
    if type(binding.modifiers) == "table" and type(ModifierKey) == "table" then
        for _, mod_name in ipairs(binding.modifiers) do
            local mod_val = ModifierKey[mod_name]
            if mod_val then
                mods[#mods + 1] = mod_val
            end
        end
    end

    local wrapped = function()
        if mod_stopped then return end
        callback()
    end

    local ok
    if #mods > 0 then
        ok = pcall(RegisterKeyBind, key_val, mods, wrapped)
    else
        ok = pcall(RegisterKeyBind, key_val, wrapped)
    end

    if ok then
        local mod_str = #mods > 0 and (table.concat(binding.modifiers, "+") .. "+") or ""
        log(string.format("Hotkey bound: %s%s -> %s", mod_str, binding.key, description))
    end
end

-- ============================================================================
-- Initialization
-- ============================================================================

log("Loaded. Default profile: " .. active_profile_name)

-- Cache new PlayerController instances automatically & apply profile on spawn
if type(NotifyOnNewObject) == "function" then
    NotifyOnNewObject("/Script/Engine.PlayerController", function(NewPC)
        if mod_stopped then return end
        CVarEngine.set_player_controller(NewPC)
        try_register_level_hook()
        schedule_reapply("PlayerController spawn")
    end)
end

-- Attempt early hook registration (in case game is already loaded on hot-reload)
try_register_level_hook()

-- Initial delayed application for hot-reload or already-active session
schedule_reapply("initial startup")

-- Register hotkeys
if type(Config.hotkeys) == "table" then
    bind_hotkey(Config.hotkeys.reapply_now, function()
        CVarEngine.invalidate_cache()
        apply_active_profile({ force = true, on_game_thread = false })
        log("Manual re-apply triggered (" .. active_profile.label .. ").")
    end, "Re-apply active profile")

    bind_hotkey(Config.hotkeys.cycle_profile, function()
        active_profile_name = Profiles.next_name(active_profile_name)
        scaler:reset_to_baseline({ on_game_thread = false })
        CVarEngine.invalidate_cache()
        apply_active_profile({ force = true, on_game_thread = false })
        log("Switched profile -> " .. active_profile.label)
    end, "Cycle performance profile")

    bind_hotkey(Config.hotkeys.toggle_rt_reflections, function()
        rt_reflections_enabled = not rt_reflections_enabled
        local bundle = rt_reflections_enabled and Profiles.RT_TOGGLE.on or Profiles.RT_TOGGLE.off
        CVarEngine.apply_batch(bundle, {
            force = true,
            on_game_thread = false,
            label = rt_reflections_enabled and "RT Reflections ON (Optimized)" or "RT Reflections OFF (SSR)",
        })
        log("RT Reflections toggled -> " .. (rt_reflections_enabled and "ON" or "OFF"))
    end, "Toggle optimized RT reflections")

    bind_hotkey(Config.hotkeys.toggle_dynamic_scaler, function()
        scaler:toggle({ on_game_thread = false })
    end, "Toggle dynamic FPS scaler")

    bind_hotkey(Config.hotkeys.toggle_perf_overlay, function()
        perf_overlay_enabled = not perf_overlay_enabled
        CVarEngine.execute_raw("stat fps", false)
        CVarEngine.execute_raw("stat unit", false)
        log("Performance overlay -> " .. (perf_overlay_enabled and "ON" or "OFF"))
    end, "Toggle FPS & frame-time overlay")

    bind_hotkey(Config.hotkeys.toggle_hud, function()
        qol:toggle_hud(false)
    end, "Toggle HUD visibility")

    bind_hotkey(Config.hotkeys.toggle_reduced_particles, function()
        qol:toggle_reduced_particles(false)
    end, "Toggle reduced rain & VFX particles")
end

-- Start dynamic scaler loop if enabled in config
if scaler.enabled then
    scaler:start_loop()
end

-- Optional periodic re-enforcement loop
if type(Config.periodic_enforce_interval_ms) == "number"
    and Config.periodic_enforce_interval_ms >= 5000
    and type(LoopAsync) == "function"
then
    LoopAsync(Config.periodic_enforce_interval_ms, function()
        if mod_stopped then
            return true
        end
        apply_active_profile({ force = true, on_game_thread = false })
        return false
    end)
    log(string.format("Periodic CVar enforcement enabled (%d ms).", Config.periodic_enforce_interval_ms))
end

-- Register cleanup handler for clean UE4SS hot-reloads
_G.__GWT_PERF_OPTIMIZER_CLEANUP = function()
    mod_stopped = true
    scaler:stop()
end
