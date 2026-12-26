# Changelog

## v1.1.3
- **1% Low Stabilization & Micro-Stutter Overhaul**:
  - Enabled UE4 parallel & incremental garbage collection (`gc.AllowParallelGC=True`, `gc.IncrementalBeginDestroyEnabled=True`, `gc.MultithreadedDestructionEnabled=True`, `gc.TimeLimitForIncrementalPurge=0.002`) across all presets to eliminate synchronous 60-second GC frame spikes.
  - Enabled worker-thread skeletal animation updates (`a.ParallelAnimUpdate=1`, `a.ParallelAnimEvaluation=1`) to offload Shibuya combat animation work onto extra CPU cores.
  - Switched `r.HZBOcclusion` to `0` (eliminates camera-pan visibility pop draw-call bursts on Zen 2 CPUs), `r.GTSyncType` to `0` (lets RHI drain without stalling Game Thread), and `r.Streaming.FramesForFullUpdate` to `5` (cuts CPU texture-streamer scan overhead by 60%).
  - Locked `r.Streaming.UseFixedPoolSize=1` (`6144 MB`) and tightened Shibuya district streaming limits (`1.5 ms`) in `r7_3700x_rtx5070`, plus enabled the 4 Hz CPU-focused Dynamic Scaler (`88`/`96 FPS` hysteresis) by default.

## v1.1.2
- **100% Script-Free Download Archive (`GWT_PerfOptimizer_v1.1.2_NexusFOMOD.zip`)**:
  - Excluded `.ps1` scripts from the downloadable FOMOD zip archive so the zip contains strictly plain-text `.ini`, `.lua`, `.xml`, `.nip`, `.txt`, and `.md` files (enforced by `ALLOWED_ZIP_EXTENSIONS` in `scripts/build_nexus_release.py`). Eliminates Chrome Safe Browsing, Edge SmartScreen, and Windows Defender download blocks on unsigned PowerShell scripts.
  - Optional PowerShell helpers remain available in the GitHub repository under `installer/` for users who clone the repo directly.

## v1.1.1
- **Windows Defender / SmartScreen / VirusTotal Hygiene Fix**:
  - Removed `installer/Install.bat` (batch wrappers invoking `powershell -ExecutionPolicy Bypass` commonly trigger antivirus dropper heuristics when downloaded inside `.zip` archives).
  - Made `installer/Update-DLSS.ps1` 100% offline/local-only (removed automatic `Invoke-WebRequest` DLL download to `%TEMP%` and `HKLM` registry writes); it now verifies the `NVIDIA Corporation` Authenticode signature on a user-downloaded `nvngx_dlss.dll` in `Downloads\` or `dlss\` and backs up/restores safely.
  - Added automated AV-hygiene checks to `tests/validate_mod.py` to prevent future false-positive triggers.

## v1.1.0
- Added **Quality of Life (QoL) Suite**:
  - Raw Mouse Input fix (`configs/qol/Input.ini`: disables UE4 mouse smoothing and view acceleration, cleanly merged & uninstalled).
  - Safe Startup Intro Video Skip (`Install-GWTPerfMod.ps1` / `Uninstall-GWTPerfMod.ps1` renames/restores only the 5 Bethesda & Tango logo `.bk2` files).
  - UE4SS runtime QoL module (`Scripts/qol_tweaks.lua`): custom FOV override, optional vignette/DoF/bloom toggles, live HUD toggle (`Ctrl+F10`), and live rain/VFX particle density reduction toggle (`Ctrl+F11`).
- Added **Nexus Mods Distribution Support**:
  - Vortex & Mod Organizer 2 **FOMOD Installer** (`fomod/info.xml`, `fomod/ModuleConfig.xml`) with Storefront & Preset selection plus automatic toolkit deployment.
  - Ready-to-publish Nexus Mods BBCode page (`nexus/NEXUS_MODS_DESCRIPTION.bbcode`), release guide (`nexus/NEXUS_RELEASE_GUIDE.md`), and automated FOMOD build script (`scripts/build_nexus_release.py`).

## v1.0.0
- Initial release of **GWT_PerfOptimizer** for *Ghostwire: Tokyo* (Steam, Epic Games Store, and Xbox / PC Game Pass).
- Added 4 UE4.26/4.27 INI configuration presets (`r7_3700x_rtx5070` 100 FPS preset, `balanced`, `rt_optimized`, `high_fps`) with paired `Engine.ini` and `Scalability.ini` overrides.
- Added UE4SS Lua runtime mod (`GWT_PerfOptimizer`) with:
  - Game-thread safe CVar execution engine with cached `KismetSystemLibrary` and `PlayerController` lookup.
  - Automatic profile re-enforcement across level loads (`PlayerController:ClientRestart`).
  - Stutter-free 4-tier Dynamic FPS Quality Scaler using 4 Hz `GetWorldDeltaSeconds` polling, EMA smoothing, and hysteresis.
  - Live hotkeys (`Ctrl+F5` through `Ctrl+F9`) and hot-reload safety.
- Added verified NVIDIA DLSS updater (`installer/Update-DLSS.ps1` + installer/uninstaller integration) that downloads the latest official `nvngx_dlss.dll` from NVIDIA's GitHub SDK, checks Authenticode signature (`NVIDIA Corporation`), and backs up/restores the original DLL.
- Added NVIDIA Profile Inspector `.nip` profiles (`dlss/GhostwireTokyo_DLSS_Latest_Transformer.nip`, `dlss/GhostwireTokyo_DLSS_Latest_DLAA.nip`) and UE4 DLSS anti-ghosting CVars (`r.NGX.DLSS.AutoExposure=1`, `r.NGX.DLSS.Sharpness=0`).
- Added interactive/CLI PowerShell installer (`Install.bat` / `Install-GWTPerfMod.ps1`) with 64-bit GPU VRAM detection, non-destructive INI merging, automatic backups, and clean uninstaller (`Uninstall-GWTPerfMod.ps1`).
