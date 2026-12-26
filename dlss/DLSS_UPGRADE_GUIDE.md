# Upgrading Ghostwire: Tokyo to the Latest DLSS (Transformer Model + DLAA)

*Ghostwire: Tokyo* ships with an outdated **DLSS 2.x** DLL (`nvngx_dlss.dll`) that causes noticeable blurriness, shimmer, and dark-scene ghosting/trailing. Upgrading to NVIDIA's latest **DLSS 310.x Transformer model (DLSS 4 / 4.5)** dramatically sharpens fine edges, wet streets, rain, and hair with **zero Frame Generation** required.

Because NVIDIA's `nvngx_dlss.dll` is proprietary software (and to keep this mod 100% offline and Windows Defender / VirusTotal clean), this mod does **not** bundle or auto-download binaries. Instead, you grab the official DLL straight from NVIDIA (or use DLSS Swapper), and our local helper verifies its signature and backs up your original DLL.

---

## Step 1: Swap `nvngx_dlss.dll` to Latest Official NVIDIA DLSS 310.x

Choose **either** of these clean methods:

### Option A: Official NVIDIA GitHub SDK + Local Verifier (Recommended)
1. Download the official **`nvngx_dlss.dll`** directly from NVIDIA's public DLSS SDK on GitHub:
   `https://github.com/NVIDIA/DLSS/blob/main/lib/Windows_x86_64/rel/nvngx_dlss.dll` *(click **Download raw file**)*
2. Leave `nvngx_dlss.dll` in your Windows `Downloads` folder (or copy it into this mod's `dlss\` folder).
3. Right-click **`installer\Update-DLSS.ps1`** → **Run with PowerShell** (or run `.\installer\Update-DLSS.ps1` from PowerShell).
   - Verifies the Authenticode digital signature (`Valid` + `NVIDIA Corporation`).
   - Backs up your original DLL once as `nvngx_dlss.dll.original.bak`.
   - Copies the verified DLL into `<GameRoot>\Engine\Plugins\Runtime\Nvidia\DLSS\Binaries\ThirdParty\Win64\nvngx_dlss.dll`.

### Option B: Manual Copy or DLSS Swapper
- **Manual**: Back up `<GameRoot>\Engine\Plugins\Runtime\Nvidia\DLSS\Binaries\ThirdParty\Win64\nvngx_dlss.dll` and replace it with the downloaded NVIDIA `nvngx_dlss.dll`.
- **DLSS Swapper**: Use the open-source [DLSS Swapper](https://github.com/beeradmoore/dlss-swapper) desktop app and select the latest `310.x` DLSS version for *Ghostwire: Tokyo*.

> **To revert anytime:** Run `.\installer\Update-DLSS.ps1 -Restore` (or `Uninstall-GWTPerfMod.ps1`).

---

## Step 2: Activate the Transformer Model Preset (and Optional DLAA)

Swapping `nvngx_dlss.dll` alone isn't enough — *Ghostwire: Tokyo*'s 2022 UE4 plugin does not request the newer **Transformer model** preset (Preset K / L / M) by itself, and the in-game menu has no native **DLAA** option. Choose **either** method below:

### Method A: NVIDIA App (Easiest on RTX 5070)
1. Open **NVIDIA App** → **Graphics** → **Program Settings** → select **Ghostwire: Tokyo** (`GWT.exe`).
2. Set **DLSS Override - Model Presets** → **Latest** (activates the Transformer AI model).
3. *(Recommended for RTX 5070 @ 100 FPS native)* Set **DLSS Override - Super Resolution** → **DLAA (100%)** for native-resolution AI anti-aliasing, or leave on **DLSS Quality** in-game if playing at 4K.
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

## Step 4: Verify It's Active (Optional NVIDIA DLSS Overlay)

To confirm in-game that Ghostwire is running DLSS `310.x` + Transformer Preset (`K`/`M`) + DLAA/Quality, use NVIDIA's official overlay toggle from the `NVIDIA/DLSS` SDK (`utils/dlss_indicator_enable.reg` / `dlss_indicator_disable.reg`) or in `regedit`:
- Key: `HKEY_LOCAL_MACHINE\SOFTWARE\NVIDIA Corporation\Global\NGXCore`
- DWORD (32-bit): `ShowDlssIndicator` = `400` (Hex) / `1024` (Decimal) to show, `0` to hide.
