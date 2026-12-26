#!/usr/bin/env python3
"""Validates all Ghostwire: Tokyo INI presets, Lua files, and PowerShell scripts."""

import os
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PRESETS_DIR = ROOT / "configs" / "presets"

UE5_FORBIDDEN_PREFIXES = (
    "r.Lumen",
    "r.Nanite",
    "r.VirtualShadowMaps",
    "r.Strata",
    "r.Substrate",
)

CRASH_PRONE_PATTERNS = (
    # Setting PoolSize=0 on 6-8GB GPUs in Ghostwire causes DXGI OOM crashes
    re.compile(r"^r\.Streaming\.PoolSize=0$", re.IGNORECASE),
)


def validate_ini_file(path: Path) -> list[str]:
    errors = []
    current_section = None
    seen_keys: dict[str, set[str]] = {}
    lines = path.read_text(encoding="utf-8").splitlines()

    for idx, raw in enumerate(lines, start=1):
        line = raw.strip()
        if not line or line.startswith(";") or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            current_section = line[1:-1].strip()
            if not current_section:
                errors.append(f"{path}:{idx}: Empty section header")
            seen_keys.setdefault(current_section, set())
            continue
        if current_section is None:
            errors.append(f"{path}:{idx}: Key-value pair outside any section: {line}")
            continue
        if "=" not in line:
            errors.append(f"{path}:{idx}: Malformed line (expected key=value): {line}")
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip()
        if not key or val == "":
            errors.append(f"{path}:{idx}: Empty key or value: {line}")
            continue
        if key in seen_keys[current_section]:
            errors.append(f"{path}:{idx}: Duplicate key '{key}' in [{current_section}]")
        seen_keys[current_section].add(key)

        for prefix in UE5_FORBIDDEN_PREFIXES:
            if key.startswith(prefix):
                errors.append(f"{path}:{idx}: Invalid UE5-only CVar in UE4 game: {key}")

        for pat in CRASH_PRONE_PATTERNS:
            if pat.match(f"{key}={val}"):
                errors.append(f"{path}:{idx}: Crash-prone CVar setting: {key}={val}")

        # Validate boolean syntax per UE4 INI section semantics
        if current_section.startswith("/Script/"):
            if val in ("true", "false"):
                errors.append(f"{path}:{idx}: Use 'True'/'False' in {current_section}, got '{val}'")
        elif current_section == "SystemSettings":
            if val in ("True", "False", "true", "false"):
                errors.append(f"{path}:{idx}: Use 1/0 for CVar in [SystemSettings], got '{key}={val}'")

    return errors


def validate_powershell_braces(path: Path) -> list[str]:
    """Basic structural check (balanced braces/parens/brackets) for PowerShell scripts."""
    errors = []
    text = path.read_text(encoding="utf-8")
    # Strip single-line comments and string literals roughly for balance sanity check
    pairs = {"{": "}", "(": ")", "[": "]"}
    stack = []
    in_single = False
    in_double = False
    i = 0
    while i < len(text):
        ch = text[i]
        if ch == "`" and in_double and i + 1 < len(text):
            i += 2
            continue
        if ch == "'" and not in_double:
            in_single = not in_single
        elif ch == '"' and not in_single:
            in_double = not in_double
        elif not in_single and not in_double:
            if ch == "#":
                while i < len(text) and text[i] != "\n":
                    i += 1
                continue
            if ch in pairs:
                stack.append((ch, i))
            elif ch in pairs.values():
                if not stack or pairs[stack[-1][0]] != ch:
                    errors.append(f"{path}: Unmatched closing '{ch}' at offset {i}")
                else:
                    stack.pop()
        i += 1
    if stack:
        errors.append(f"{path}: Unclosed delimiter(s): {[s[0] for s in stack]}")
    return errors


def main() -> int:
    all_errors = []

    expected_presets = ["r7_3700x_rtx5070", "balanced", "rt_optimized", "high_fps"]
    for preset in expected_presets:
        for fname in ("Engine.ini", "Scalability.ini"):
            ini_path = PRESETS_DIR / preset / fname
            if not ini_path.exists():
                all_errors.append(f"Missing required preset file: {ini_path}")
            else:
                all_errors.extend(validate_ini_file(ini_path))

    qol_input = ROOT / "configs" / "qol" / "Input.ini"
    if not qol_input.exists():
        all_errors.append(f"Missing required QoL file: {qol_input}")
    else:
        all_errors.extend(validate_ini_file(qol_input))

    for ps_path in sorted((ROOT / "installer").glob("*.ps1")):
        all_errors.extend(validate_powershell_braces(ps_path))
        ps_text = ps_path.read_text(encoding="utf-8")
        for forbidden_tok in ("Invoke-WebRequest", "DownloadFile", "ExecutionPolicy Bypass", "New-ItemProperty"):
            if forbidden_tok in ps_text:
                all_errors.append(f"{ps_path}: AV-triggering pattern forbidden in release script: '{forbidden_tok}'")

    for bat_path in sorted((ROOT / "installer").glob("*.bat")):
        all_errors.append(f"{bat_path}: .bat wrappers are disallowed to prevent Windows Defender false positives")

    for nip_path in sorted((ROOT / "dlss").glob("*.nip")):
        try:
            tree = ET.parse(nip_path)
            root = tree.getroot()
            if root.tag != "ArrayOfProfile":
                all_errors.append(f"{nip_path}: Expected root <ArrayOfProfile>, got <{root.tag}>")
            exes = [el.text for el in root.findall(".//Executeables/string")]
            if "gwt.exe" not in exes:
                all_errors.append(f"{nip_path}: Missing gwt.exe in <Executeables>")
        except ET.ParseError as exc:
            all_errors.append(f"{nip_path}: Invalid XML: {exc}")

    for fomod_xml in (ROOT / "fomod" / "info.xml", ROOT / "fomod" / "ModuleConfig.xml"):
        if not fomod_xml.exists():
            all_errors.append(f"Missing FOMOD file: {fomod_xml}")
        else:
            try:
                ET.parse(fomod_xml)
            except ET.ParseError as exc:
                all_errors.append(f"{fomod_xml}: Invalid XML: {exc}")

    required_files = [
        ROOT / "README.md",
        ROOT / "CHANGELOG.md",
        ROOT / "installer" / "Install-GWTPerfMod.ps1",
        ROOT / "installer" / "Uninstall-GWTPerfMod.ps1",
        ROOT / "installer" / "Update-DLSS.ps1",
        ROOT / "dlss" / "DLSS_UPGRADE_GUIDE.md",
        ROOT / "dlss" / "GhostwireTokyo_DLSS_Latest_Transformer.nip",
        ROOT / "dlss" / "GhostwireTokyo_DLSS_Latest_DLAA.nip",
        ROOT / "fomod" / "info.xml",
        ROOT / "fomod" / "ModuleConfig.xml",
        ROOT / "nexus" / "NEXUS_MODS_DESCRIPTION.bbcode",
        ROOT / "nexus" / "NEXUS_RELEASE_GUIDE.md",
        ROOT / "scripts" / "build_nexus_release.py",
        ROOT / "ue4ss" / "Mods" / "GWT_PerfOptimizer" / "enabled.txt",
        ROOT / "ue4ss" / "Mods" / "GWT_PerfOptimizer" / "config.lua",
        ROOT / "ue4ss" / "Mods" / "GWT_PerfOptimizer" / "Scripts" / "main.lua",
        ROOT / "ue4ss" / "Mods" / "GWT_PerfOptimizer" / "Scripts" / "profiles.lua",
        ROOT / "ue4ss" / "Mods" / "GWT_PerfOptimizer" / "Scripts" / "cvar_engine.lua",
        ROOT / "ue4ss" / "Mods" / "GWT_PerfOptimizer" / "Scripts" / "dynamic_scaler.lua",
        ROOT / "ue4ss" / "Mods" / "GWT_PerfOptimizer" / "Scripts" / "qol_tweaks.lua",
    ]
    for req in required_files:
        if not req.exists():
            all_errors.append(f"Missing required file: {req}")

    if all_errors:
        print("Validation FAILED:")
        for err in all_errors:
            print(f"  - {err}")
        return 1

    print("INI, PowerShell structure, AV-hygiene, .nip & FOMOD XML, and mod layout validation PASSED (0 errors).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
