<#
.SYNOPSIS
    Cleanly uninstalls Ghostwire: Tokyo Performance & Stutter Fix Mod (GWT_PerfOptimizer).
.DESCRIPTION
    Removes GWT_PerfOptimizer sections from Engine.ini and Scalability.ini (preserving
    all other settings) and removes the UE4SS Lua mod directory and mods.txt entry.
#>

[CmdletBinding()]
param(
    [string]$ConfigDir,
    [string]$BinariesDir
)

$ErrorActionPreference = "Stop"

$ModName     = "GWT_PerfOptimizer"
$BeginMarker = "; === BEGIN GWT_PerfOptimizer ==="
$EndMarker   = "; === END GWT_PerfOptimizer ==="

function Strip-ModBlock {
    param([string]$FilePath)
    if (-not (Test-Path $FilePath)) { return }
    $content = Get-Content -Path $FilePath -Raw -Encoding UTF8
    if ($content -match [regex]::Escape($BeginMarker)) {
        $pattern = "(?s)\r?\n?" + [regex]::Escape($BeginMarker) + ".*?" + [regex]::Escape($EndMarker) + "\r?\n?"
        $cleaned = ([regex]::Replace($content, $pattern, "")).TrimEnd()
        if ([string]::IsNullOrWhiteSpace($cleaned)) {
            $cleaned = ""
        } else {
            $cleaned += "`r`n"
        }
        Set-Content -Path $FilePath -Value $cleaned -Encoding UTF8 -NoNewline
        Write-Host "[OK] Cleaned mod entries from: $FilePath" -ForegroundColor Green
    }
}

Write-Host "==================================================================" -ForegroundColor Yellow
Write-Host "  Ghostwire: Tokyo - GWT_PerfOptimizer Uninstaller" -ForegroundColor Yellow
Write-Host "==================================================================" -ForegroundColor Yellow

# Clean config directories
$configTargets = @()
if ($ConfigDir) {
    $configTargets += $ConfigDir
} else {
    foreach ($root in @(
        (Join-Path $env:USERPROFILE "Saved Games\TangoGameworks"),
        (Join-Path $env:LOCALAPPDATA "TangoGameworks")
    )) {
        if (-not (Test-Path $root)) { continue }
        Get-ChildItem -Path $root -Directory -Filter "GhostWire*" -ErrorAction SilentlyContinue | ForEach-Object {
            foreach ($plat in @("WindowsNoEditor", "Win64", "WinGDK")) {
                $p = Join-Path $_.FullName "Saved\Config\$plat"
                if (Test-Path $p) { $configTargets += $p }
            }
        }
    }
}

foreach ($dir in ($configTargets | Select-Object -Unique)) {
    Strip-ModBlock -FilePath (Join-Path $dir "Engine.ini")
    Strip-ModBlock -FilePath (Join-Path $dir "Scalability.ini")
    Strip-ModBlock -FilePath (Join-Path $dir "Input.ini")
}

# Remove UE4SS Lua mod
$binTargets = @()
if ($BinariesDir) {
    $binTargets += $BinariesDir
} else {
    $drives = Get-PSDrive -PSProvider FileSystem | Select-Object -ExpandProperty Root
    $rels = @(
        "Program Files (x86)\Steam\steamapps\common\Ghostwire Tokyo\Snowfall\Binaries\Win64",
        "SteamLibrary\steamapps\common\Ghostwire Tokyo\Snowfall\Binaries\Win64",
        "Games\SteamLibrary\steamapps\common\Ghostwire Tokyo\Snowfall\Binaries\Win64",
        "Program Files\Epic Games\GhostwireTokyo\Snowfall\Binaries\Win64",
        "Epic Games\GhostwireTokyo\Snowfall\Binaries\Win64",
        "XboxGames\Ghostwire- Tokyo\Content\Snowfall\Binaries\WinGDK",
        "XboxGames\Ghostwire Tokyo\Content\Snowfall\Binaries\WinGDK"
    )
    foreach ($d in $drives) {
        foreach ($r in $rels) {
            $cand = Join-Path $d $r
            if (Test-Path $cand) { $binTargets += $cand }
        }
    }
}

$StartupIntroMovies = @(
    "Bethesda_Splashscreen_4K_Stereo_White.bk2",
    "Bethesda_splashscreen_glitch_4K_stereo.bk2",
    "TGW_eat_output.bk2",
    "TGW_rolling_output.bk2",
    "TGW_wake_short_0616.bk2"
)

foreach ($bin in ($binTargets | Select-Object -Unique)) {
    foreach ($modsRel in @("ue4ss\Mods", "Mods")) {
        $modDir = Join-Path $bin "$modsRel\$ModName"
        if (Test-Path $modDir) {
            Remove-Item -Path $modDir -Recurse -Force
            Write-Host "[OK] Removed UE4SS mod folder: $modDir" -ForegroundColor Green
        }
        $modsTxt = Join-Path $bin "$modsRel\mods.txt"
        if (Test-Path $modsTxt) {
            $txt = Get-Content -Path $modsTxt -Raw -Encoding UTF8
            if ($txt -match "(?m)^\s*$ModName\s*:") {
                $txt = [regex]::Replace($txt, "(?m)^\s*$ModName\s*:.*\r?\n?", "")
                Set-Content -Path $modsTxt -Value $txt -Encoding UTF8 -NoNewline
                Write-Host "[OK] Removed $ModName from: $modsTxt" -ForegroundColor Green
            }
        }
    }

    # Restore renamed startup intro movies if present
    $snowfallDir = Resolve-Path (Join-Path $bin "..\..") -ErrorAction SilentlyContinue
    if ($snowfallDir) {
        $moviesDir = Join-Path $snowfallDir.Path "Content\Movies"
        if (Test-Path $moviesDir) {
            foreach ($movie in $StartupIntroMovies) {
                $bakMovie = Join-Path $moviesDir "$movie.bak"
                $origMovie = Join-Path $moviesDir $movie
                if ((Test-Path $bakMovie) -and (-not (Test-Path $origMovie))) {
                    Rename-Item -Path $bakMovie -NewName $movie -Force
                    Write-Host "[OK] Restored intro video: $origMovie" -ForegroundColor Green
                }
            }
        }
    }

    # Restore original nvngx_dlss.dll backup if present
    $gameRoot = Resolve-Path (Join-Path $bin "..\..\..") -ErrorAction SilentlyContinue
    if ($gameRoot) {
        $dlssDll = Join-Path $gameRoot.Path "Engine\Plugins\Runtime\Nvidia\DLSS\Binaries\ThirdParty\Win64\nvngx_dlss.dll"
        $dlssBak = "$dlssDll.original.bak"
        if (Test-Path $dlssBak) {
            Copy-Item -Path $dlssBak -Destination $dlssDll -Force
            Write-Host "[OK] Restored original nvngx_dlss.dll from backup: $dlssDll" -ForegroundColor Green
        }
    }
}

Write-Host "`nUninstall complete! Your original config backups remain in GWT_PerfOptimizer_Backups." -ForegroundColor Green
