<#
.SYNOPSIS
    Ghostwire: Tokyo - Performance & Stutter Fix Mod (GWT_PerfOptimizer) Installer
.DESCRIPTION
    Auto-detects Steam, Epic Games Store, and Xbox / PC Game Pass installations,
    backs up existing configs, applies the chosen INI preset with VRAM-aware
    r.Streaming.PoolSize tuning, and installs the UE4SS Lua runtime mod.
#>

[CmdletBinding()]
param(
    [ValidateSet("r7_3700x_rtx5070", "balanced", "rt_optimized", "high_fps")]
    [string]$Preset,
    [string]$ConfigDir,
    [string]$BinariesDir,
    [switch]$IniOnly,
    [switch]$UpdateDLSS,
    [switch]$SkipDLSS,
    [switch]$ApplyMouseFix,
    [switch]$SkipMouseFix,
    [switch]$SkipIntroMovies,
    [switch]$NonInteractive
)

$ErrorActionPreference = "Stop"

$ModName = "GWT_PerfOptimizer"
$BeginMarker = "; === BEGIN GWT_PerfOptimizer ==="
$EndMarker   = "; === END GWT_PerfOptimizer ==="

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot  = Split-Path -Parent $ScriptDir
$PresetsRoot = Join-Path $RepoRoot "configs\presets"
$QolInputIni = Join-Path $RepoRoot "configs\qol\Input.ini"
$LuaModSource = Join-Path $RepoRoot "ue4ss\Mods\$ModName"

# Verified Bethesda/Tango startup logo videos only (never touches story cutscenes)
$StartupIntroMovies = @(
    "Bethesda_Splashscreen_4K_Stereo_White.bk2",
    "Bethesda_splashscreen_glitch_4K_stereo.bk2",
    "TGW_eat_output.bk2",
    "TGW_rolling_output.bk2",
    "TGW_wake_short_0616.bk2"
)

function Write-Header {
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  Ghostwire: Tokyo - Performance & Stutter Fix Mod Installer" -ForegroundColor Cyan
    Write-Host "  Supports Steam, Epic Games Store, and Xbox / PC Game Pass" -ForegroundColor DarkCyan
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Get-DetectedGpuVramGB {
    # Query 64-bit qwMemorySize from Display class registry to avoid the 4GB cap
    # in Win32_VideoController.AdapterRAM.
    $maxBytes = [uint64]0
    try {
        $regPath = "HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*"
        Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue | ForEach-Object {
            $qw = $_."HardwareInformation.qwMemorySize"
            if ($qw -is [uint64] -or $qw -is [int64] -or $qw -is [uint32]) {
                $val = [uint64]$qw
                if ($val -gt $maxBytes) { $maxBytes = $val }
            }
        }
    } catch {}

    if ($maxBytes -eq 0) {
        try {
            Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object {
                if ($_.AdapterRAM -and ([uint64]$_.AdapterRAM -gt $maxBytes)) {
                    $maxBytes = [uint64]$_.AdapterRAM
                }
            }
        } catch {}
    }

    if ($maxBytes -gt 0) {
        return [math]::Round($maxBytes / 1GB, 1)
    }
    return 8.0
}

function Get-RecommendedPoolSizeMB {
    param(
        [double]$VramGB,
        [string]$PresetName
    )
    $isRT = ($PresetName -eq "rt_optimized")
    if ($VramGB -ge 15) {
        return $(if ($isRT) { 6144 } else { 7168 })
    } elseif ($VramGB -ge 10) {
        return $(if ($isRT) { 4608 } else { 5120 })
    } elseif ($VramGB -ge 7.5) {
        return $(if ($isRT) { 3072 } else { 4096 })
    } else {
        return $(if ($isRT) { 2048 } else { 2560 })
    }
}

function Find-ConfigDirectories {
    $found = New-Object System.Collections.Generic.List[string]
    $roots = @(
        (Join-Path $env:USERPROFILE "Saved Games\TangoGameworks"),
        (Join-Path $env:LOCALAPPDATA "TangoGameworks")
    )

    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { continue }
        Get-ChildItem -Path $root -Directory -Filter "GhostWire*" -ErrorAction SilentlyContinue | ForEach-Object {
            $savedConfig = Join-Path $_.FullName "Saved\Config"
            if (Test-Path $savedConfig) {
                foreach ($plat in @("WindowsNoEditor", "Win64", "WinGDK")) {
                    $candidate = Join-Path $savedConfig $plat
                    if (Test-Path $candidate) {
                        $found.Add($candidate)
                    }
                }
            }
        }
    }
    return $found | Select-Object -Unique
}

function Find-GameBinariesDirectories {
    $found = New-Object System.Collections.Generic.List[string]
    $drives = Get-PSDrive -PSProvider FileSystem | Select-Object -ExpandProperty Root

    $relativeCandidates = @(
        "Program Files (x86)\Steam\steamapps\common\Ghostwire Tokyo\Snowfall\Binaries\Win64",
        "SteamLibrary\steamapps\common\Ghostwire Tokyo\Snowfall\Binaries\Win64",
        "Games\SteamLibrary\steamapps\common\Ghostwire Tokyo\Snowfall\Binaries\Win64",
        "Program Files\Epic Games\GhostwireTokyo\Snowfall\Binaries\Win64",
        "Epic Games\GhostwireTokyo\Snowfall\Binaries\Win64",
        "XboxGames\Ghostwire- Tokyo\Content\Snowfall\Binaries\WinGDK",
        "XboxGames\Ghostwire Tokyo\Content\Snowfall\Binaries\WinGDK"
    )

    foreach ($drive in $drives) {
        foreach ($rel in $relativeCandidates) {
            $path = Join-Path $drive $rel
            if (Test-Path (Join-Path $path "GWT.exe")) {
                $found.Add($path)
            }
        }
    }
    return $found | Select-Object -Unique
}

function Strip-ModBlock {
    param([string]$Content)
    if ([string]::IsNullOrEmpty($Content)) { return "" }
    $pattern = "(?s)\r?\n?" + [regex]::Escape($BeginMarker) + ".*?" + [regex]::Escape($EndMarker) + "\r?\n?"
    return ([regex]::Replace($Content, $pattern, "")).TrimEnd()
}

function Install-MergedIniFile {
    param(
        [string]$SourcePath,
        [string]$DestPath,
        [int]$PoolSizeMB = 0
    )
    $backupDir = Join-Path (Split-Path -Parent $DestPath) "${ModName}_Backups"
    if (-not (Test-Path $backupDir)) {
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    }

    $fileName = Split-Path -Leaf $DestPath
    $origBackup = Join-Path $backupDir "${fileName}.original.bak"
    if ((Test-Path $DestPath) -and (-not (Test-Path $origBackup))) {
        Copy-Item -Path $DestPath -Destination $origBackup -Force
    }
    if (Test-Path $DestPath) {
        $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
        Copy-Item -Path $DestPath -Destination (Join-Path $backupDir "${fileName}.${stamp}.bak") -Force
    }

    $existing = ""
    if (Test-Path $DestPath) {
        $existing = Get-Content -Path $DestPath -Raw -Encoding UTF8
        $existing = Strip-ModBlock -Content $existing
    }

    $presetContent = (Get-Content -Path $SourcePath -Raw -Encoding UTF8).Trim()
    if ($PoolSizeMB -gt 0) {
        $presetContent = [regex]::Replace(
            $presetContent,
            "(?m)^r\.Streaming\.PoolSize=\d+",
            "r.Streaming.PoolSize=$PoolSizeMB"
        )
    }

    $block = "`r`n`r`n$BeginMarker`r`n$presetContent`r`n$EndMarker`r`n"
    $finalContent = if ([string]::IsNullOrWhiteSpace($existing)) {
        "$BeginMarker`r`n$presetContent`r`n$EndMarker`r`n"
    } else {
        "$existing$block"
    }

    # Ensure destination is writable if user previously marked it read-only
    if (Test-Path $DestPath) {
        $item = Get-Item $DestPath
        if ($item.IsReadOnly) { $item.IsReadOnly = $false }
    }

    Set-Content -Path $DestPath -Value $finalContent -Encoding UTF8 -NoNewline
}

function Install-UE4SSMod {
    param(
        [string]$BinDir,
        [string]$SelectedPreset
    )
    $ue4ssV3Mods = Join-Path $BinDir "ue4ss\Mods"
    $ue4ssV2Mods = Join-Path $BinDir "Mods"
    $ue4ssPresent = $false

    if (Test-Path $ue4ssV3Mods) {
        $targetModsDir = $ue4ssV3Mods
        $ue4ssPresent = $true
    } elseif (Test-Path $ue4ssV2Mods) {
        $targetModsDir = $ue4ssV2Mods
        $ue4ssPresent = $true
    } else {
        $targetModsDir = $ue4ssV3Mods
        New-Item -ItemType Directory -Path $targetModsDir -Force | Out-Null
    }

    $destModDir = Join-Path $targetModsDir $ModName
    if (Test-Path $destModDir) {
        Remove-Item -Path $destModDir -Recurse -Force
    }
    Copy-Item -Path $LuaModSource -Destination $destModDir -Recurse -Force

    # Sync default_profile in config.lua to chosen INI preset
    $cfgLuaPath = Join-Path $destModDir "config.lua"
    if (Test-Path $cfgLuaPath) {
        $cfgText = Get-Content -Path $cfgLuaPath -Raw -Encoding UTF8
        $cfgText = [regex]::Replace(
            $cfgText,
            'default_profile\s*=\s*"[^"]+"',
            "default_profile = `"$SelectedPreset`""
        )
        Set-Content -Path $cfgLuaPath -Value $cfgText -Encoding UTF8 -NoNewline
    }

    # Register in mods.txt if present (UE4SS v2/v3 compatibility)
    $modsTxt = Join-Path $targetModsDir "mods.txt"
    if (Test-Path $modsTxt) {
        $modsContent = Get-Content -Path $modsTxt -Raw -Encoding UTF8
        if ($modsContent -notmatch "(?m)^\s*$ModName\s*:") {
            $modsContent = $modsContent.TrimEnd() + "`r`n$ModName : 1`r`n"
            Set-Content -Path $modsTxt -Value $modsContent -Encoding UTF8 -NoNewline
        } else {
            $modsContent = [regex]::Replace($modsContent, "(?m)^\s*$ModName\s*:\s*0", "$ModName : 1")
            Set-Content -Path $modsTxt -Value $modsContent -Encoding UTF8 -NoNewline
        }
    }

    Write-Host "[OK] Installed UE4SS Lua mod to: $destModDir" -ForegroundColor Green
    if (-not $ue4ssPresent) {
        Write-Host ""
        Write-Host "[NOTE] UE4SS was not detected in $BinDir." -ForegroundColor Yellow
        Write-Host "       The INI tweaks work immediately without UE4SS." -ForegroundColor Yellow
        Write-Host "       To activate runtime hotkeys, level-load CVar locking, and dynamic scaling:" -ForegroundColor Yellow
        Write-Host "       Download UE4SS v3.x (zDEV/Release) from https://github.com/UE4SS-RE/RE-UE4SS/releases" -ForegroundColor Yellow
        Write-Host "       and extract it directly into: $BinDir" -ForegroundColor Yellow
    }
}

# ============================================================================
# Main Interactive / CLI Flow
# ============================================================================

Write-Header

# 1. Choose Preset
if (-not $Preset) {
    if ($NonInteractive) {
        $Preset = "r7_3700x_rtx5070"
    } else {
        Write-Host "Select a performance preset:" -ForegroundColor White
        Write-Host "  [1] r7_3700x_rtx5070 - Ryzen 7 3700X + RTX 5070 @ 100 FPS (CPU-light, high GPU quality) [Default]"
        Write-Host "  [2] balanced         - Stutter fix + high FPS, minimal visual loss (RT Off)"
        Write-Host "  [3] rt_optimized     - Stutter fix + tuned Ray Tracing (BVH culling, 65% res RT)"
        Write-Host "  [4] high_fps         - Stutter fix + aggressive high-FPS (120+ Hz / mid-range GPUs)"
        $choice = Read-Host "Enter choice (1-4, default 1)"
        switch ($choice) {
            "2" { $Preset = "balanced" }
            "3" { $Preset = "rt_optimized" }
            "4" { $Preset = "high_fps" }
            default { $Preset = "r7_3700x_rtx5070" }
        }
    }
}
Write-Host "Selected preset: $Preset" -ForegroundColor Green

# 2. Detect GPU VRAM & PoolSize
$vramGB = Get-DetectedGpuVramGB
$poolSizeMB = if ($Preset -eq "r7_3700x_rtx5070" -and $vramGB -ge 10) {
    6144
} else {
    Get-RecommendedPoolSizeMB -VramGB $vramGB -PresetName $Preset
}
Write-Host "Detected GPU VRAM: ~${vramGB} GB -> setting r.Streaming.PoolSize=${poolSizeMB}" -ForegroundColor Cyan

# 3. Locate Config Directory
if (-not $ConfigDir) {
    $detectedConfigs = @(Find-ConfigDirectories)
    if ($detectedConfigs.Count -eq 1) {
        $ConfigDir = $detectedConfigs[0]
        Write-Host "Auto-detected config directory: $ConfigDir" -ForegroundColor Green
    } elseif ($detectedConfigs.Count -gt 1 -and -not $NonInteractive) {
        Write-Host "`nMultiple Ghostwire: Tokyo config folders detected:" -ForegroundColor Yellow
        for ($i = 0; $i -lt $detectedConfigs.Count; $i++) {
            Write-Host "  [$($i + 1)] $($detectedConfigs[$i])"
        }
        $idx = [int](Read-Host "Select folder number (default 1)")
        if ($idx -lt 1 -or $idx -gt $detectedConfigs.Count) { $idx = 1 }
        $ConfigDir = $detectedConfigs[$idx - 1]
    } elseif ($detectedConfigs.Count -gt 1) {
        $ConfigDir = $detectedConfigs[0]
    } elseif (-not $NonInteractive) {
        Write-Host "`nCould not auto-detect Ghostwire: Tokyo config folder." -ForegroundColor Yellow
        Write-Host "Example Steam path: $env:USERPROFILE\Saved Games\TangoGameworks\GhostWire Tokyo (STEAM)\Saved\Config\WindowsNoEditor"
        Write-Host "Example Xbox path:  $env:USERPROFILE\Saved Games\TangoGameworks\GhostWire Tokyo\Saved\Config\WinGDK"
        $ConfigDir = Read-Host "Paste full path to your Saved\Config\<Platform> folder"
    }
}

if (-not $ConfigDir -or -not (Test-Path $ConfigDir)) {
    throw "Valid Ghostwire: Tokyo config directory not found. Launch the game once so it generates its Saved\Config folder, then re-run."
}

# 4. Install Engine.ini & Scalability.ini
$presetDir = Join-Path $PresetsRoot $Preset
Install-MergedIniFile -SourcePath (Join-Path $presetDir "Engine.ini") -DestPath (Join-Path $ConfigDir "Engine.ini") -PoolSizeMB $poolSizeMB
Install-MergedIniFile -SourcePath (Join-Path $presetDir "Scalability.ini") -DestPath (Join-Path $ConfigDir "Scalability.ini")
Write-Host "[OK] Applied $Preset Engine.ini and Scalability.ini to: $ConfigDir" -ForegroundColor Green

# 5. Install UE4SS Lua Mod
if (-not $IniOnly) {
    if (-not $BinariesDir) {
        $detectedBins = @(Find-GameBinariesDirectories)
        if ($detectedBins.Count -eq 1) {
            $BinariesDir = $detectedBins[0]
            Write-Host "Auto-detected game binaries folder: $BinariesDir" -ForegroundColor Green
        } elseif ($detectedBins.Count -gt 1 -and -not $NonInteractive) {
            Write-Host "`nMultiple Ghostwire: Tokyo game installations detected:" -ForegroundColor Yellow
            for ($i = 0; $i -lt $detectedBins.Count; $i++) {
                Write-Host "  [$($i + 1)] $($detectedBins[$i])"
            }
            $idx = [int](Read-Host "Select installation (default 1)")
            if ($idx -lt 1 -or $idx -gt $detectedBins.Count) { $idx = 1 }
            $BinariesDir = $detectedBins[$idx - 1]
        } elseif (-not $NonInteractive) {
            Write-Host "`nCould not auto-detect GWT.exe folder for UE4SS Lua mod." -ForegroundColor Yellow
            Write-Host "Example Steam/Epic: C:\Program Files (x86)\Steam\steamapps\common\Ghostwire Tokyo\Snowfall\Binaries\Win64"
            Write-Host "Example Xbox/GP:    C:\XboxGames\Ghostwire- Tokyo\Content\Snowfall\Binaries\WinGDK"
            $BinariesDir = Read-Host "Paste folder containing GWT.exe (or press Enter to skip UE4SS Lua mod)"
        }
    }

    if ($BinariesDir -and (Test-Path $BinariesDir)) {
        Install-UE4SSMod -BinDir $BinariesDir -SelectedPreset $Preset
    } else {
        Write-Host "[SKIP] Skipped UE4SS Lua mod installation (INI tweaks are installed)." -ForegroundColor Yellow
    }
}

# 6. Optional QoL: Raw Mouse Input Fix (Input.ini)
if (-not $SkipMouseFix -and (Test-Path $QolInputIni)) {
    $doMouse = $ApplyMouseFix.IsPresent
    if (-not $doMouse -and -not $NonInteractive) {
        Write-Host ""
        $ansMouse = Read-Host "Apply Raw Mouse Input fix (disables UE4 mouse smoothing/acceleration in Input.ini)? (Y/n, default Y)"
        $doMouse = ($ansMouse -eq "" -or $ansMouse -match "^[Yy]")
    }
    if ($doMouse) {
        Install-MergedIniFile -SourcePath $QolInputIni -DestPath (Join-Path $ConfigDir "Input.ini")
        Write-Host "[OK] Applied raw mouse input fix to: $(Join-Path $ConfigDir 'Input.ini')" -ForegroundColor Green
    }
}

# 7. Optional QoL: Skip Bethesda & Tango Startup Intro Videos
if ($BinariesDir -and (Test-Path $BinariesDir)) {
    $doSkipIntro = $SkipIntroMovies.IsPresent
    if (-not $doSkipIntro -and -not $NonInteractive) {
        Write-Host ""
        $ansIntro = Read-Host "Skip Bethesda & Tango startup logo videos (safe .bk2 -> .bk2.bak rename)? (Y/n, default Y)"
        $doSkipIntro = ($ansIntro -eq "" -or $ansIntro -match "^[Yy]")
    }
    if ($doSkipIntro) {
        $snowfallDir = Resolve-Path (Join-Path $BinariesDir "..\..") -ErrorAction SilentlyContinue
        if ($snowfallDir) {
            $moviesDir = Join-Path $snowfallDir.Path "Content\Movies"
            $renamed = 0
            if (Test-Path $moviesDir) {
                foreach ($movie in $StartupIntroMovies) {
                    $mPath = Join-Path $moviesDir $movie
                    if (Test-Path $mPath) {
                        Rename-Item -Path $mPath -NewName "$movie.bak" -Force
                        $renamed++
                    }
                }
            }
            if ($renamed -gt 0) {
                Write-Host "[OK] Disabled $renamed startup intro video(s) in: $moviesDir" -ForegroundColor Green
            } else {
                Write-Host "[INFO] Startup intro videos already skipped or not found in: $moviesDir" -ForegroundColor DarkCyan
            }
        }
    }
}

# 8. Optional Local Verified NVIDIA DLSS Swap (Checks Downloads\ or dlss\ for nvngx_dlss.dll)
if (-not $SkipDLSS -and $BinariesDir -and (Test-Path $BinariesDir)) {
    $doDlss = $UpdateDLSS.IsPresent
    if (-not $doDlss -and -not $NonInteractive) {
        Write-Host ""
        $ans = Read-Host "Swap in a downloaded NVIDIA nvngx_dlss.dll (from Downloads\ or dlss\ folder) if present? (Y/n, default Y)"
        $doDlss = ($ans -eq "" -or $ans -match "^[Yy]")
    }
    if ($doDlss) {
        $dlssScript = Join-Path $ScriptDir "Update-DLSS.ps1"
        if (Test-Path $dlssScript) {
            try {
                & $dlssScript -BinariesDir $BinariesDir
            } catch {
                Write-Host "[WARN] DLSS swap skipped due to error: $($_.Exception.Message)" -ForegroundColor Yellow
                Write-Host "       See dlss\DLSS_UPGRADE_GUIDE.md or run .\installer\Update-DLSS.ps1 anytime." -ForegroundColor Yellow
            }
        }
    }
}

Write-Host ""
Write-Host "Installation complete!" -ForegroundColor Green
Write-Host "In-game hotkeys (when UE4SS is installed):" -ForegroundColor Cyan
Write-Host "  Ctrl+F5  : Re-apply active profile"
Write-Host "  Ctrl+F6  : Cycle profile (r7_3700x_rtx5070 -> balanced -> rt_optimized -> high_fps -> stutter_only)"
Write-Host "  Ctrl+F7  : Toggle optimized Ray Tracing reflections"
Write-Host "  Ctrl+F8  : Toggle Dynamic FPS Quality Scaler"
Write-Host "  Ctrl+F9  : Toggle FPS & Frame-Time overlay (stat fps / stat unit)"
Write-Host "  Ctrl+F10 : Toggle HUD visibility"
Write-Host "  Ctrl+F11 : Toggle reduced rain & heavy VFX particles"
