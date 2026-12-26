<#
.SYNOPSIS
    Upgrades or restores Ghostwire: Tokyo's nvngx_dlss.dll using NVIDIA's official
    DLSS SDK repository with Authenticode signature verification.
.DESCRIPTION
    Auto-detects Steam, Epic Games Store, and Xbox / PC Game Pass installs, backs up
    the original nvngx_dlss.dll once, downloads the latest official signed NVIDIA
    DLSS 310.x binary (or uses a local DLL via -CustomDlssDll), verifies the NVIDIA
    Corporation digital signature, and replaces the game's outdated DLSS 2.x DLL.
    Also provides optional toggles for NVIDIA's built-in DLSS status overlay.
#>

[CmdletBinding()]
param(
    [string]$BinariesDir,
    [string]$CustomDlssDll,
    [switch]$Restore,
    [switch]$EnableDlssOverlay,
    [switch]$DisableDlssOverlay
)

$ErrorActionPreference = "Stop"

$OfficialNvidiaDlssUrl = "https://github.com/NVIDIA/DLSS/raw/main/lib/Windows_x86_64/rel/nvngx_dlss.dll"
$NgxRegPath = "HKLM:\SOFTWARE\NVIDIA Corporation\Global\NGXCore"

function Set-DlssOverlay {
    param([bool]$Enable)
    try {
        if (-not (Test-Path $NgxRegPath)) {
            New-Item -Path $NgxRegPath -Force | Out-Null
        }
        $val = if ($Enable) { 1024 } else { 0 }
        New-ItemProperty -Path $NgxRegPath -Name "ShowDlssIndicator" -PropertyType DWord -Value $val -Force | Out-Null
        if ($Enable) {
            Write-Host "[OK] Enabled NVIDIA DLSS debug indicator overlay (bottom-left in-game)." -ForegroundColor Green
        } else {
            Write-Host "[OK] Disabled NVIDIA DLSS debug indicator overlay." -ForegroundColor Green
        }
    } catch {
        Write-Host "[ERROR] Toggling the DLSS overlay requires running PowerShell as Administrator." -ForegroundColor Red
        throw
    }
}

if ($EnableDlssOverlay) {
    Set-DlssOverlay -Enable $true
    if (-not $BinariesDir -and -not $CustomDlssDll -and -not $Restore) { return }
}
if ($DisableDlssOverlay) {
    Set-DlssOverlay -Enable $false
    if (-not $BinariesDir -and -not $CustomDlssDll -and -not $Restore) { return }
}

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

# Acquire & verify the new nvngx_dlss.dll
$tempDownload = $null
try {
    if ($CustomDlssDll) {
        if (-not (Test-Path $CustomDlssDll)) {
            throw "Custom DLSS DLL not found: $CustomDlssDll"
        }
        $sourceDll = (Resolve-Path $CustomDlssDll).Path
    } else {
        $tempDownload = Join-Path $env:TEMP "gwt_nvngx_dlss_latest.dll"
        Write-Host "Downloading latest official nvngx_dlss.dll from NVIDIA/DLSS GitHub SDK..." -ForegroundColor Cyan
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $OfficialNvidiaDlssUrl -OutFile $tempDownload -UseBasicParsing
        $sourceDll = $tempDownload
    }

    $signer = Test-NvidiaSignature -DllPath $sourceDll
    $newVer = Get-DllVersionString -DllPath $sourceDll
    Write-Host "[OK] Verified NVIDIA digital signature -> DLSS v$newVer" -ForegroundColor Green

    foreach ($targetDll in $targets) {
        $oldVer = Get-DllVersionString -DllPath $targetDll
        $origBak = "$targetDll.original.bak"
        if (-not (Test-Path $origBak)) {
            Copy-Item -Path $targetDll -Destination $origBak -Force
            Write-Host "[OK] Backed up original DLSS v$oldVer to: $origBak" -ForegroundColor DarkCyan
        }
        Copy-Item -Path $sourceDll -Destination $targetDll -Force
        Write-Host "[OK] Upgraded Ghostwire DLSS: v$oldVer -> v$newVer ($targetDll)" -ForegroundColor Green
    }

    Write-Host ""
    Write-Host "Next step to activate the DLSS Transformer model (and optional DLAA):" -ForegroundColor Cyan
    Write-Host "  - In NVIDIA App: Ghostwire: Tokyo -> DLSS Override - Model Presets = Latest"
    Write-Host "    (and optionally DLSS Override - Super Resolution = DLAA for native 100% AA)"
    Write-Host "  - OR import dlss\GhostwireTokyo_DLSS_Latest_DLAA.nip (or _Transformer.nip)"
    Write-Host "    in NVIDIA Profile Inspector. See dlss\DLSS_UPGRADE_GUIDE.md for details."
} finally {
    if ($tempDownload -and (Test-Path $tempDownload)) {
        Remove-Item -Path $tempDownload -Force -ErrorAction SilentlyContinue
    }
}
