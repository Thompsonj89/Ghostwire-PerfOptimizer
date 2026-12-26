# Publishing `GWT_PerfOptimizer` on Nexus Mods

Follow this checklist to publish `dist/GWT_PerfOptimizer_v1.1.0_NexusFOMOD.zip` cleanly on **Nexus Mods** (`https://www.nexusmods.com/ghostwiretokyo`).

---

## 1. Upload Page Metadata
- **Game:** Ghostwire: Tokyo
- **Mod Name:** `GWT_PerfOptimizer - Performance, Stutter Fix, DLSS 310.x & QoL Overhaul`
- **Category:** `Miscellaneous` *(or `Visuals` / `Utilities` — Nexus Ghostwire: Tokyo uses Miscellaneous or Utilities for engine/performance mods)*
- **Version:** `1.1.0`
- **Summary (short tagline, <250 chars):**
  > Hybrid UE4 INI + UE4SS Lua performance, stutter fix, verified DLSS 310.x Transformer/DLAA upgrade toolkit, and QoL overhaul (raw mouse input, intro skip, HUD/rain toggles, custom FOV) for Steam, Epic & Game Pass.
- **Description:** Copy and paste the full contents of `nexus/NEXUS_MODS_DESCRIPTION.bbcode` directly into Nexus Mods' BBCode editor.

## 2. Tags to Select
- `Performance`
- `INI Tweak`
- `Quality of Life`
- `Utilities`
- `FOMOD`
- `DLSS`

## 3. Requirements Section (Off-site Requirements)
Add the following as **Optional / Recommended** off-site requirements on Nexus Mods:
1. **RE-UE4SS (v3.x)** — `https://github.com/UE4SS-RE/RE-UE4SS/releases` *(Required only for runtime Lua hotkeys, level-load CVar locking, dynamic scaler, and runtime QoL; INI tweaks & DLSS updater work standalone)*
2. **NVIDIA Profile Inspector** *(Optional)* — `https://github.com/Orbmu2k/nvidiaProfileInspector/releases` *(Only needed if using the included `.nip` Transformer/DLAA profiles instead of the NVIDIA App)*

## 4. Main File Upload
- Upload: **`dist/GWT_PerfOptimizer_v1.1.0_NexusFOMOD.zip`**
- File Category: **Main Files**
- File Name: `GWT_PerfOptimizer v1.1.0 (FOMOD + Installer)`
- File Description:
  > Full Vortex / MO2 FOMOD archive + standalone Windows installer (`Install.bat`). Supports Steam, Epic Games Store, and Xbox / PC Game Pass.

## 5. Recommended Screenshots to Capture Before Publishing
1. **Before / After `stat unit` (`Ctrl+F9`)** in Shibuya Crossing showing lower `Game` / `Draw` ms and flatter frame times.
2. **Before / After DLSS Comparison** (stock DLSS 2.x vs upgraded DLSS 310.x Transformer / DLAA with `-EnableDlssOverlay` showing `310.x` + Preset K/M in bottom-left).
3. **Vortex FOMOD Wizard** screenshot showing the clean Storefront & Preset selection screens.
4. **PowerShell Installer (`Install.bat`)** screenshot showing automatic VRAM detection and verified NVIDIA Authenticode signature check.

## 6. Legal & Nexus TOS Compliance Check
- **No copyrighted binaries bundled:** Neither `nvngx_dlss.dll` nor `UE4SS.dll` is packaged in the zip. `Update-DLSS.ps1` downloads `nvngx_dlss.dll` directly from NVIDIA's official public GitHub SDK and verifies the `NVIDIA Corporation` Authenticode signature locally on the user's PC.
- **Non-destructive:** All INI edits are marker-delimited with `.original.bak` backups; intro `.bk2` movies and `nvngx_dlss.dll` are backed up before modification and restored cleanly on uninstall.
