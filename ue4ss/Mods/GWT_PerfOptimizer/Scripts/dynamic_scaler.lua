-- ============================================================================
-- GWT_PerfOptimizer - Dynamic FPS-Aware Quality Scaler
--
-- Polls UGameplayStatics::GetWorldDeltaSeconds at a low frequency (default 4 Hz),
-- maintains an EMA of frame time, ignores loading/pause spikes, and smoothly
-- steps between 4 stutter-free quality tiers using hysteresis.
-- ============================================================================

local DynamicScaler = {}

local MAX_TIER = 3
local MIN_TIER = 0
-- Ignore frame times outside [2ms, 250ms] (menu pauses, loading hitches, alt-tab)
local MIN_VALID_DT = 0.002
local MAX_VALID_DT = 0.250

function DynamicScaler.new(config, profiles, cvar_engine, state_accessor)
    local self = {
        cfg = config.dynamic_scaler or {},
        profiles = profiles,
        cvar_engine = cvar_engine,
        get_rt_enabled = state_accessor.get_rt_enabled,
        enabled = (config.dynamic_scaler and config.dynamic_scaler.enabled) == true,
        current_tier = MIN_TIER,
        ema_dt = nil,
        low_streak = 0,
        high_streak = 0,
        elapsed_since_eval_ms = 0,
        stop_requested = false,
        loop_running = false,
        verbose = config.verbose_logging == true,
    }

    local function log(msg)
        print("[GWT_PerfOptimizer][Scaler] " .. tostring(msg) .. "\n")
    end

    local function log_debug(msg)
        if self.verbose then
            log(msg)
        end
    end

    local function build_tier_cvars(tier_index)
        local tier = self.profiles.DYNAMIC_TIERS[tier_index]
        if not tier then
            return {}
        end
        local batch = {}
        local function append_group(list)
            if type(list) ~= "table" then return end
            for _, item in ipairs(list) do
                batch[#batch + 1] = { item[1], item[2] }
            end
        end

        if self.cfg.adjust_volumetric_fog ~= false then
            append_group(tier.volumetric_fog)
        end
        if self.cfg.adjust_shadows ~= false then
            append_group(tier.shadows)
        end
        if self.cfg.adjust_rt_reflections ~= false and self.get_rt_enabled() then
            append_group(tier.rt_reflections)
        end
        if self.cfg.adjust_lod ~= false then
            append_group(tier.lod)
        end
        return batch
    end

    function self:apply_tier(tier_index, opts)
        tier_index = math.max(MIN_TIER, math.min(MAX_TIER, tier_index))
        self.current_tier = tier_index
        local tier = self.profiles.DYNAMIC_TIERS[tier_index]
        local cvars = build_tier_cvars(tier_index)
        self.cvar_engine.apply_batch(cvars, {
            force = opts and opts.force == true,
            on_game_thread = opts and opts.on_game_thread == true,
            label = "Dynamic " .. (tier and tier.name or tostring(tier_index)),
        })
    end

    function self:reset_to_baseline(opts)
        self.low_streak = 0
        self.high_streak = 0
        self.ema_dt = nil
        if self.current_tier ~= MIN_TIER then
            self:apply_tier(MIN_TIER, opts)
        end
    end

    function self:set_enabled(flag, opts)
        local new_state = flag == true
        if self.enabled == new_state then
            return self.enabled
        end
        self.enabled = new_state
        if not self.enabled then
            self:reset_to_baseline(opts)
            log("Dynamic scaling DISABLED (restored baseline tier).")
        else
            self.low_streak = 0
            self.high_streak = 0
            self.ema_dt = nil
            log(string.format(
                "Dynamic scaling ENABLED (target=%d FPS, down<%d, up>%d).",
                self.cfg.target_fps or 60,
                self.cfg.downgrade_threshold_fps or 54,
                self.cfg.upgrade_threshold_fps or 63
            ))
            self:start_loop()
        end
        return self.enabled
    end

    function self:toggle(opts)
        return self:set_enabled(not self.enabled, opts)
    end

    -- Pure evaluation function (also directly unit-testable without UE4SS timers)
    function self:ingest_sample(dt, elapsed_ms, on_game_thread)
        if not self.enabled then
            return false
        end
        if type(dt) ~= "number" or dt < MIN_VALID_DT or dt > MAX_VALID_DT then
            return false
        end

        local alpha = self.cfg.ema_alpha or 0.25
        if self.ema_dt == nil then
            self.ema_dt = dt
        else
            self.ema_dt = alpha * dt + (1.0 - alpha) * self.ema_dt
        end

        self.elapsed_since_eval_ms = self.elapsed_since_eval_ms + (elapsed_ms or 250)
        local eval_interval = self.cfg.evaluation_interval_ms or 1000
        if self.elapsed_since_eval_ms < eval_interval then
            return false
        end
        self.elapsed_since_eval_ms = 0

        local ema_fps = 1.0 / self.ema_dt
        local down_thresh = self.cfg.downgrade_threshold_fps or 54
        local up_thresh = self.cfg.upgrade_threshold_fps or 63
        local needed = self.cfg.consecutive_samples_to_step or 3

        log_debug(string.format(
            "EMA FPS=%.1f | Tier=%d | low=%d high=%d",
            ema_fps, self.current_tier, self.low_streak, self.high_streak
        ))

        if ema_fps < down_thresh then
            self.low_streak = self.low_streak + 1
            self.high_streak = 0
            if self.low_streak >= needed and self.current_tier < MAX_TIER then
                self.low_streak = 0
                local next_tier = self.current_tier + 1
                log(string.format("FPS %.1f < %d -> stepping down to Tier %d.", ema_fps, down_thresh, next_tier))
                self:apply_tier(next_tier, { on_game_thread = on_game_thread })
                return true
            end
        elseif ema_fps > up_thresh then
            self.high_streak = self.high_streak + 1
            self.low_streak = 0
            if self.high_streak >= needed and self.current_tier > MIN_TIER then
                self.high_streak = 0
                local next_tier = self.current_tier - 1
                log(string.format("FPS %.1f > %d -> stepping up to Tier %d.", ema_fps, up_thresh, next_tier))
                self:apply_tier(next_tier, { on_game_thread = on_game_thread })
                return true
            end
        else
            -- Inside hysteresis deadband: decay streaks cleanly
            self.low_streak = 0
            self.high_streak = 0
        end

        return false
    end

    function self:start_loop()
        if self.loop_running or type(LoopAsync) ~= "function" then
            return
        end
        self.stop_requested = false
        self.loop_running = true
        local poll_ms = math.max(100, self.cfg.sample_poll_ms or 250)

        LoopAsync(poll_ms, function()
            if self.stop_requested or not self.enabled then
                self.loop_running = false
                return true -- stop LoopAsync
            end
            if type(ExecuteInGameThread) == "function" then
                ExecuteInGameThread(function()
                    if not self.enabled or self.stop_requested then
                        return
                    end
                    local dt = self.cvar_engine.get_world_delta_seconds()
                    if dt then
                        self:ingest_sample(dt, poll_ms, true)
                    end
                end)
            end
            return false -- continue loop
        end)
    end

    function self:stop()
        self.stop_requested = true
        self.enabled = false
    end

    return self
end

return DynamicScaler
