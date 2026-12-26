-- ============================================================================
-- GWT_PerfOptimizer - Safe Game-Thread Console Variable Engine
--
-- Performance & stability guarantees:
--   1. Never calls FindFirstOf/FindAllOf in hot loops (caches KismetSystemLibrary
--      and PlayerController objects; only refreshes on invalidation).
--   2. Runs UE4 reflection calls on the Game Thread via ExecuteInGameThread.
--   3. Deduplicates unchanged CVar writes unless force=true.
--   4. Supports both UE4.26/4.27 3-arg and 4-arg ExecuteConsoleCommand signatures,
--      plus PlayerController:ConsoleCommand fallback.
-- ============================================================================

local CVarEngine = {}

local cached_kismet = nil
local cached_gameplay_statics = nil
local cached_pc = nil
local applied_cache = {}
local pending_commands = {}
local verbose = false

local function log_info(msg)
    print("[GWT_PerfOptimizer] " .. tostring(msg) .. "\n")
end

local function log_verbose(msg)
    if verbose then
        print("[GWT_PerfOptimizer][DEBUG] " .. tostring(msg) .. "\n")
    end
end

local function is_valid_uobject(obj)
    if obj == nil then
        return false
    end
    local ok, valid = pcall(function()
        return obj:IsValid()
    end)
    return ok and valid == true
end

function CVarEngine.set_verbose(flag)
    verbose = flag == true
end

function CVarEngine.set_player_controller(pc)
    if is_valid_uobject(pc) then
        cached_pc = pc
        log_verbose("Cached PlayerController updated.")
    end
end

function CVarEngine.invalidate_cache()
    applied_cache = {}
end

function CVarEngine.get_kismet_system_library()
    if is_valid_uobject(cached_kismet) then
        return cached_kismet
    end
    if type(StaticFindObject) == "function" then
        local ok, obj = pcall(StaticFindObject, "/Script/Engine.Default__KismetSystemLibrary")
        if ok and is_valid_uobject(obj) then
            cached_kismet = obj
            return cached_kismet
        end
    end
    if type(FindFirstOf) == "function" then
        local ok, obj = pcall(FindFirstOf, "KismetSystemLibrary")
        if ok and is_valid_uobject(obj) then
            cached_kismet = obj
            return cached_kismet
        end
    end
    return nil
end

function CVarEngine.get_gameplay_statics()
    if is_valid_uobject(cached_gameplay_statics) then
        return cached_gameplay_statics
    end
    if type(StaticFindObject) == "function" then
        local ok, obj = pcall(StaticFindObject, "/Script/Engine.Default__GameplayStatics")
        if ok and is_valid_uobject(obj) then
            cached_gameplay_statics = obj
            return cached_gameplay_statics
        end
    end
    return nil
end

function CVarEngine.get_player_controller()
    if is_valid_uobject(cached_pc) then
        return cached_pc
    end
    if type(FindFirstOf) == "function" then
        local ok, obj = pcall(FindFirstOf, "PlayerController")
        if ok and is_valid_uobject(obj) then
            cached_pc = obj
            return cached_pc
        end
    end
    return nil
end

function CVarEngine.get_world_delta_seconds()
    local pc = CVarEngine.get_player_controller()
    if not pc then
        return nil
    end
    local gs = CVarEngine.get_gameplay_statics()
    if not gs then
        return nil
    end
    local ok, dt = pcall(function()
        return gs:GetWorldDeltaSeconds(pc)
    end)
    if ok and type(dt) == "number" then
        return dt
    end
    return nil
end

local function exec_single_command_on_game_thread(cmd)
    local pc = CVarEngine.get_player_controller()
    if not pc then
        return false
    end

    local kismet = CVarEngine.get_kismet_system_library()
    if kismet then
        -- Primary: UE4.26 / UE4.27 3-parameter signature
        local ok3 = pcall(function()
            kismet:ExecuteConsoleCommand(pc, cmd, pc)
        end)
        if ok3 then
            log_verbose("Exec (Kismet 3-arg): " .. cmd)
            return true
        end

        -- Fallback: 4-parameter signature (bWriteToLog)
        local ok4 = pcall(function()
            kismet:ExecuteConsoleCommand(pc, cmd, pc, false)
        end)
        if ok4 then
            log_verbose("Exec (Kismet 4-arg): " .. cmd)
            return true
        end
    end

    -- Fallback: direct APlayerController::ConsoleCommand
    local ok_pc = pcall(function()
        pc:ConsoleCommand(cmd, false)
    end)
    if ok_pc then
        log_verbose("Exec (PC): " .. cmd)
        return true
    end

    return false
end

local function run_on_game_thread(fn, already_on_game_thread)
    if already_on_game_thread or type(ExecuteInGameThread) ~= "function" then
        fn()
    else
        ExecuteInGameThread(fn)
    end
end

function CVarEngine.execute_raw(cmd, already_on_game_thread)
    run_on_game_thread(function()
        if not exec_single_command_on_game_thread(cmd) then
            pending_commands[#pending_commands + 1] = cmd
            log_verbose("Queued command (waiting for PlayerController): " .. cmd)
        end
    end, already_on_game_thread)
end

function CVarEngine.apply_batch(cvar_list, opts)
    opts = opts or {}
    local force = opts.force == true
    local already_on_gt = opts.on_game_thread == true

    if type(cvar_list) ~= "table" or #cvar_list == 0 then
        return 0
    end

    local cmds_to_run = {}
    for _, pair in ipairs(cvar_list) do
        local name = pair[1]
        local val = pair[2]
        if type(name) == "string" and val ~= nil then
            local val_str = tostring(val)
            if force or applied_cache[name] ~= val_str then
                cmds_to_run[#cmds_to_run + 1] = { name = name, val_str = val_str, cmd = name .. " " .. val_str }
            end
        end
    end

    if #cmds_to_run == 0 then
        return 0
    end

    local applied_count = 0
    run_on_game_thread(function()
        for _, item in ipairs(cmds_to_run) do
            if exec_single_command_on_game_thread(item.cmd) then
                applied_cache[item.name] = item.val_str
                applied_count = applied_count + 1
            else
                pending_commands[#pending_commands + 1] = item.cmd
            end
        end
        if applied_count > 0 and opts.label then
            log_info(string.format("Applied %d CVars (%s).", applied_count, opts.label))
        end
    end, already_on_gt)

    return applied_count
end

function CVarEngine.flush_pending(already_on_game_thread)
    if #pending_commands == 0 then
        return 0
    end
    local flushed = 0
    run_on_game_thread(function()
        local still_pending = {}
        for _, cmd in ipairs(pending_commands) do
            if exec_single_command_on_game_thread(cmd) then
                flushed = flushed + 1
            else
                still_pending[#still_pending + 1] = cmd
            end
        end
        pending_commands = still_pending
        if flushed > 0 then
            log_verbose(string.format("Flushed %d queued commands.", flushed))
        end
    end, already_on_game_thread)
    return flushed
end

function CVarEngine.get_applied_cache()
    return applied_cache
end

function CVarEngine.reset_for_tests()
    cached_kismet = nil
    cached_gameplay_statics = nil
    cached_pc = nil
    applied_cache = {}
    pending_commands = {}
    verbose = false
end

return CVarEngine
