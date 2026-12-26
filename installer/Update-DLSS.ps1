<#
.SYNOPSIS
    Safely installs or restores a user-provided NVIDIA nvngx_dlss.dll for
    Ghostwire: Tokyo with Authenticode signature verification.
.DESCRIPTION
    Local-only helper (no network downloads, no registry writes).
    Auto-detects Steam, Epic Games Store, and Xbox / PC Game Pass installs,
    verifies that your downloaded nvngx_dlss.dll carries a valid "NVIDIA Corporation"
    Authenticode digital signature, backs up the game's original DLL once, and
    swaps in the verified file.

    Download the latest official nvngx_dlss.dll directly from NVIDIA's GitHub SDK:
    https://github.com/NVIDIA/DLSS/blob/main/lib/Windows_x86_64/rel/nvngx_dlss.dll
    and place it in the dlss\ folder (or pass -SourceDll "C:\path\to\nvngx_dlss.dll").
#>

[CmdletBinding()]
param(
    [string]$BinariesDir,
    [string]$SourceDll,
    [switch]$Restore
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot  = Split-Path -Parent $ScriptDir

function Find-GameDlssDllPaths {
    param([string]$HintBinariesDir)
    $found = New-Object System.Collections.Generic.List[string]
    $relFromRoot = "Engine\Plugins\Runtime\Nvidia\DLSS\Binaries\ThirdParty\Win64\nvngx_dlss.dll"

    if ($HintBinariesDir) {
        $rootCandidate = Resolve-Path (Join-Path $HintBinariesDir "..\..\..") -ErrorAction SilentlyContinue
        if ($rootCandidate) {
            $dllPath = Join-Path $rootCandidate.Path $relFromRoot
            if (Test-Path $dllPath) { $found.Add($dllPath) }
        }
        return $found | Select-Object -Unique
    }

    $drives = Get-PSDrive -PSProvider FileSystem | Select-Object -ExpandProperty Root
    $gameRoots = @(
        "Program Files (x86)\Steam\steamapps\common\Ghostwire Tokyo",
        "SteamLibrary\steamapps\common\Ghostwire Tokyo",
        "Games\SteamLibrary\steamapps\common\Ghostwire Tokyo",
        "Program Files\Epic Games\GhostwireTokyo",
        "Epic Games\GhostwireTokyo",
        "XboxGames\Ghostwire- Tokyo\Content",
        "XboxGames\Ghostwire Tokyo\Content"
    )
    foreach ($drive in $drives) {
        foreach ($relRoot in $gameRoots) {
            $candidate = Join-Path (Join-Path $drive $relRoot) $relFromRoot
            if (Test-Path $candidate) { $found.Add($candidate) }
        }
    }
    return $found | Select-Object -Unique
}

function Test-NvidiaSignature {
    param([string]$DllPath)
    $sig = Get-AuthenticodeSignature -FilePath $DllPath
    if ($sig.Status -ne "Valid") {
        throw "Authenticode signature check failed for $DllPath (Status: $($sig.Status)). Aborting for safety."
    }
    $subject = $sig.SignerCertificate.Subject
    if ($subject -notmatch "NVIDIA Corporation") {
        throw "DLL is not signed by NVIDIA Corporation (Signer: $subject). Aborting for safety."
    }
    return $subject
}

function Get-DllVersionString {
    param([string]$DllPath)
    if (-not (Test-Path $DllPath)) { return "missing" }
    $info = (Get-Item $DllPath).VersionInfo
    if ($info.FileVersion) { return $info.FileVersion.Trim() }
    return "$($info.FileMajorPart).$($info.FileMinorPart).$($info.FileBuildPart).$($info.FilePrivatePart)"
}

$targets = @(Find-GameDlssDllPaths -HintBinariesDir $BinariesDir)
if ($targets.Count -eq 0) {
    Write-Host "[WARN] Could not auto-locate Ghostwire: Tokyo's nvngx_dlss.dll." -ForegroundColor Yellow
    Write-Host "       Expected path: <GameRoot>\Engine\Plugins\Runtime\Nvidia\DLSS\Binaries\ThirdParty\Win64\nvngx_dlss.dll"
    return
}

if ($Restore) {
    foreach ($dll in $targets) {
        $bak = "$dll.original.bak"
        if (Test-Path $bak) {
            Copy-Item -Path $bak -Destination $dll -Force
            Write-Host "[OK] Restored original DLSS DLL ($(Get-DllVersionString $dll)) at: $dll" -ForegroundColor Green
        } else {
            Write-Host "[SKIP] No original backup found at: $bak" -ForegroundColor Yellow
        }
    }
    return
}

# Locate user-provided local nvngx_dlss.dll (no automatic internet downloads)
if (-not $SourceDll) {
    $candidates = @(
        (Join-Path $RepoRoot "dlss\nvngx_dlss.dll"),
        (Join-Path $ScriptDir "nvngx_dlss.dll"),
        (Join-Path $env:USERPROFILE "Downloads\nvngx_dlss.dll")
    )
    foreach ($cand in $candidates) {
        if (Test-Path $cand) {
            $SourceDll = $cand
            break
        }
    }
}

if (-not $SourceDll -or -not (Test-Path $SourceDll)) {
    Write-Host "[INFO] No local nvngx_dlss.dll found to install." -ForegroundColor Yellow
    Write-Host "       1. Download the official NVIDIA DLSS DLL from:" -ForegroundColor Cyan
    Write-Host "          https://github.com/NVIDIA/DLSS/blob/main/lib/Windows_x86_64/rel/nvngx_dlss.dll"
    Write-Host "          (Click the Download raw file button)"
    Write-Host "       2. Leave it in your Downloads folder (or copy it into the mod's dlss\ folder),"
    Write-Host "          then re-run: .\Update-DLSS.ps1"
    Write-Host "       (Or use DLSS Swapper from GitHub: beeradmoore/dlss-swapper)" -ForegroundColor DarkCyan
    return
}

$resolvedSource = (Resolve-Path $SourceDll).Path
$null = Test-NvidiaSignature -DllPath $resolvedSource
$newVer = Get-DllVersionString -DllPath $resolvedSource
Write-Host "[OK] Verified NVIDIA Corporation digital signature -> DLSS v$newVer" -ForegroundColor Green

foreach ($targetDll in $targets) {
    $oldVer = Get-DllVersionString -DllPath $targetDll
    $origBak = "$targetDll.original.bak"
    if (-not (Test-Path $origBak)) {
        Copy-Item -Path $targetDll -Destination $origBak -Force
        Write-Host "[OK] Backed up original DLSS v$oldVer to: $origBak" -ForegroundColor DarkCyan
    }
    Copy-Item -Path $resolvedSource -Destination $targetDll -Force
    Write-Host "[OK] Upgraded Ghostwire DLSS: v$oldVer -> v$newVer ($targetDll)" -ForegroundColor Green
}

Write-Host ""
Write-Host "Next step to activate the DLSS Transformer model (and optional DLAA):" -ForegroundColor Cyan
Write-Host "  - In NVIDIA App: Ghostwire: Tokyo -> DLSS Override - Model Presets = Latest"
Write-Host "    (and optionally DLSS Override - Super Resolution = DLAA for native 100% AA)"
Write-Host "  - OR import dlss\GhostwireTokyo_DLSS_Latest_DLAA.nip (or _Transformer.nip)"
Write-Host "    in NVIDIA Profile Inspector. See dlss\DLSS_UPGRADE_GUIDE.md for details."
