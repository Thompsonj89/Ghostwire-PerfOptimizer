#!/usr/bin/env python3
"""Builds the Nexus Mods Vortex/MO2 FOMOD release archive and verifies all FOMOD paths."""

import re
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSION = "1.1.2"
DIST_ZIP = ROOT / "dist" / f"GWT_PerfOptimizer_v{VERSION}_NexusFOMOD.zip"
BASE_CONFIG_LUA = ROOT / "ue4ss" / "Mods" / "GWT_PerfOptimizer" / "config.lua"
FOMOD_CONFIGS_DIR = ROOT / "fomod" / "configs"

ALLOWED_ZIP_EXTENSIONS = {".ini", ".lua", ".xml", ".nip", ".md", ".txt"}

PRESET_DEFAULTS = {
    "balanced": {"target_fps": 60, "down": 54, "up": 63, "max_fps": 0, "adj_fog": "true"},
    "rt_optimized": {"target_fps": 60, "down": 54, "up": 63, "max_fps": 0, "adj_fog": "true"},
    "high_fps": {"target_fps": 120, "down": 108, "up": 124, "max_fps": 0, "adj_fog": "true"},
    "r7_3700x_rtx5070": {"target_fps": 100, "down": 92, "up": 98, "max_fps": 100, "adj_fog": "false"},
    "stutter_only": {"target_fps": 60, "down": 54, "up": 63, "max_fps": 0, "adj_fog": "true"},
}


def generate_fomod_configs() -> None:
    FOMOD_CONFIGS_DIR.mkdir(parents=True, exist_ok=True)
    base_text = BASE_CONFIG_LUA.read_text(encoding="utf-8")

    for preset, opts in PRESET_DEFAULTS.items():
        text = re.sub(r'default_profile\s*=\s*"[^"]+"', f'default_profile = "{preset}"', base_text)
        text = re.sub(r'target_fps\s*=\s*\d+', f'target_fps = {opts["target_fps"]}', text)
        text = re.sub(r'downgrade_threshold_fps\s*=\s*\d+', f'downgrade_threshold_fps = {opts["down"]}', text)
        text = re.sub(r'upgrade_threshold_fps\s*=\s*\d+', f'upgrade_threshold_fps = {opts["up"]}', text)
        text = re.sub(r'adjust_volumetric_fog\s*=\s*(true|false)', f'adjust_volumetric_fog = {opts["adj_fog"]}', text)
        if opts["max_fps"] > 0:
            text = re.sub(r'\{\s*"t\.MaxFPS"\s*,\s*\d+\s*\}', f'{{ "t.MaxFPS", {opts["max_fps"]} }}', text)
        else:
            text = re.sub(r'\s*\{\s*"t\.MaxFPS"\s*,\s*\d+\s*\},?\n', '\n        -- { "t.MaxFPS", 0 },\n', text)

        out_path = FOMOD_CONFIGS_DIR / f"config_{preset}.lua"
        out_path.write_text(text, encoding="utf-8")


def verify_fomod_references() -> list[str]:
    errors = []
    mod_cfg = ROOT / "fomod" / "ModuleConfig.xml"
    tree = ET.parse(mod_cfg)
    root = tree.getroot()

    for elem in root.iter():
        tag = elem.tag.split("}")[-1]
        if tag in ("file", "folder"):
            src = elem.attrib.get("source", "")
            if not src:
                errors.append(f"Empty source attribute on <{tag}>")
                continue
            rel = Path(*src.replace("\\", "/").split("/"))
            full = ROOT / rel
            if tag == "file" and not full.is_file():
                errors.append(f"Missing FOMOD file source: {src}")
            elif tag == "folder" and not full.is_dir():
                errors.append(f"Missing FOMOD folder source: {src}")
    return errors


def build_zip() -> None:
    DIST_ZIP.parent.mkdir(parents=True, exist_ok=True)
    # Intentionally excludes executable/shell scripts (.ps1/.bat) so browsers,
    # SmartScreen, Windows Defender, and Nexus Mods VirusTotal never flag the archive.
    include_roots = [
        "README.md",
        "CHANGELOG.md",
        "fomod",
        "configs",
        "dlss",
        "ue4ss",
    ]
    count = 0
    with zipfile.ZipFile(DIST_ZIP, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for item in include_roots:
            path = ROOT / item
            if path.is_file():
                if path.suffix.lower() not in ALLOWED_ZIP_EXTENSIONS:
                    raise ValueError(f"Disallowed file type in release zip: {path}")
                zf.write(path, path.relative_to(ROOT).as_posix())
                count += 1
            elif path.is_dir():
                for child in sorted(path.rglob("*")):
                    if child.is_file():
                        if child.suffix.lower() not in ALLOWED_ZIP_EXTENSIONS:
                            raise ValueError(f"Disallowed file type in release zip: {child}")
                        zf.write(child, child.relative_to(ROOT).as_posix())
                        count += 1
    print(f"Built script-free Nexus Mods FOMOD archive: {DIST_ZIP} ({count} files, {DIST_ZIP.stat().st_size:,} bytes)")


def main() -> int:
    generate_fomod_configs()
    errors = verify_fomod_references()
    if errors:
        print("FOMOD verification FAILED:")
        for e in errors:
            print(f"  - {e}")
        return 1
    build_zip()
    return 0


if __name__ == "__main__":
    sys.exit(main())
