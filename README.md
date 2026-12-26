# Ghostwire: Tokyo — Performance & Stutter Fix Mod (`GWT_PerfOptimizer`)

A hybrid **INI Configuration + UE4SS Lua Runtime** optimization mod for *Ghostwire: Tokyo* (Unreal Engine 4 / DX12) supporting **Steam**, **Epic Games Store**, and **Xbox / PC Game Pass**.

## What This Mod Does

1. **Reduces Traversal & Shader Compilation Stutter**
   - Enables UE4's asynchronous loading thread (`s.AsyncLoadingThreadEnabled=True`) and caps per-frame actor/component streaming time limits so moving through Shibuya doesn't hitch.
   - Configures DX12 PSO disk caching (`r.D3D12.PSO.DriverOptimizedDiskCache=1`, `r.ShaderPipelineCache.*`) and amortized CPU-to-GPU texture uploads.
   - Smooths garbage collection cadence (`gc.TimeBetweenPurgingPendingKillObjects=60.0`) to avoid periodic frame spikes.
2. **High FPS with Minimal Visual Loss (Mid-to-High-End PCs)**
   - **Volumetric Fog Optimization**: Tunes fog grid pixel size (`12`–`16`) with temporal reprojection — cuts heavy Shibuya fog cost by ~10–18% while preserving atmospheric look.
   - **Optimized Ray Tracing (`rt_optimized` preset)**: Enables BVH distance & angle culling (`r.RayTracing.Culling=3`), skips tracing rough matte surfaces (`MaxRoughness=0.45`), renders RT reflections at 65% denoised resolution, and disables secondary shadows/translucency inside reflections (~25–40% faster RT with virtually identical wet streets).
   - **Shadow & Post-Process Cleanup**: Caches whole-scene shadows, disables chromatic aberration (`r.SceneColorFringeQuality=0`), lens flare, and motion blur for a sharper image and free GPU headroom.
3. **UE4SS Lua Runtime Controller (`GWT_PerfOptimizer`)**
   - Re-applies your active CVar profile automatically after every level load (`PlayerController:ClientRestart`) so Ghostwire's menus or level transitions never silently revert optimizations.
   - **Zero per-frame hooks**: Caches `KismetSystemLibrary` and `PlayerController` references (never calls `FindFirstOf` in a loop).
   - **Optional Dynamic FPS Quality Scaler**: Polls `GetWorldDeltaSeconds` at 4 Hz with an EMA filter and hysteresis deadband to smoothly step volumetric fog, shadow distance, LOD bias, and RT reflection resolution down/up when FPS dips or recovers.
   - **Live In-Game Hotkeys** for switching profiles, toggling RT reflections, toggling dynamic scaling, and toggling UE4's FPS/frame-time graph.

---

## Presets Included

| Preset | Best For | Ray Tracing | Target |
| --- | --- | --- | --- |
| **`r7_3700x_rtx5070`** *(Default)* | Ryzen 7 3700X + RTX 5070 (12 GB VRAM) | Off by default (`Ctrl+F7` for optimized RT) | Locked 100 FPS — aggressive 8C/16T CPU draw-call relief with high GPU visuals (full-res SSR, 2048px shadows, 6 GB texture pool) |
| **`balanced`** | Mid-to-high-end PCs, crisp rasterized visuals | Off (Tuned SSR) | Smooth 60–120 FPS, minimal visual loss |
| **`rt_optimized`** | RTX 2070+ / 3000 / 4000 / 5000, RX 6800+ | On (Optimized) | Keep wet-street RT reflections with 25–40% less RT overhead |
| **`high_fps`** | 120–165 Hz monitors or mid-range GPUs | Off | Maximum smoothness with low visual compromise |
| **`stutter_only`** *(Lua profile)* | Players who want 100% vanilla graphics | In-game setting | Streaming & frame-pacing fixes only |

---

## Quick Installation (100% Script-Free Zip)

The release archive **`GWT_PerfOptimizer_v1.1.2_NexusFOMOD.zip`** contains **only plain-text `.ini`, `.lua`, `.xml`, `.nip`, `.txt`, and `.md` files** (zero executables or shell scripts) so browsers, SmartScreen, and antivirus scanners never block it.

### Option A: Vortex / Mod Organizer 2 (Nexus Mods FOMOD)
1. Install **`GWT_PerfOptimizer_v1.1.2_NexusFOMOD.zip`** in Vortex or MO2, pick your storefront (**Steam/Epic** or **Xbox/Game Pass**) and default UE4SS runtime profile in the FOMOD wizard, and **Deploy**.
2. Copy `Engine.ini` and `Scalability.ini` from `<GameRoot>\GWT_PerfOptimizer_Toolkit\configs\presets\<preset>\` (plus `configs\qol\Input.ini` for raw mouse input) into your `Saved Games` config folder below.

### Option B: Manual Copy (Under 60 Seconds, Zero Scripts)
1. Launch *Ghostwire: Tokyo* once so it generates its `Saved\Config` folder, then exit.
2. **Copy INI Presets**: Copy `Engine.ini` and `Scalability.ini` from `configs\presets\<preset>\` (and optionally `configs\qol\Input.ini`) into:
   - **Steam**: `%USERPROFILE%\Saved Games\TangoGameworks\GhostWire Tokyo (STEAM)\Saved\Config\WindowsNoEditor\`
   - **Epic Games**: `%USERPROFILE%\Saved Games\TangoGameworks\GhostWire Tokyo (EGS)\Saved\Config\WindowsNoEditor\`
   - **Xbox / Game Pass**: `%USERPROFILE%\Saved Games\TangoGameworks\GhostWire Tokyo\Saved\Config\WinGDK\`
3. **Install UE4SS Lua Mod** *(for level-load CVar lock, hotkeys, dynamic scaler & runtime QoL)*:
   - Extract [RE-UE4SS v3.x](https://github.com/UE4SS-RE/RE-UE4SS/releases) next to `GWT.exe` (`Snowfall\Binaries\Win64\` on Steam/Epic, or `Content\Snowfall\Binaries\WinGDK\` on Game Pass).
   - Copy `ue4ss\Mods\GWT_PerfOptimizer` into `<BinariesDir>\ue4ss\Mods\GWT_PerfOptimizer`.
4. *(Optional)* **Skip Intro Videos**: Rename the 5 logo `.bk2` files in `Snowfall\Content\Movies\` (`Bethesda_Splashscreen_4K_Stereo_White.bk2`, `Bethesda_splashscreen_glitch_4K_stereo.bk2`, `TGW_eat_output.bk2`, `TGW_rolling_output.bk2`, `TGW_wake_short_0616.bk2`) to `.bk2.bak`.
5. *(Optional)* **PowerShell Automation**: If you clone this GitHub repo (`git clone`), local PowerShell helpers remain available in `installer/Install-GWTPerfMod.ps1`, `Uninstall-GWTPerfMod.ps1`, and `Update-DLSS.ps1`.

---

## Manual Installation (Zero Scripts Needed)

### 1. INI Configs (Works without UE4SS)
Copy `Engine.ini` and `Scalability.ini` from `configs\presets\<preset>\` (and optionally `configs\qol\Input.ini` for raw mouse input) into your storefront's config directory (append to existing files if they already have `[Core.System]` entries):

- **Steam**: `%USERPROFILE%\Saved Games\TangoGameworks\GhostWire Tokyo (STEAM)\Saved\Config\WindowsNoEditor\` *(some builds use `GhostWire Tokyo\Saved\Config\Win64\`)*
- **Epic Games Store**: `%USERPROFILE%\Saved Games\TangoGameworks\GhostWire Tokyo (EGS)\Saved\Config\WindowsNoEditor\` *(or `GhostWire Tokyo\Saved\Config\WindowsNoEditor\`)*
- **Xbox / PC Game Pass**: `%USERPROFILE%\Saved Games\TangoGameworks\GhostWire Tokyo\Saved\Config\WinGDK\`

See `configs\vram_profiles.md` to tune `r.Streaming.PoolSize` for your GPU's VRAM.

### 2. UE4SS Lua Mod
1. Extract UE4SS v3.x next to `GWT.exe` (`Snowfall\Binaries\Win64\` for Steam/Epic, or `Content\Snowfall\Binaries\WinGDK\` for Xbox/Game Pass).
2. Copy `ue4ss\Mods\GWT_PerfOptimizer` into `<BinariesDir>\ue4ss\Mods\GWT_PerfOptimizer`.
   - `enabled.txt` automatically enables the mod in UE4SS v3.
   - If using UE4SS v2 (`<BinariesDir>\Mods\`), also add `GWT_PerfOptimizer : 1` to `mods.txt`.
3. Customize presets, custom FOV, vignette/DoF/bloom overrides, and hotkeys in `GWT_PerfOptimizer\config.lua`.

---

## In-Game Hotkeys (UE4SS)

All hotkeys can be customized or disabled in `ue4ss\Mods\GWT_PerfOptimizer\config.lua`:

| Hotkey | Action |
| --- | --- |
| **`Ctrl + F5`** | Force re-apply the active profile & QoL overrides immediately |
| **`Ctrl + F6`** | Cycle profile (`r7_3700x_rtx5070` -> `balanced` -> `rt_optimized` -> `high_fps` -> `stutter_only`) |
| **`Ctrl + F7`** | Toggle optimized Ray Tracing reflections ON / OFF live |
| **`Ctrl + F8`** | Toggle Dynamic FPS Quality Scaler ON / OFF |
| **`Ctrl + F9`** | Toggle UE4 FPS & Frame-Time overlay (`stat fps` + `stat unit`) |
| **`Ctrl + F10`** | Toggle HUD visibility (for clean screenshots / immersion) |
| **`Ctrl + F11`** | Toggle reduced rain & heavy VFX particle density |

---

## Upgrading DLSS to the Latest Transformer Model (Fixes Blurry / Ghosty AA)

*Ghostwire: Tokyo* ships with an outdated **DLSS 2.x** DLL (`nvngx_dlss.dll`) that causes noticeable blur and dark-scene trailing. This mod fixes that cleanly without Frame Generation:

1. **Local Verified DLL Swap**: Download NVIDIA's official `nvngx_dlss.dll` from [NVIDIA/DLSS on GitHub](https://github.com/NVIDIA/DLSS/blob/main/lib/Windows_x86_64/rel/nvngx_dlss.dll) (or use [DLSS Swapper](https://github.com/beeradmoore/dlss-swapper)), then run `.\installer\Update-DLSS.ps1` (verifies the `NVIDIA Corporation` Authenticode signature and backs up your original DLL).
2. **UE4 Anti-Ghosting CVars**: All `Engine.ini` presets and UE4SS Lua profiles automatically enforce `r.NGX.DLSS.AutoExposure=1`, `r.NGX.DLSS.EnableAutoExposure=1`, `r.NGX.DLSS.DilateMotionVectors=1`, and `r.NGX.DLSS.Sharpness=0`.
3. **Transformer Model + Optional DLAA**:
   - In **NVIDIA App**: set **DLSS Override - Model Presets = Latest** (and optionally **Super Resolution = DLAA (100%)** on RTX 5070 for native-resolution AI anti-aliasing).
   - Or import **`dlss\GhostwireTokyo_DLSS_Latest_DLAA.nip`** (or **`GhostwireTokyo_DLSS_Latest_Transformer.nip`**) in **NVIDIA Profile Inspector**.
   - See [dlss/DLSS_UPGRADE_GUIDE.md](dlss/DLSS_UPGRADE_GUIDE.md) for full steps.

---

## Recommended In-Game Graphics Settings

- **Upscaling**: Set to **NVIDIA DLSS (Quality)** in-game (required even when using Driver/NVPI **Force DLAA**, so frames pass through the upgraded `nvngx_dlss.dll`). Keep Frame Generation / Smooth Motion **Off** for true native 100 FPS latency.
- **Texture Streaming**: Set to **Auto** in-game (our `Engine.ini` manages the pool safely).
- **Subsurface Scattering**: **Low** or **High** (minimal visual difference, moderate GPU savings).
- **Ray Tracing**: Match your preset — **Off** for `r7_3700x_rtx5070` / `balanced` / `high_fps` (press `Ctrl+F7` anytime to toggle optimized RT Reflections), or **Reflections On + Shadows Off** for `rt_optimized`.

---

## Uninstallation

Run `installer\Uninstall-GWTPerfMod.ps1` in PowerShell:
```powershell
powershell -ExecutionPolicy Bypass -File .\installer\Uninstall-GWTPerfMod.ps1
```
This cleanly strips the `; === BEGIN GWT_PerfOptimizer ===` block from `Engine.ini` and `Scalability.ini` (leaving all other user settings intact) and removes `GWT_PerfOptimizer` from UE4SS `Mods\`.

---

## Troubleshooting

- **First 2–5 minutes still have occasional micro-stutters**: DX12 shader caches build as you see new effects for the first time. After `r.D3D12.PSO.DriverOptimizedDiskCache=1` populates your GPU driver cache, subsequent play sessions will be dramatically smoother.
- **Hotkeys aren't responding**: Open `UE4SS.log` next to `GWT.exe` and verify `[GWT_PerfOptimizer v1.0.0] Loaded.` appears. On older pre-Denuvo builds of Ghostwire: Tokyo, make sure you are using UE4SS v3.x (or community `UE4SS_Signatures` for your game patch).
- **Crash on 6–8 GB GPUs with RT On**: Switch to the `balanced` preset (`r.Streaming.PoolSize=3072` or `3584`) — Ray Tracing in Ghostwire can add 1.5–2 GB of VRAM pressure.
