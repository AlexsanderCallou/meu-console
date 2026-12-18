#!/usr/bin/env python3
"""Install and configure ES-DE, RetroArch, and PCSX2 for meu-console (idempotent)."""
from __future__ import annotations

import argparse
from datetime import datetime
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import urllib.request
import xml.etree.ElementTree as ET
import zipfile

HOME = Path.home()
XDG_DATA_HOME = Path(os.environ.get("XDG_DATA_HOME") or (HOME / ".local/share"))
APPS_DIR = XDG_DATA_HOME / "applications"
EMU_DIR = XDG_DATA_HOME / "meu-console/emulators"
STEAM_USERDATA = HOME / ".local/share/Steam/userdata"

ESDE_HOME = HOME / "ES-DE"
ESDE_APPIMAGE = EMU_DIR / "ES-DE.AppImage"
ESDE_RELEASE_JSON = "https://gitlab.com/es-de/emulationstation-de/-/raw/master/latest_release.json"

RETROARCH_ID = "org.libretro.RetroArch"
PCSX2_ID = "net.pcsx2.PCSX2"
RETROARCH_CFG_DIR = HOME / ".var/app/org.libretro.RetroArch/config/retroarch"
PCSX2_INI_DIR = HOME / ".var/app/net.pcsx2.PCSX2/config/PCSX2/inis"

LIBRETRO_BUILDBOT = "https://buildbot.libretro.com/nightly/linux/x86_64/latest"
DEFAULT_CORES = (
    "mesen_libretro.so",
    "fceumm_libretro.so",
    "snes9x_libretro.so",
    "swanstation_libretro.so",
)
SYSTEM_SUBDIRS = ("nes", "snes", "psx", "ps2")
MARKER = "Managed by meu-console emulation setup"


def atomic_write(path: Path, content: str, mode: int = 0o644, backup: bool = True) -> bool:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        if path.read_text(encoding="utf-8", errors="replace") == content:
            return False
        if backup:
            stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
            bak = path.with_name(f"{path.name}.bak-{stamp}")
            if bak.exists():
                bak = path.with_name(f"{path.name}.bak-{stamp}-{os.getpid()}")
            shutil.copy2(path, bak)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode="w", encoding="utf-8") as tmp:
        tmp.write(content)
        tmp_path = Path(tmp.name)
    tmp_path.chmod(mode)
    os.replace(tmp_path, path)
    return True


def detect_default_roms_root() -> Path:
    for candidate in (Path("/var/mnt/roms"), Path("/mnt/roms")):
        if candidate.is_dir():
            return candidate
    return Path("/var/mnt/roms")


def prompt_roms_root(explicit: str | None, non_interactive: bool) -> Path:
    if explicit:
        return Path(explicit).expanduser().resolve()
    default = detect_default_roms_root()
    if non_interactive or not sys.stdin.isatty():
        return default.resolve()
    ans = input(f"Emulation storage root path [{default}]: ").strip()
    return (Path(ans).expanduser() if ans else default).resolve()


def create_folder_structure(roms_root: Path) -> list[Path]:
    dirs = [
        roms_root / "bios",
        roms_root / "bios/pcsx2",
        roms_root / "media",
    ]
    for sys_name in SYSTEM_SUBDIRS:
        dirs.append(roms_root / "roms" / sys_name)
        dirs.append(roms_root / "saves" / sys_name)
        dirs.append(roms_root / "states" / sys_name)
    created = []
    for d in dirs:
        if not d.exists():
            d.mkdir(parents=True, exist_ok=True)
            created.append(d)
    return created


def ensure_flatpaks() -> list[str]:
    if not shutil.which("flatpak"):
        raise RuntimeError("flatpak is unavailable on this host")
    installed_raw = subprocess.run(
        ["flatpak", "list", "--app", "--columns=application"],
        capture_output=True,
        text=True,
        check=True,
    ).stdout
    installed = {line.strip() for line in installed_raw.splitlines() if line.strip()}
    missing = [app for app in (RETROARCH_ID, PCSX2_ID) if app not in installed]
    if missing:
        subprocess.run(["flatpak", "install", "--user", "-y", "flathub", *missing], check=True)
    return missing


def ensure_flatpak_overrides(roms_root: Path) -> None:
    if not shutil.which("flatpak"):
        return
    fs_arg = f"--filesystem={roms_root}:rw"
    for app in (RETROARCH_ID, PCSX2_ID):
        subprocess.run(["flatpak", "override", "--user", fs_arg, app], check=True)


def ensure_retroarch_cores(cores_dir: Path | None = None) -> list[str]:
    cores_dir = cores_dir or (RETROARCH_CFG_DIR / "cores")
    cores_dir.mkdir(parents=True, exist_ok=True)
    downloaded = []
    for core in DEFAULT_CORES:
        target = cores_dir / core
        if target.is_file() and target.stat().st_size > 100_000:
            continue
        url = f"{LIBRETRO_BUILDBOT}/{core}.zip"
        req = urllib.request.Request(url, headers={"User-Agent": "meu-console/0.1"})
        data = urllib.request.urlopen(req, timeout=60).read()
        with zipfile.ZipFile(io.BytesIO(data)) as zf:
            zf.extract(core, cores_dir)
        target.chmod(0o755)
        downloaded.append(core)
    return downloaded


def _checksums_match(path: Path, exp_sha256: str, exp_md5: str) -> bool:
    data = path.read_bytes()
    if exp_sha256 and hashlib.sha256(data).hexdigest().lower() != exp_sha256:
        return False
    if exp_md5 and hashlib.md5(data).hexdigest().lower() != exp_md5:
        return False
    return True


def ensure_esde_appimage(dest: Path | None = None) -> str:
    dest = dest or ESDE_APPIMAGE
    dest.parent.mkdir(parents=True, exist_ok=True)
    req = urllib.request.Request(ESDE_RELEASE_JSON, headers={"User-Agent": "meu-console/0.1"})
    manifest = json.loads(urllib.request.urlopen(req, timeout=20).read().decode("utf-8"))
    stable = manifest.get("stable", {})
    version = str(stable.get("version", "unknown"))
    packages = stable.get("packages", [])
    entry = next((p for p in packages if p.get("name") == "LinuxAppImage"), None)
    if not entry:
        entry = next(
            (p for p in packages if "AppImage" in p.get("name", "") and "SteamDeck" not in p.get("name", "")),
            None,
        )
    if not entry:
        raise RuntimeError("Linux x64 AppImage not found in ES-DE release manifest")

    url = str(entry.get("url") or "")
    if not url.startswith("https://"):
        raise RuntimeError(f"Refusing non-HTTPS ES-DE download URL: {url!r}")

    exp_sha256 = str(entry.get("sha256") or "").strip().lower()
    exp_md5 = str(entry.get("md5") or "").strip().lower()
    if not exp_sha256 and not exp_md5:
        raise RuntimeError("ES-DE release manifest entry is missing checksums (sha256/md5)")

    if dest.is_file() and _checksums_match(dest, exp_sha256, exp_md5):
        return version

    tmp = dest.with_suffix(".AppImage.part")
    try:
        dl_req = urllib.request.Request(url, headers={"User-Agent": "meu-console/0.1"})
        h_sha = hashlib.sha256()
        h_md5 = hashlib.md5()
        with urllib.request.urlopen(dl_req, timeout=180) as resp, open(tmp, "wb") as out:
            while True:
                chunk = resp.read(1024 * 1024)
                if not chunk:
                    break
                out.write(chunk)
                h_sha.update(chunk)
                h_md5.update(chunk)
        if exp_sha256 and h_sha.hexdigest().lower() != exp_sha256:
            raise RuntimeError("ES-DE AppImage SHA-256 verification failed")
        if exp_md5 and h_md5.hexdigest().lower() != exp_md5:
            raise RuntimeError("ES-DE AppImage MD5 verification failed")
        tmp.chmod(0o755)
        os.replace(tmp, dest)
    except Exception:
        tmp.unlink(missing_ok=True)
        raise
    return version


def merge_key_value_cfg(existing: str, updates: dict[str, str]) -> str:
    lines = existing.splitlines() if existing else []
    seen: set[str] = set()
    out: list[str] = []
    key_re = re.compile(r"^\s*([A-Za-z0-9_.-]+)\s*=")
    for line in lines:
        m = key_re.match(line)
        if m and m.group(1) in updates:
            k = m.group(1)
            out.append(f'{k} = "{updates[k]}"')
            seen.add(k)
        else:
            out.append(line)
    for k, v in updates.items():
        if k not in seen:
            out.append(f'{k} = "{v}"')
    return "\n".join(out) + "\n"


def configure_retroarch(roms_root: Path, cfg_dir: Path | None = None) -> tuple[bool, bool]:
    cfg_dir = cfg_dir or RETROARCH_CFG_DIR
    cfg_path = cfg_dir / "retroarch.cfg"
    existing = cfg_path.read_text(encoding="utf-8", errors="replace") if cfg_path.is_file() else ""
    updates = {
        "system_directory": str(roms_root / "bios"),
        "savefile_directory": str(roms_root / "saves"),
        "savestate_directory": str(roms_root / "states"),
        "sort_savefiles_enable": "true",
        "sort_savestates_enable": "true",
        "video_fullscreen": "true",
        "video_windowed_fullscreen": "true",
        "video_driver": "glcore",
        "video_shader_enable": "true",
        "aspect_ratio_index": "22",
        "video_force_aspect": "true",
        "menu_driver": "ozone",
        "input_driver": "wayland",
        "input_autodetect_enable": "true",
        "input_joypad_driver": "sdl2",
        "joypad_autoconfig_dir": "/app/share/libretro/autoconfig",
        "pause_nonactive": "false",
        "input_player1_joypad_index": "0",
        "input_player1_analog_dpad_mode": "1",
        "all_users_control_menu": "true",
        # Safe Select-modifier hotkeys (no L3+R3 conflicts with PS1/PS2 games)
        "input_menu_toggle_gamepad_combo": "0",
        "input_quit_gamepad_combo": "0",
        "input_enable_hotkey_btn": "4",
        "input_exit_emulator_btn": "6",
        "input_menu_toggle_btn": "3",
        "input_save_state_btn": "10",
        "input_load_state_btn": "9",
        "quit_press_twice": "false",
        # Standard SDL2 GameController fallback bindings for Player 1
        "input_player1_b_btn": "0",
        "input_player1_a_btn": "1",
        "input_player1_y_btn": "2",
        "input_player1_x_btn": "3",
        "input_player1_select_btn": "4",
        "input_player1_start_btn": "6",
        "input_player1_l3_btn": "7",
        "input_player1_r3_btn": "8",
        "input_player1_l_btn": "9",
        "input_player1_r_btn": "10",
        "input_player1_up_btn": "11",
        "input_player1_down_btn": "12",
        "input_player1_left_btn": "13",
        "input_player1_right_btn": "14",
        "input_player1_l2_axis": "+4",
        "input_player1_r2_axis": "+5",
        "input_player1_l_x_plus_axis": "+0",
        "input_player1_l_x_minus_axis": "-0",
        "input_player1_l_y_plus_axis": "+1",
        "input_player1_l_y_minus_axis": "-1",
        "input_player1_r_x_plus_axis": "+2",
        "input_player1_r_x_minus_axis": "-2",
        "input_player1_r_y_plus_axis": "+3",
        "input_player1_r_y_minus_axis": "-3",
    }
    ra_changed = atomic_write(cfg_path, merge_key_value_cfg(existing, updates))

    swan_path = cfg_dir / "config/SwanStation/SwanStation.opt"
    swan_existing = swan_path.read_text(encoding="utf-8", errors="replace") if swan_path.is_file() else ""
    swan_updates = {
        "swanstation_GPU_Renderer": "OpenGL",
        "swanstation_GPU_ResolutionScale": "4",
        "swanstation_GPU_TrueColor": "true",
        "swanstation_GPU_DisableInterlacing": "true",
        "swanstation_GPU_PGXPEnable": "true",
        "swanstation_GPU_PGXPTextureCorrection": "true",
        "swanstation_GPU_PGXPVertexCache": "true",
        "swanstation_GPU_PGXPColorCorrection": "true",
        "swanstation_GPU_PGXPCulling": "true",
        "swanstation_BIOS_PatchFastBoot": "false",
        "swanstation_MemoryCards_Card1Type": "Libretro",
        "swanstation_MemoryCards_Card2Type": "Shared",
        "swanstation_MemoryCards_UsePlaylistTitle": "true",
    }
    bios_dir = roms_root / "bios"
    if (bios_dir / "scph1001.bin").is_file() and not (bios_dir / "scph5501.bin").is_file():
        swan_updates["swanstation_BIOS_PathNTSCU"] = "scph1001.bin"
    swan_changed = atomic_write(swan_path, merge_key_value_cfg(swan_existing, swan_updates))

    # Core CRT shader presets tuned for 1080p/4K TVs (HD preset for upscaled 4x PS1, 240p CRT for SNES/NES)
    shader_changed = atomic_write(
        cfg_dir / "config/SwanStation/SwanStation.slangp",
        '#reference "/app/share/libretro/shaders/shaders_slang/crt/crt-guest-advanced-hd.slangp"\n',
    )
    crt_240p = '#reference "/app/share/libretro/shaders/shaders_slang/crt/crt-guest-advanced.slangp"\n'
    for core in ("Snes9x", "Mesen", "FCEUmm"):
        if atomic_write(cfg_dir / f"config/{core}/{core}.slangp", crt_240p):
            shader_changed = True
    return ra_changed, (swan_changed or shader_changed)


def merge_ini_sections(existing: str, desired: dict[str, dict[str, str]]) -> str:
    sections: dict[str, list[str]] = {}
    order: list[str] = []
    current = ""
    for line in (existing.splitlines() if existing else []):
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            current = stripped[1:-1]
            if current not in sections:
                sections[current] = []
                order.append(current)
        else:
            if current not in sections:
                sections[current] = []
                order.append(current)
            sections[current].append(line)

    for sec, kv in desired.items():
        if sec not in sections:
            sections[sec] = []
            order.append(sec)
        seen: set[str] = set()
        new_lines: list[str] = []
        for line in sections[sec]:
            m = re.match(r"^\s*([^=;#]+?)\s*=", line)
            if m and m.group(1) in kv:
                k = m.group(1)
                new_lines.append(f"{k} = {kv[k]}")
                seen.add(k)
            else:
                new_lines.append(line)
        for k, v in kv.items():
            if k not in seen:
                new_lines.append(f"{k} = {v}")
        sections[sec] = new_lines

    out: list[str] = []
    for sec in order:
        body = sections[sec]
        if sec:
            out.append(f"[{sec}]")
        while body and body[-1] == "":
            body = body[:-1]
        out.extend(body)
        out.append("")
    return "\n".join(out).rstrip() + "\n"


def build_ps2_superblock() -> bytes:
    """Return an 8192-byte formatted PCSX2 FolderMemoryCard `_pcsx2_superblock`."""
    header = struct.pack(
        "<28s12sHHHHIIIIIIQ32I32IBB",
        b"Sony PS2 Memory Card Format ",
        b"1.2.0.0\x00\x00\x00\x00\x00",
        512,        # page_len
        2,          # pages_per_cluster
        16,         # pages_per_block
        0xFF00,     # unused
        8192,       # clusters_per_card (standard 8 MB virtual card layout)
        41,         # alloc_offset
        8135,       # alloc_end
        0,          # rootdir_cluster
        1023,       # backup_block1
        1022,       # backup_block2
        0,          # padding0x48
        8, *([0xFFFFFFFF] * 31),   # ifc_list
        *([0xFFFFFFFF] * 32),      # bad_block_list
        2,          # card_type (PS2)
        0x2B,       # card_flags (ECC + bad block + erase zeroes)
    )
    return header + b"\xff" * (8192 - len(header))


def _is_unformatted_ps2_file(path: Path) -> bool:
    if not path.is_file() or path.stat().st_size == 0:
        return False
    with open(path, "rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            if any(b != 0xFF for b in chunk):
                return False
    return True


def ensure_ps2_memory_cards(roms_root: Path) -> bool:
    """Ensure pre-formatted PCSX2 folder memory cards exist for Slots 1 and 2."""
    ps2_saves = roms_root / "saves/ps2"
    ps2_saves.mkdir(parents=True, exist_ok=True)
    superblock = build_ps2_superblock()
    changed = False

    for name in ("Mcd001.ps2", "Mcd002.ps2"):
        target = ps2_saves / name
        if target.is_file():
            if not _is_unformatted_ps2_file(target):
                continue
            target.unlink()
        target.mkdir(exist_ok=True)
        sb_file = target / "_pcsx2_superblock"
        if sb_file.is_file() and sb_file.stat().st_size == len(superblock) and sb_file.read_bytes()[0x16] == 0x6F:
            continue
        tmp_path: Path | None = None
        try:
            with tempfile.NamedTemporaryFile(dir=target, delete=False, mode="wb") as tmp:
                tmp.write(superblock)
                tmp_path = Path(tmp.name)
            tmp_path.chmod(0o644)
            os.replace(tmp_path, sb_file)
        except Exception:
            if tmp_path is not None:
                tmp_path.unlink(missing_ok=True)
            raise
        changed = True

    return changed


def configure_pcsx2(roms_root: Path, ini_dir: Path | None = None) -> bool:
    ini_dir = ini_dir or PCSX2_INI_DIR
    ini_path = ini_dir / "PCSX2.ini"
    existing = ini_path.read_text(encoding="utf-8", errors="replace") if ini_path.is_file() else ""
    desired = {
        "UI": {
            "SettingsVersion": "1",
            "SetupWizardIncomplete": "false",
            "StartFullscreen": "true",
            "ConfirmShutdown": "false",
            "HideMouseCursor": "true",
            "StartPaused": "false",
            "Theme": "darkfusion",
        },
        "Folders": {
            "Bios": str(roms_root / "bios/pcsx2"),
            "MemoryCards": str(roms_root / "saves/ps2"),
            "SaveStates": str(roms_root / "states/ps2"),
        },
        "EmuCore": {
            "EnableWideScreenPatches": "true",
            "EnableNoInterlacingPatches": "true",
        },
        "EmuCore/GS": {
            "Renderer": "14",
            "upscale_multiplier": "4",
            "MaxAnisotropy": "16",
            "PCRTCAntiBlur": "true",
            "AspectRatio": "16:9",
            "deinterlace_mode": "0",
            "CASMode": "1",
            "CASSharpness": "35",
            "fxaa": "true",
        },
        "MemoryCards": {
            "Slot1_Enable": "true",
            "Slot1_Filename": "Mcd001.ps2",
            "Slot2_Enable": "true",
            "Slot2_Filename": "Mcd002.ps2",
        },
        "InputSources": {
            "SDL": "true",
            "SDLControllerEnhancedMode": "true",
        },
        "Pad1": {
            "Type": "DualShock2",
            "Up": "SDL-0/DPadUp",
            "Right": "SDL-0/DPadRight",
            "Down": "SDL-0/DPadDown",
            "Left": "SDL-0/DPadLeft",
            "Triangle": "SDL-0/FaceNorth",
            "Circle": "SDL-0/FaceEast",
            "Cross": "SDL-0/FaceSouth",
            "Square": "SDL-0/FaceWest",
            "Select": "SDL-0/Back",
            "Start": "SDL-0/Start",
            "L1": "SDL-0/LeftShoulder",
            "L2": "SDL-0/+LeftTrigger",
            "R1": "SDL-0/RightShoulder",
            "R2": "SDL-0/+RightTrigger",
            "L3": "SDL-0/LeftStick",
            "R3": "SDL-0/RightStick",
            "LUp": "SDL-0/-LeftY",
            "LRight": "SDL-0/+LeftX",
            "LDown": "SDL-0/+LeftY",
            "LLeft": "SDL-0/-LeftX",
            "RUp": "SDL-0/-RightY",
            "RRight": "SDL-0/+RightX",
            "RDown": "SDL-0/+RightY",
            "RLeft": "SDL-0/-RightX",
            "LargeMotor": "SDL-0/LargeMotor",
            "SmallMotor": "SDL-0/SmallMotor",
        },
        "Hotkeys": {
            "ShutdownVM": "SDL-0/Back & SDL-0/Start",
            "OpenPauseMenu": "SDL-0/Back & SDL-0/FaceNorth",
            "SaveStateToSlot": "SDL-0/Back & SDL-0/RightShoulder",
            "LoadStateFromSlot": "SDL-0/Back & SDL-0/LeftShoulder",
        },
    }
    ini_changed = atomic_write(ini_path, merge_ini_sections(existing, desired))
    mcd_changed = ensure_ps2_memory_cards(roms_root)
    return ini_changed or mcd_changed


def _update_esde_settings_xml(
    existing: str,
    strings: dict[str, str],
    bools: dict[str, str],
    default_strings: dict[str, str] | None = None,
) -> str:
    body = existing.strip()
    if body:
        body_no_decl = re.sub(r"^\s*<\?xml[^>]*\?>\s*", "", body)
        root = ET.fromstring(f"<settings>{body_no_decl}</settings>")
    else:
        root = ET.Element("settings")

    for tag, mapping in (("string", strings), ("bool", bools)):
        for name, val in mapping.items():
            elem = next((el for el in root.findall(tag) if el.attrib.get("name") == name), None)
            if elem is None:
                elem = ET.SubElement(root, tag, {"name": name, "value": val})
            else:
                elem.attrib["value"] = val

    for name, val in (default_strings or {}).items():
        elem = next((el for el in root.findall("string") if el.attrib.get("name") == name), None)
        if elem is None:
            ET.SubElement(root, "string", {"name": name, "value": val})

    lines = ['<?xml version="1.0"?>']
    for child in root:
        child.tail = None
        lines.append(ET.tostring(child, encoding="unicode"))
    return "\n".join(lines) + "\n"


def _set_gamelist_alt_emulator(gamelist_path: Path, label: str) -> bool:
    if gamelist_path.is_file():
        raw = gamelist_path.read_text(encoding="utf-8", errors="replace").strip()
        body_no_decl = re.sub(r"^\s*<\?xml[^>]*\?>\s*", "", raw)
        wrapper = ET.fromstring(f"<wrapper>{body_no_decl}</wrapper>") if body_no_decl else ET.Element("wrapper")
        root = wrapper.find("gameList")
        if root is None:
            root = ET.Element("gameList")
    else:
        root = ET.Element("gameList")
    alt = root.find("alternativeEmulator")
    if alt is None:
        alt = ET.Element("alternativeEmulator")
        root.insert(0, alt)
    lbl = alt.find("label")
    if lbl is None:
        lbl = ET.SubElement(alt, "label")
    lbl.text = label
    ET.indent(root, space="  ")
    content = '<?xml version="1.0"?>\n' + ET.tostring(root, encoding="unicode") + "\n"
    return atomic_write(gamelist_path, content)


def configure_esde(roms_root: Path, esde_home: Path | None = None) -> dict[str, bool]:
    esde_home = esde_home or ESDE_HOME
    settings_path = esde_home / "settings/es_settings.xml"
    existing = settings_path.read_text(encoding="utf-8", errors="replace") if settings_path.is_file() else ""
    default_theme = (
        "art-book-next-es-de"
        if (esde_home / "themes/art-book-next-es-de").is_dir()
        else "slate-es-de"
    )
    settings_xml = _update_esde_settings_xml(
        existing,
        strings={
            "ROMDirectory": str(roms_root / "roms"),
            "MediaDirectory": str(roms_root / "media"),
        },
        bools={
            "ScrapeRatings": "false",
        },
        default_strings={"Theme": default_theme},
    )
    settings_changed = atomic_write(settings_path, settings_xml)
    psx_changed = _set_gamelist_alt_emulator(esde_home / "gamelists/psx/gamelist.xml", "SwanStation")
    ps2_changed = _set_gamelist_alt_emulator(esde_home / "gamelists/ps2/gamelist.xml", "PCSX2 (Standalone)")
    return {
        "es_settings": settings_changed,
        "psx_alt_emulator": psx_changed,
        "ps2_alt_emulator": ps2_changed,
    }


def extract_esde_icon(appimage: Path, dest_icon: Path) -> Path | None:
    if dest_icon.is_file():
        return dest_icon
    if not appimage.is_file():
        return None
    with tempfile.TemporaryDirectory() as td:
        try:
            res = subprocess.run(
                [str(appimage), "--appimage-extract", "usr/share/icons/hicolor/256x256/apps/org.es_de.frontend.png"],
                cwd=td,
                capture_output=True,
                timeout=15,
            )
        except (OSError, subprocess.TimeoutExpired):
            return None
        candidate = Path(td) / "squashfs-root/usr/share/icons/hicolor/256x256/apps/org.es_de.frontend.png"
        if res.returncode == 0 and candidate.is_file():
            dest_icon.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(candidate, dest_icon)
            return dest_icon
    return None


def create_steam_launcher(appimage: Path | None = None, apps_dir: Path | None = None) -> Path:
    appimage = appimage or ESDE_APPIMAGE
    apps_dir = apps_dir or APPS_DIR
    launcher = appimage.parent / "launch-es-de.sh"
    icon_path = extract_esde_icon(appimage, appimage.parent / "es-de-icon.png")
    icon_val = str(icon_path) if icon_path else "applications-games"

    launcher_body = (
        "#!/usr/bin/env bash\n"
        f"# {MARKER}\n"
        "set -eu\n"
        f'exec {shlex.quote(str(appimage))} --no-splash "$@"\n'
    )
    atomic_write(launcher, launcher_body, mode=0o755)
    subprocess.run(["bash", "-n", str(launcher)], check=True)

    desktop = apps_dir / "meu-console-es-de.desktop"
    desktop_body = (
        "[Desktop Entry]\n"
        f"# {MARKER}\n"
        "Type=Application\n"
        "Name=Emulators\n"
        f'Exec="{launcher}"\n'
        f"Icon={icon_val}\n"
        "Terminal=false\n"
        "Categories=Game;\n"
    )
    atomic_write(desktop, desktop_body, mode=0o644)
    return desktop


def steam_has_esde(userdata: Path | None = None) -> bool:
    userdata = userdata or STEAM_USERDATA
    needle = b"meu-console-es-de.desktop"
    return any(
        needle in f.read_bytes()
        for f in userdata.glob("*/config/shortcuts.vdf")
        if f.is_file()
    )


def register_in_steam(desktop: Path, userdata: Path | None = None) -> str:
    if steam_has_esde(userdata=userdata):
        return "already-registered"
    steamos_bin = shutil.which("steamos-add-to-steam")
    systemd_run = shutil.which("systemd-run")
    if not steamos_bin or not systemd_run:
        return "manual-required"
    try:
        res = subprocess.run(
            [
                systemd_run, "--user", "--wait", "--collect",
                f"--unit=meu-console-es-de-{time.time_ns()}",
                "--property=Type=exec",
                steamos_bin,
                str(desktop),
            ],
            capture_output=True,
            text=True,
            timeout=25,
        )
    except subprocess.TimeoutExpired:
        return "timeout"
    if res.returncode != 0:
        return f"failed: {res.stderr.strip()}"
    for _ in range(16):
        if steam_has_esde(userdata=userdata):
            return "registered"
        time.sleep(0.5)
    return "pending-steam-flush"


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Configure ES-DE, RetroArch, and PCSX2 for meu-console.")
    p.add_argument("--roms-root", help="Root path for roms/, bios/, saves/, states/, and media/.")
    p.add_argument("--non-interactive", action="store_true", help="Accept detected default paths without prompting.")
    p.add_argument("--skip-install", action="store_true", help="Skip Flatpak, core, and ES-DE AppImage downloads.")
    p.add_argument("--prepare-only", action="store_true", help="Prepare files and configs without calling Steam.")
    return p.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    roms_root = prompt_roms_root(args.roms_root, args.non_interactive)
    created_dirs = create_folder_structure(roms_root)

    installed_flatpaks: list[str] = []
    downloaded_cores: list[str] = []
    esde_version = "skipped"
    if not args.skip_install:
        installed_flatpaks = ensure_flatpaks()
        downloaded_cores = ensure_retroarch_cores()
        esde_version = ensure_esde_appimage()
    ensure_flatpak_overrides(roms_root)

    ra_changed, swan_changed = configure_retroarch(roms_root)
    pcsx2_changed = configure_pcsx2(roms_root)
    esde_changes = configure_esde(roms_root)
    desktop = create_steam_launcher()
    steam_status = "skipped-prepare-only" if args.prepare_only else register_in_steam(desktop)

    print(
        json.dumps(
            {
                "roms_root": str(roms_root),
                "directories_created": [str(d) for d in created_dirs],
                "flatpaks_installed": installed_flatpaks,
                "retroarch_cores_downloaded": downloaded_cores,
                "es_de_version": esde_version,
                "retroarch_updated": ra_changed,
                "swanstation_updated": swan_changed,
                "pcsx2_updated": pcsx2_changed,
                "es_de_config": esde_changes,
                "desktop_entry": str(desktop),
                "steam_status": steam_status,
            },
            indent=2,
        ),
        flush=True,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
