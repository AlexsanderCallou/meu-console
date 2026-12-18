#!/usr/bin/env bats
load helpers
setup() { setup_isolated; }

@test "setup-emulation.py resolves relative roms-root and creates folder structure without touching user ROM/BIOS files" {
  python3 - "$REPO/tools/setup-emulation.py" "$BATS_TEST_TMPDIR" <<'PY'
import importlib.util
import os
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("se", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

base = Path(sys.argv[2])
os.chdir(base)
resolved = mod.prompt_roms_root("./relative-ssd", non_interactive=True)
assert resolved.is_absolute() and resolved == (base / "relative-ssd").resolve()

# Pre-seed user ROM/BIOS files to verify Requirement 2 (never moved/extracted/renamed)
(resolved / "roms/psx").mkdir(parents=True, exist_ok=True)
(resolved / "bios").mkdir(parents=True, exist_ok=True)
user_arc = resolved / "roms/psx/Custom Game (USA).7z"
user_bios = resolved / "bios/custom_bios.bin"
user_arc.write_bytes(b"7z-placeholder")
user_bios.write_bytes(b"bios-placeholder")

created_first = mod.create_folder_structure(resolved)
assert len(created_first) >= 13
for sub in ("roms/nes", "roms/snes", "roms/psx", "roms/ps2", "bios/pcsx2", "saves/ps2", "states/psx", "media"):
    assert (resolved / sub).is_dir(), f"missing {sub}"

assert user_arc.read_bytes() == b"7z-placeholder"
assert user_bios.read_bytes() == b"bios-placeholder"
assert mod.create_folder_structure(resolved) == []
PY
}

@test "setup-emulation.py configures RetroArch, PCSX2, and ES-DE (including legacy multi-root gamelist) with backups and idempotency" {
  python3 - "$REPO/tools/setup-emulation.py" "$BATS_TEST_TMPDIR/ssd" "$BATS_TEST_TMPDIR/home" <<'PY'
import importlib.util
import os
import subprocess
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("se", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

ssd = Path(sys.argv[2])
fake_home = Path(sys.argv[3])
ra_dir = fake_home / "ra"
pcsx2_dir = fake_home / "pcsx2"
esde_dir = fake_home / "ES-DE"

# Pre-seed existing user settings across every config file
(ra_dir / "config/SwanStation").mkdir(parents=True)
(ra_dir / "retroarch.cfg").write_text('custom_user_key = "keep_me"\nvideo_fullscreen = "false"\n', encoding="utf-8")
(ra_dir / "config/SwanStation/SwanStation.opt").write_text(
    'custom_opt = "keep"\nswanstation_GPU_Renderer = "Vulkan"\nswanstation_GPU_ResolutionScale = "1"\n',
    encoding="utf-8",
)
(ra_dir / "config/SwanStation/SwanStation.slangp").write_text('#reference "/old/shader.slangp"\n', encoding="utf-8")

pcsx2_dir.mkdir(parents=True)
(pcsx2_dir / "PCSX2.ini").write_text("[CustomSection]\nKeep = yes\n[EmuCore/GS]\nRenderer = 12\n", encoding="utf-8")

(esde_dir / "settings").mkdir(parents=True)
(esde_dir / "settings/es_settings.xml").write_text(
    '<?xml version="1.0"?>\n<string name="Theme" value="linear-es-de" />\n<string name="ROMDirectory" value="/old/roms" />\n',
    encoding="utf-8",
)
# Legacy multi-root gamelist.xml (top-level <alternativeEmulator> sibling of <gameList>)
(esde_dir / "gamelists/psx").mkdir(parents=True)
(esde_dir / "gamelists/psx/gamelist.xml").write_text(
    '<?xml version="1.0"?>\n<alternativeEmulator><label>Beetle PSX</label></alternativeEmulator>\n'
    '<gameList>\n  <game><path>./Test.cue</path><name>Test</name></game>\n</gameList>\n',
    encoding="utf-8",
)
(esde_dir / "gamelists/ps2").mkdir(parents=True)
(esde_dir / "gamelists/ps2/gamelist.xml").write_text(
    '<?xml version="1.0"?>\n<gameList>\n  <game><path>./PS2Game.iso</path><name>PS2Game</name></game>\n</gameList>\n',
    encoding="utf-8",
)

# First run: merges cleanly and creates 1 backup per pre-existing file
assert mod.configure_retroarch(ssd, cfg_dir=ra_dir) == (True, True)
ra_text = (ra_dir / "retroarch.cfg").read_text(encoding="utf-8")
assert 'custom_user_key = "keep_me"' in ra_text
assert f'system_directory = "{ssd / "bios"}"' in ra_text
assert 'video_fullscreen = "true"' in ra_text
assert 'video_windowed_fullscreen = "true"' in ra_text
assert 'video_driver = "glcore"' in ra_text
assert 'video_shader_enable = "true"' in ra_text
assert 'aspect_ratio_index = "22"' in ra_text
assert 'video_force_aspect = "true"' in ra_text
assert 'input_driver = "wayland"' in ra_text
assert 'pause_nonactive = "false"' in ra_text
assert 'input_joypad_driver = "sdl2"' in ra_text
assert 'joypad_autoconfig_dir = "/app/share/libretro/autoconfig"' in ra_text
assert 'input_player1_analog_dpad_mode = "1"' in ra_text
for k, v in (
    ("input_player1_b_btn", "0"), ("input_player1_a_btn", "1"),
    ("input_player1_y_btn", "2"), ("input_player1_x_btn", "3"),
    ("input_player1_select_btn", "4"), ("input_player1_start_btn", "6"),
    ("input_player1_l3_btn", "7"), ("input_player1_r3_btn", "8"),
    ("input_player1_l_btn", "9"), ("input_player1_r_btn", "10"),
    ("input_player1_up_btn", "11"), ("input_player1_down_btn", "12"),
    ("input_player1_left_btn", "13"), ("input_player1_right_btn", "14"),
    ("input_player1_l2_axis", "+4"), ("input_player1_r2_axis", "+5"),
    ("input_player1_l_x_plus_axis", "+0"), ("input_player1_l_x_minus_axis", "-0"),
    ("input_player1_l_y_plus_axis", "+1"), ("input_player1_l_y_minus_axis", "-1"),
    ("input_player1_r_x_plus_axis", "+2"), ("input_player1_r_x_minus_axis", "-2"),
    ("input_player1_r_y_plus_axis", "+3"), ("input_player1_r_y_minus_axis", "-3"),
):
    assert f'{k} = "{v}"' in ra_text, f"missing {k}={v}"
assert 'input_menu_toggle_gamepad_combo = "0"' in ra_text
assert 'input_quit_gamepad_combo = "0"' in ra_text
assert 'input_enable_hotkey_btn = "4"' in ra_text
assert 'input_exit_emulator_btn = "6"' in ra_text
assert 'input_menu_toggle_btn = "3"' in ra_text
assert 'input_save_state_btn = "10"' in ra_text
assert 'input_load_state_btn = "9"' in ra_text
swan_text = (ra_dir / "config/SwanStation/SwanStation.opt").read_text(encoding="utf-8")
assert 'custom_opt = "keep"' in swan_text
assert 'swanstation_GPU_Renderer = "OpenGL"' in swan_text
assert 'swanstation_GPU_ResolutionScale = "4"' in swan_text
assert 'swanstation_GPU_TrueColor = "true"' in swan_text
assert 'swanstation_GPU_DisableInterlacing = "true"' in swan_text
assert 'swanstation_GPU_PGXPEnable = "true"' in swan_text
assert 'swanstation_GPU_PGXPTextureCorrection = "true"' in swan_text
assert 'swanstation_GPU_PGXPVertexCache = "true"' in swan_text
assert 'swanstation_GPU_PGXPColorCorrection = "true"' in swan_text
assert 'swanstation_GPU_PGXPCulling = "true"' in swan_text
assert 'swanstation_MemoryCards_Card1Type = "Libretro"' in swan_text
assert 'swanstation_MemoryCards_Card2Type = "Shared"' in swan_text
assert 'swanstation_MemoryCards_UsePlaylistTitle = "true"' in swan_text
assert "swanstation_BIOS_PathNTSCU" not in swan_text
shader_text = (ra_dir / "config/SwanStation/SwanStation.slangp").read_text(encoding="utf-8")
assert shader_text == '#reference "/app/share/libretro/shaders/shaders_slang/crt/crt-guest-advanced-hd.slangp"\n'
for core in ("Snes9x", "Mesen", "FCEUmm"):
    preset = (ra_dir / f"config/{core}/{core}.slangp").read_text(encoding="utf-8")
    assert preset == '#reference "/app/share/libretro/shaders/shaders_slang/crt/crt-guest-advanced.slangp"\n'
assert len(list(ra_dir.glob("retroarch.cfg.bak-*"))) == 1
assert len(list((ra_dir / "config/SwanStation").glob("SwanStation.opt.bak-*"))) == 1
assert len(list((ra_dir / "config/SwanStation").glob("SwanStation.slangp.bak-*"))) == 1

assert mod.configure_pcsx2(ssd, ini_dir=pcsx2_dir) is True
import configparser
cp = configparser.ConfigParser(interpolation=None)
cp.optionxform = str
cp.read(pcsx2_dir / "PCSX2.ini", encoding="utf-8")
assert cp.get("CustomSection", "Keep") == "yes"
assert cp.get("UI", "SetupWizardIncomplete") == "false"
assert cp.get("Folders", "Bios") == str(ssd / "bios/pcsx2")
assert cp.get("EmuCore", "EnableWideScreenPatches") == "true"
assert cp.get("EmuCore", "EnableNoInterlacingPatches") == "true"
assert cp.get("EmuCore/GS", "Renderer") == "14"
assert cp.get("EmuCore/GS", "upscale_multiplier") == "4"
assert cp.get("EmuCore/GS", "MaxAnisotropy") == "16"
assert cp.get("EmuCore/GS", "PCRTCAntiBlur") == "true"
assert cp.get("EmuCore/GS", "AspectRatio") == "16:9"
assert cp.get("EmuCore/GS", "deinterlace_mode") == "0"
assert cp.get("EmuCore/GS", "CASMode") == "1"
assert cp.get("EmuCore/GS", "CASSharpness") == "35"
assert cp.get("EmuCore/GS", "fxaa") == "true"
assert cp.get("Hotkeys", "ShutdownVM") == "SDL-0/Back & SDL-0/Start"
assert cp.get("Hotkeys", "OpenPauseMenu") == "SDL-0/Back & SDL-0/FaceNorth"
assert cp.get("Hotkeys", "SaveStateToSlot") == "SDL-0/Back & SDL-0/RightShoulder"
assert cp.get("Hotkeys", "LoadStateFromSlot") == "SDL-0/Back & SDL-0/LeftShoulder"
assert len(list(pcsx2_dir.glob("PCSX2.ini.bak-*"))) == 1
for mcd_name in ("Mcd001.ps2", "Mcd002.ps2"):
    sb_file = ssd / "saves/ps2" / mcd_name / "_pcsx2_superblock"
    assert sb_file.is_file()
    sb_bytes = sb_file.read_bytes()
    assert len(sb_bytes) == 8192
    assert sb_bytes.startswith(b"Sony PS2 Memory Card Format 1.2.0.0")
    assert sb_bytes[0x16] == 0x6F

es_res = mod.configure_esde(ssd, esde_home=esde_dir)
assert es_res == {"es_settings": True, "psx_alt_emulator": True, "ps2_alt_emulator": True}
es_xml = (esde_dir / "settings/es_settings.xml").read_text(encoding="utf-8")
assert 'name="Theme" value="linear-es-de"' in es_xml
assert f'name="ROMDirectory" value="{ssd / "roms"}"' in es_xml
assert f'name="MediaDirectory" value="{ssd / "media"}"' in es_xml
psx_gl = (esde_dir / "gamelists/psx/gamelist.xml").read_text(encoding="utf-8")
assert "<label>SwanStation</label>" in psx_gl
assert "<name>Test</name>" in psx_gl
ps2_gl = (esde_dir / "gamelists/ps2/gamelist.xml").read_text(encoding="utf-8")
assert "<label>PCSX2 (Standalone)</label>" in ps2_gl
assert "<name>PS2Game</name>" in ps2_gl
assert len(list((esde_dir / "settings").glob("es_settings.xml.bak-*"))) == 1
assert len(list((esde_dir / "gamelists/psx").glob("gamelist.xml.bak-*"))) == 1
assert len(list((esde_dir / "gamelists/ps2").glob("gamelist.xml.bak-*"))) == 1

# Second run: strictly idempotent, zero extra backups
assert mod.configure_retroarch(ssd, cfg_dir=ra_dir) == (False, False)
assert mod.configure_pcsx2(ssd, ini_dir=pcsx2_dir) is False
assert mod.configure_esde(ssd, esde_home=esde_dir) == {
    "es_settings": False,
    "psx_alt_emulator": False,
    "ps2_alt_emulator": False,
  }
assert len(list(ra_dir.glob("retroarch.cfg.bak-*"))) == 1
assert len(list((ra_dir / "config/SwanStation").glob("SwanStation.opt.bak-*"))) == 1
assert len(list((ra_dir / "config/SwanStation").glob("SwanStation.slangp.bak-*"))) == 1
assert len(list(pcsx2_dir.glob("PCSX2.ini.bak-*"))) == 1
assert len(list((esde_dir / "settings").glob("es_settings.xml.bak-*"))) == 1
assert len(list((esde_dir / "gamelists/psx").glob("gamelist.xml.bak-*"))) == 1
assert len(list((esde_dir / "gamelists/ps2").glob("gamelist.xml.bak-*"))) == 1

# Launcher & Steam detection checks
fake_app = fake_home / "emu/ES-DE.AppImage"
fake_app.parent.mkdir(parents=True)
fake_app.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
# Deliberately non-executable to verify extract_esde_icon degrades safely
desktop = mod.create_steam_launcher(appimage=fake_app, apps_dir=fake_home / "apps")
launcher = fake_app.parent / "launch-es-de.sh"
assert desktop.is_file()
assert os.access(launcher, os.X_OK)
assert f'Exec="{launcher}"' in desktop.read_text(encoding="utf-8")
assert "--no-splash" in launcher.read_text(encoding="utf-8")
subprocess.run(["bash", "-n", str(launcher)], check=True)

fake_userdata = fake_home / "Steam/userdata"
assert mod.steam_has_esde(userdata=fake_userdata) is False
(fake_userdata / "12345/config").mkdir(parents=True)
(fake_userdata / "12345/config/shortcuts.vdf").write_bytes(b"\x00meu-console-es-de.desktop\x00")
assert mod.steam_has_esde(userdata=fake_userdata) is True
assert mod.register_in_steam(desktop, userdata=fake_userdata) == "already-registered"
PY
}

@test "setup-emulation.py enforces HTTPS and checksum verification for ES-DE AppImage and supports CLI --prepare-only" {
  python3 - "$REPO/tools/setup-emulation.py" "$BATS_TEST_TMPDIR" <<'PY'
import hashlib
import importlib.util
import io
import json
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("se", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

tmp = Path(sys.argv[2])
payload = b"#!/bin/sh\necho esde\n"
good_sha = hashlib.sha256(payload).hexdigest()
good_md5 = hashlib.md5(payload).hexdigest()
dest = tmp / "ES-DE.AppImage"

def mock_urlopen(manifest_entry, body=payload):
    def _open(req, timeout=20):
        url = req.full_url if hasattr(req, "full_url") else str(req)
        if "latest_release.json" in url:
            return io.BytesIO(json.dumps({"stable": {"version": "3.5.0", "packages": [manifest_entry]}}).encode())
        return io.BytesIO(body)
    return _open

# 1. Reject missing checksums (fail closed)
mod.urllib.request.urlopen = mock_urlopen({"name": "LinuxAppImage", "url": "https://packages.es-de.org/es.AppImage"})
try:
    mod.ensure_esde_appimage(dest)
    assert False, "expected RuntimeError on missing checksums"
except RuntimeError as e:
    assert "checksum" in str(e).lower()

# 2. Reject non-HTTPS URL
mod.urllib.request.urlopen = mock_urlopen({"name": "LinuxAppImage", "url": "http://insecure.example/es.AppImage", "sha256": good_sha})
try:
    mod.ensure_esde_appimage(dest)
    assert False, "expected RuntimeError on non-HTTPS URL"
except RuntimeError as e:
    assert "https" in str(e).lower()

# 3. Reject checksum mismatch and clean up .part file
mod.urllib.request.urlopen = mock_urlopen({"name": "LinuxAppImage", "url": "https://packages.es-de.org/es.AppImage", "sha256": "0" * 64})
try:
    mod.ensure_esde_appimage(dest)
    assert False, "expected RuntimeError on sha256 mismatch"
except RuntimeError as e:
    assert "sha-256" in str(e).lower()
assert not dest.with_suffix(".AppImage.part").exists()

# 4. Succeed with valid checksums and reuse existing file on second run without redownloading
downloads = []
def counting_open(req, timeout=20):
    url = req.full_url if hasattr(req, "full_url") else str(req)
    if "latest_release.json" in url:
        return io.BytesIO(json.dumps({
            "stable": {"version": "3.5.0", "packages": [{
                "name": "LinuxAppImage",
                "url": "https://packages.es-de.org/es.AppImage",
                "sha256": good_sha.upper(),
                "md5": good_md5,
            }]}
        }).encode())
    downloads.append(url)
    return io.BytesIO(payload)

mod.urllib.request.urlopen = counting_open
assert mod.ensure_esde_appimage(dest) == "3.5.0"
assert len(downloads) == 1
assert mod.ensure_esde_appimage(dest) == "3.5.0"
assert len(downloads) == 1
PY

  # CLI end-to-end with --skip-install --prepare-only --non-interactive
  run python3 "$REPO/tools/setup-emulation.py" --roms-root "$BATS_TEST_TMPDIR/cli-roms" --non-interactive --skip-install --prepare-only
  [ "$status" -eq 0 ]
  [[ "$output" == *'"steam_status": "skipped-prepare-only"'* ]]
  stub_log_of flatpak | grep -q "override --user --filesystem=$BATS_TEST_TMPDIR/cli-roms:rw org.libretro.RetroArch"
  stub_log_of flatpak | grep -q "override --user --filesystem=$BATS_TEST_TMPDIR/cli-roms:rw net.pcsx2.PCSX2"
}

@test "setup-emulation.py selects readable default ES-DE theme only when unset and respects single-quoted XML" {
  python3 - "$REPO/tools/setup-emulation.py" "$BATS_TEST_TMPDIR" <<'PY'
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("se", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

base = Path(sys.argv[2])
ssd = base / "ssd"

# Case 1: Fresh ES-DE without art-book-next -> sets slate-es-de, idempotent even if art-book-next appears later
es1 = base / "es1"
res1 = mod.configure_esde(ssd, esde_home=es1)
assert res1["es_settings"] is True
xml1 = (es1 / "settings/es_settings.xml").read_text(encoding="utf-8")
assert 'name="Theme" value="slate-es-de"' in xml1
assert "ThemeColorScheme" not in xml1
(es1 / "themes/art-book-next-es-de").mkdir(parents=True)
res1b = mod.configure_esde(ssd, esde_home=es1)
assert res1b["es_settings"] is False
assert 'name="Theme" value="slate-es-de"' in (es1 / "settings/es_settings.xml").read_text(encoding="utf-8")

# Case 2: Fresh ES-DE with art-book-next preinstalled -> sets art-book-next-es-de and stays idempotent
es2 = base / "es2"
(es2 / "themes/art-book-next-es-de").mkdir(parents=True)
res2 = mod.configure_esde(ssd, esde_home=es2)
assert res2["es_settings"] is True
assert 'name="Theme" value="art-book-next-es-de"' in (es2 / "settings/es_settings.xml").read_text(encoding="utf-8")
assert mod.configure_esde(ssd, esde_home=es2)["es_settings"] is False

# Case 3: Existing single-quoted XML Theme attribute is preserved (not overwritten)
es3 = base / "es3"
(es3 / "settings").mkdir(parents=True)
(es3 / "settings/es_settings.xml").write_text("<?xml version='1.0'?>\n<string name='Theme' value='iconic-es-de' />\n", encoding="utf-8")
mod.configure_esde(ssd, esde_home=es3)
assert 'name="Theme" value="iconic-es-de"' in (es3 / "settings/es_settings.xml").read_text(encoding="utf-8")
PY
}

@test "setup-emulation.py sets swanstation_BIOS_PathNTSCU only when scph1001.bin exists without scph5501.bin" {
  python3 - "$REPO/tools/setup-emulation.py" "$BATS_TEST_TMPDIR" <<'PY'
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("se", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

base = Path(sys.argv[2])

# Case A: only scph1001.bin exists -> sets scph1001.bin
ssd_a = base / "ssd_a"
(ssd_a / "bios").mkdir(parents=True)
(ssd_a / "bios/scph1001.bin").write_bytes(b"bios")
ra_a = base / "ra_a"
mod.configure_retroarch(ssd_a, cfg_dir=ra_a)
assert 'swanstation_BIOS_PathNTSCU = "scph1001.bin"' in (ra_a / "config/SwanStation/SwanStation.opt").read_text(encoding="utf-8")

# Case B: both scph1001.bin and scph5501.bin exist -> omits override
ssd_b = base / "ssd_b"
(ssd_b / "bios").mkdir(parents=True)
(ssd_b / "bios/scph1001.bin").write_bytes(b"bios")
(ssd_b / "bios/scph5501.bin").write_bytes(b"bios")
ra_b = base / "ra_b"
mod.configure_retroarch(ssd_b, cfg_dir=ra_b)
assert "swanstation_BIOS_PathNTSCU" not in (ra_b / "config/SwanStation/SwanStation.opt").read_text(encoding="utf-8")

# Case C: neither exists -> omits override
ssd_c = base / "ssd_c"
ra_c = base / "ra_c"
mod.configure_retroarch(ssd_c, cfg_dir=ra_c)
assert "swanstation_BIOS_PathNTSCU" not in (ra_c / "config/SwanStation/SwanStation.opt").read_text(encoding="utf-8")
PY
}

@test "setup-emulation.py replaces unformatted 0xFF PS2 cards with formatted folder cards without touching existing saves" {
  python3 - "$REPO/tools/setup-emulation.py" "$BATS_TEST_TMPDIR" <<'PY'
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("se", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

ssd = Path(sys.argv[2]) / "ssd"
ps2_saves = ssd / "saves/ps2"
ps2_saves.mkdir(parents=True)

# Slot 1: unformatted 0xFF card (no saves) -> should be converted to formatted folder card
(ps2_saves / "Mcd001.ps2").write_bytes(b"\xff" * 4096)
# Slot 2: formatted card with real user save data -> must NEVER be overwritten
existing_save = b"Sony PS2 Memory Card Format 1.2.0.0" + b"\x00" * 1024
(ps2_saves / "Mcd002.ps2").write_bytes(existing_save)

assert mod.ensure_ps2_memory_cards(ssd) is True
assert (ps2_saves / "Mcd001.ps2").is_dir()
sb = (ps2_saves / "Mcd001.ps2/_pcsx2_superblock").read_bytes()
assert len(sb) == 8192 and sb.startswith(b"Sony PS2 Memory Card Format 1.2.0.0")
assert (ps2_saves / "Mcd002.ps2").is_file()
assert (ps2_saves / "Mcd002.ps2").read_bytes() == existing_save

# Second run is strictly idempotent
assert mod.ensure_ps2_memory_cards(ssd) is False
PY
}
