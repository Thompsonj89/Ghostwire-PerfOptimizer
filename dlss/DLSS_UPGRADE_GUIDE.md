# Upgrading Ghostwire: Tokyo to the Latest DLSS (Transformer Model + DLAA)

*Ghostwire: Tokyo* ships with an outdated **DLSS 2.x** DLL (`nvngx_dlss.dll`) that causes noticeable blurriness, shimmer, and dark-scene ghosting/trailing. Upgrading to NVIDIA's latest **DLSS 310.x Transformer model (DLSS 4 / 4.5)** dramatically sharpens fine edges, wet streets, rain, and hair with **zero Frame Generation** required.

Because NVIDIA's `nvngx_dlss.dll` is proprietary software, this mod does **not** redistribute NVIDIA's binary inside the zip archive. Instead, our installer automates the upgrade safely from NVIDIA's official GitHub DLSS SDK and cryptographically verifies the `NVIDIA Corporation` Authenticode signature before swapping the file.

---

## Step 1: Swap `nvngx_dlss.dll` to Latest Official NVIDIA DLSS 310.x

Run **`installer\Install.bat`** (choose **Yes** when asked to update DLSS), **or** run the standalone DLSS updater directly:

```powershell
powershell -ExecutionPolicy Bypass -File .\installer\Update-DLSS.ps1
```

What this does automatically across Steam, Epic Games Store, and Xbox / PC Game Pass:
1. Locates `<GameRoot>\Engine\Plugins\Runtime\Nvidia\DLSS\Binaries\ThirdParty\Win64\nvngx_dlss.dll`.
2. Backs up the original DLL once as `nvngx_dlss.dll.original.bak`.
3. Downloads the latest signed `nvngx_dlss.dll` from NVIDIA's official SDK repository (`https://github.com/NVIDIA/DLSS/raw/main/lib/Windows_x86_64/rel/nvngx_dlss.dll`).
4. Verifies the Authenticode digital signature (`Valid` + `NVIDIA Corporation`) before replacing the game file.

> **To revert anytime:** Run `Update-DLSS.ps1 -Restore` (or `Uninstall-GWTPerfMod.ps1`).

---

## Step 2: Activate the Transformer Model Preset (and Optional DLAA)

Swapping `nvngx_dlss.dll` alone isn't enough — *Ghostwire: Tokyo*'s 2022 UE4 plugin does not request the newer **Transformer model** preset (Preset K / L / M) by itself, and the in-game menu has no native **DLAA** option. Choose **either** method below:

### Method A: NVIDIA App (Easiest on RTX 5070)
1. Open **NVIDIA App** -> **Graphics** -> **Program Settings** -> select **Ghostwire: Tokyo** (`GWT.exe`).
2. Set **DLSS Override - Model Presets** -> **Latest** (activates the Transformer AI model).
3. *(Recommended for RTX 5070 @ 100 FPS native)* Set **DLSS Override - Super Resolution** -> **DLAA (100%)** for native-resolution AI anti-aliasing, or leave on **DLSS Quality** in-game if playing at 4K.
4. Keep **Smooth Motion / Frame Generation OFF** for pure native 100 FPS latency.

### Method B: NVIDIA Profile Inspector (`.nip` Profiles Included)
If NVIDIA App doesn't list *Ghostwire: Tokyo* (common on Xbox Game Pass / Epic builds) or shows DLSS Override as unsupported:
1. Download the latest **NVIDIA Profile Inspector** from GitHub (`Orbmu2k/nvidiaProfileInspector`).
2. Drag and drop one of the included profiles onto `nvidiaProfileInspector.exe` (or use **Import Profile**):
   - **`dlss\GhostwireTokyo_DLSS_Latest_Transformer.nip`** — Forces the **Latest Transformer model** (`0x10E41DF3 = 0x00FFFFFF`) while respecting your in-game DLSS Quality/Balanced/Performance setting.
   - **`dlss\GhostwireTokyo_DLSS_Latest_DLAA.nip`** — Forces the **Latest Transformer model** AND **DLAA (100% native resolution)** (`0x10E41DF4 = 1`) whenever DLSS is turned ON in-game.
3. Click **Apply changes** in the top-right corner.

---

## Step 3: In-Game Settings & Built-In Anti-Ghosting CVars

1. In *Ghostwire: Tokyo*'s Graphics menu, set **Upscaling / Anti-Aliasing** to **NVIDIA DLSS (Quality)**.
   - *(Even if using Force DLAA above, DLSS must be turned ON in-game so the game routes frames through `nvngx_dlss.dll`!)*
2. Our `Engine.ini` and UE4SS Lua profiles automatically apply UE4's DLSS anti-ghosting fixes:
   - `r.NGX.DLSS.AutoExposure=1` & `r.NGX.DLSS.EnableAutoExposure=1` (eliminates dark-scene ghosting/trailing behind moving enemies & rain)
   - `r.NGX.DLSS.DilateMotionVectors=1` (cleaner edge stability in motion)
   - `r.NGX.DLSS.Sharpness=0` & `r.NGX.DLSS.PreferNISSharpen=0` (removes harsh legacy DLSS 2.x sharpening halos)

---

## Step 4: Verify It's Active (NVIDIA DLSS Overlay)

To confirm in-game that Ghostwire is running DLSS `310.x` + Transformer Preset (`K`/`M`) + DLAA/Quality, toggle NVIDIA's built-in DLSS status indicator (requires Admin PowerShell):

```powershell
# Enable bottom-left DLSS version & preset overlay
powershell -ExecutionPolicy Bypass -File .\installer\Update-DLSS.ps1 -EnableDlssOverlay

# Turn it back off once verified
powershell -ExecutionPolicy Bypass -File .\installer\Update-DLSS.ps1 -DisableDlssOverlay
```
