-- ============================================================================
-- GWT_PerfOptimizer - Quality of Life (QoL) Runtime Module
--
-- Features (all toggleable in config.lua):
--   - Custom Field of View override (applied cleanly across level loads)
--   - Optional vignette / chromatic aberration / DoF / bloom overrides
--   - Rain & heavy particle overdraw reduction toggle (Ctrl+F11)
--   - Clean HUD visibility toggle for screenshots/immersion (Ctrl+F10)
-- ============================================================================

local QoL = {}

function QoL.new(config, cvar_engine)
    local self = {
        cfg = config.qol or {},
        cvar_engine = cvar_engine,
        reduced_particles_active = (config.qol and config.qol.reduce_rain_particles) == true,
        hud_hidden = false,
        verbose = config.verbose_logging == true,
    }

    local function log(msg)
        print("[GWT_PerfOptimizer][QoL] " .. tostring(msg) .. "\n")
    end

    function self:apply_all(opts)
        opts = opts or {}
        local on_gt = opts.on_game_thread == true
        local force = opts.force == true
        local batch = {}

        if self.cfg.disable_vignette == true then
            batch[#batch + 1] = { "r.Tonemapper.Quality", 3 }
        end

        if self.cfg.disable_depth_of_field == true then
            batch[#batch + 1] = { "r.DepthOfFieldQuality", 0 }
        end

        if self.cfg.disable_bloom == true then
            batch[#batch + 1] = { "r.BloomQuality", 0 }
        end

        if self.reduced_particles_active then
            batch[#batch + 1] = { "r.EmitterSpawnRateScale", 0.4 }
            batch[#batch + 1] = { "fx.Niagara.QualityLevel", 1 }
            batch[#batch + 1] = { "fx.MaxCPUParticlesPerEmitter", 128 }
        end

        if #batch > 0 then
            self.cvar_engine.apply_batch(batch, {
                force = force,
                on_game_thread = on_gt,
                label = "QoL Overrides",
            })
        end

        -- Apply custom FOV if configured (valid range 60..130; 0 = game default)
        local fov = tonumber(self.cfg.custom_fov) or 0
        if fov >= 60 and fov <= 130 then
            self.cvar_engine.execute_raw(string.format("fov %d", math.floor(fov + 0.5)), on_gt)
        end
    end

    function self:toggle_reduced_particles(on_game_thread)
        self.reduced_particles_active = not self.reduced_particles_active
        local batch
        if self.reduced_particles_active then
            batch = {
                { "r.EmitterSpawnRateScale", 0.4 },
                { "fx.Niagara.QualityLevel", 1 },
                { "fx.MaxCPUParticlesPerEmitter", 128 },
            }
        else
            batch = {
                { "r.EmitterSpawnRateScale", 0.85 },
                { "fx.Niagara.QualityLevel", 2 },
                { "fx.MaxCPUParticlesPerEmitter", 256 },
            }
        end
        self.cvar_engine.apply_batch(batch, {
            force = true,
            on_game_thread = on_game_thread == true,
            label = self.reduced_particles_active and "Reduced Rain/VFX Particles ON" or "Reduced Rain/VFX Particles OFF",
        })
        log("Rain / Heavy Particle Reduction -> " .. (self.reduced_particles_active and "ON" or "OFF"))
        return self.reduced_particles_active
    end

    function self:toggle_hud(already_on_game_thread)
        local function do_toggle()
            local pc = self.cvar_engine.get_player_controller()
            if not pc then
                log("Cannot toggle HUD: PlayerController not ready.")
                return
            end
            local ok, toggled = pcall(function()
                local hud = pc.MyHUD
                if hud and hud:IsValid() then
                    local currently_shown = hud.bShowHUD
                    hud.bShowHUD = not currently_shown
                    self.hud_hidden = not hud.bShowHUD
                    return true
                end
                return false
            end)
            if ok and toggled then
                log("HUD -> " .. (self.hud_hidden and "HIDDEN" or "VISIBLE"))
            else
                -- Fallback via standard UE4 console command
                self.hud_hidden = not self.hud_hidden
                self.cvar_engine.execute_raw("show HUD", true)
                log("HUD toggled via console fallback -> " .. (self.hud_hidden and "HIDDEN" or "VISIBLE"))
            end
        end

        if already_on_game_thread or type(ExecuteInGameThread) ~= "function" then
            do_toggle()
        else
            ExecuteInGameThread(do_toggle)
        end
        return self.hud_hidden
    end

    return self
end

return QoL
