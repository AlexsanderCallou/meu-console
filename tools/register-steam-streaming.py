#!/usr/bin/env python3
"""Register the agreed streaming apps in Steam on the target console."""
from pathlib import Path
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time

# (slug, display_name, mode, target, needs_mouse_layout)
SERVICES = (
    ("netflix", "Netflix", "flatpak", "io.vacuumflix.Vacuumflix", False),
    ("disney-plus", "Disney+", "web", "https://www.disneyplus.com/pt-br", True),
    ("hbo-max", "HBO Max", "web", "https://www.hbomax.com/br/pt", True),
    ("prime-video", "Prime Video", "web", "https://www.primevideo.com/", True),
    ("globoplay", "Globoplay", "web", "https://globoplay.globo.com/", True),
    ("claro-tv", "Claro tv+", "web", "https://www.clarotvmais.com.br/", True),
    ("apple-tv", "Apple TV+", "web", "https://tv.apple.com/br", True),
    ("paramount-plus", "Paramount+", "web", "https://www.paramountplus.com/br/", True),
    ("pluto-tv", "Pluto TV", "web", "https://pluto.tv/br/live-tv", True),
    ("crunchyroll", "Crunchyroll", "web", "https://www.crunchyroll.com/pt-br/", True),
    ("youtube", "YouTube", "flatpak", "rocks.shy.VacuumTube", False),
    ("stremio", "Stremio", "flatpak", "com.stremio.Stremio", True),
)

HOME = Path.home()
APPS = HOME / ".local/share/applications"
LAUNCHERS = HOME / ".local/share/meu-console/streaming"
STEAM = HOME / ".local/share/Steam/userdata"
STEAM_CONTROLLER_CONFIGS = HOME / ".local/share/Steam/steamapps/common/Steam Controller Configs"
MARKER = "Managed by meu-console streaming setup"
LAYOUT_TITLE = "Console Streaming (meu-console)"
LAYOUT_VERSION_TS = "1797553000"
STEAM64_BASE = 76561197960265728

STREAMING_CONTROLLER_VDF = """"controller_mappings"
{{
	"version"		"3"
	"revision"		"2"
	"title"		"#Title"
	"description"		"#Description"
	"creator"		"{creator}"
	"progenitor"		""
	"url"		"{url}"
	"export_type"		"unknown"
	"controller_type"		"{controller_type}"
	"controller_caps"		"{controller_caps}"
	"major_revision"		"0"
	"minor_revision"		"0"
	"Timestamp"		"{timestamp}"
	"localization"
	{{
		"english"
		{{
			"title"		"Console Streaming (meu-console)"
			"description"		"Left Stick: Mouse (Hold LT: Precision) | A: Click | B: Back | X: Keyboard | Y: Play/Pause | Right Stick: Scroll & Seek | LB/RB: Volume | Start: Esc | Select: Close"
		}}
	}}
	"group"
	{{
		"id"		"0"
		"mode"		"four_buttons"
		"name"		""
		"description"		""
		"inputs"
		{{
			"button_a"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"mouse_button LEFT, Click, , "
						}}
						"settings"
						{{
							"haptic_intensity"		"1"
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"button_b"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"mouse_button BACK, Back, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"button_x"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"controller_action SHOW_KEYBOARD, Keyboard, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"button_y"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press SPACE, Play/Pause, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
		}}
	}}
	"group"
	{{
		"id"		"1"
		"mode"		"dpad"
		"name"		""
		"description"		""
		"inputs"
		{{
			"dpad_north"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"mouse_wheel SCROLL_UP, Scroll Up, , "
						}}
						"settings"
						{{
							"hold_repeats"		"1"
							"repeat_rate"		"55"
							"interruptable"		"0"
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"dpad_south"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"mouse_wheel SCROLL_DOWN, Scroll Down, , "
						}}
						"settings"
						{{
							"hold_repeats"		"1"
							"repeat_rate"		"55"
							"interruptable"		"0"
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"dpad_east"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press RIGHT_ARROW, Seek Forward, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"dpad_west"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press LEFT_ARROW, Seek Back, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"click"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press F, Video Fullscreen, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
		}}
		"settings"
		{{
			"requires_click"		"0"
			"layout"		"0"
		}}
	}}
	"group"
	{{
		"id"		"4"
		"mode"		"trigger"
		"name"		""
		"description"		""
		"inputs"
		{{
			"edge"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"mode_shift joystick 12"
						}}
						"settings"
						{{
							"interruptable"		"0"
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
		}}
	}}
	"group"
	{{
		"id"		"5"
		"mode"		"trigger"
		"name"		""
		"description"		""
		"inputs"
		{{
			"edge"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press RETURN, Enter, , "
						}}
						"settings"
						{{
							"haptic_intensity"		"1"
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
		}}
	}}
	"group"
	{{
		"id"		"9"
		"mode"		"dpad"
		"name"		""
		"description"		""
		"inputs"
		{{
			"dpad_north"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press UP_ARROW, Up, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"dpad_south"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press DOWN_ARROW, Down, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"dpad_east"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press RIGHT_ARROW, Right, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"dpad_west"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press LEFT_ARROW, Left, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
		}}
		"settings"
		{{
			"requires_click"		"0"
			"layout"		"0"
			"haptic_intensity_override"		"0"
		}}
	}}
	"group"
	{{
		"id"		"11"
		"mode"		"joystick_mouse"
		"name"		""
		"description"		""
		"inputs"
		{{
			"click"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"mouse_button LEFT, Click, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
		}}
		"settings"
		{{
			"curve_exponent"		"4"
			"output_joystick"		"2"
			"sensitivity"		"135"
		}}
	}}
	"group"
	{{
		"id"		"12"
		"mode"		"joystick_mouse"
		"name"		"Precision Cursor"
		"description"		""
		"inputs"
		{{
			"click"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"mouse_button LEFT, Click, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
		}}
		"settings"
		{{
			"curve_exponent"		"4"
			"output_joystick"		"2"
			"sensitivity"		"42"
		}}
	}}
	"group"
	{{
		"id"		"6"
		"mode"		"switches"
		"name"		""
		"description"		""
		"inputs"
		{{
			"button_escape"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press ESCAPE, Esc, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"button_menu"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press LEFT_CONTROL, Close App, , "
							"binding"		"key_press W, , "
						}}
						"settings"
						{{
							"delay_start"		"24"
							"interruptable"		"0"
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"left_bumper"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press VOLUME_DOWN, Volume Down, , "
						}}
						"settings"
						{{
							"hold_repeats"		"1"
							"repeat_rate"		"60"
							"interruptable"		"0"
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"right_bumper"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press VOLUME_UP, Volume Up, , "
						}}
						"settings"
						{{
							"hold_repeats"		"1"
							"repeat_rate"		"60"
							"interruptable"		"0"
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"button_back_left"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"mouse_button RIGHT, Right Click, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"button_back_right"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press F5, Reload, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"button_back_left_upper"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press F, Video Fullscreen, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
			"button_back_right_upper"
			{{
				"activators"
				{{
					"Full_Press"
					{{
						"bindings"
						{{
							"binding"		"key_press F11, Browser Fullscreen, , "
						}}
					}}
				}}
				"disabled_activators"
				{{
				}}
			}}
		}}
	}}
	"preset"
	{{
		"id"		"0"
		"name"		"Default"
		"group_source_bindings"
		{{
			"6"		"switch active"
			"0"		"button_diamond active"
			"11"		"joystick active"
			"12"		"joystick active modeshift"
			"4"		"left_trigger active"
			"5"		"right_trigger active"
			"9"		"dpad active"
			"1"		"right_joystick active"
		}}
	}}
	"settings"
	{{
		"left_trackpad_mode"		"0"
		"right_trackpad_mode"		"0"
	}}
}}
"""


def atomic_write(path, contents, mode=0o644, backup_existing=True):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        if path.read_text(encoding="utf-8", errors="replace") == contents:
            return False
        if backup_existing:
            backup = path.with_name(f"{path.name}.bak-{time.strftime('%Y%m%d-%H%M%S')}-{time.time_ns()}")
            shutil.copy2(path, backup)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode="w", encoding="utf-8") as stream:
        stream.write(contents)
        tmp = Path(stream.name)
    tmp.chmod(mode)
    os.replace(tmp, path)
    return True


def parse_vdf_text(text):
    tokens = re.findall(r'"((?:\\.|[^"\\])*)"|(\{|\})', text)
    idx = 0

    def parse_block():
        nonlocal idx
        out = {}
        while idx < len(tokens):
            quoted, brace = tokens[idx]
            if brace == "}":
                idx += 1
                return out
            if brace == "{":
                raise ValueError("Unexpected '{' in VDF")
            key = quoted
            idx += 1
            if idx >= len(tokens):
                raise ValueError(f"Missing value for key {key!r} in VDF")
            val_q, val_b = tokens[idx]
            if val_b == "{":
                idx += 1
                out[key] = parse_block()
            elif val_b == "}":
                raise ValueError(f"Unexpected '}}' after key {key!r} in VDF")
            else:
                idx += 1
                out[key] = val_q
        return out

    return parse_block()


def dump_vdf_text(data, indent=0):
    lines = []
    prefix = "\t" * indent
    for key, value in data.items():
        if isinstance(value, dict):
            lines.append(f'{prefix}"{key}"')
            lines.append(f"{prefix}{{")
            inner = dump_vdf_text(value, indent + 1)
            if inner:
                lines.append(inner)
            lines.append(f"{prefix}}}")
        else:
            lines.append(f'{prefix}"{key}"\t\t"{value}"')
    return "\n".join(lines)


def render_controller_layout(controller_type, url, creator="0"):
    caps = "5525503" if controller_type == "controller_8bitdo" else "1590271"
    return STREAMING_CONTROLLER_VDF.format(
        creator=creator,
        url=url,
        controller_type=controller_type,
        controller_caps=caps,
        timestamp=LAYOUT_VERSION_TS,
    )


def install_controller_layouts(config_root=None, launchers_dir=None):
    config_root = config_root or STEAM_CONTROLLER_CONFIGS
    launchers_dir = launchers_dir or LAUNCHERS
    launchers_dir.mkdir(parents=True, exist_ok=True)
    ref_path = launchers_dir / "controller-layout.vdf"
    atomic_write(
        ref_path,
        render_controller_layout("controller_8bitdo", "template://meu_console_streaming.vdf"),
        mode=0o644,
    )

    if not config_root.is_dir():
        print(f"No Steam Controller Configs directory found at {config_root}.", flush=True)
        return 0, 0

    mouse_app_keys = [name.lower() for _, name, _, _, needs_mouse in SERVICES if needs_mouse]
    native_app_keys = [name.lower() for _, name, _, _, needs_mouse in SERVICES if not needs_mouse]
    layouts_written = 0
    configsets_updated = 0

    for user_dir in sorted(config_root.iterdir()):
        if not user_dir.is_dir() or not user_dir.name.isdigit():
            continue
        cfg_dir = user_dir / "config"
        if not cfg_dir.is_dir():
            continue

        creator = str(STEAM64_BASE + int(user_dir.name))
        configsets = [
            path
            for path in sorted(cfg_dir.glob("configset_*.vdf"))
            if path.name != "configset_Awaiting_Logon.vdf"
        ]
        configset_ids = sorted({
            path.stem.removeprefix("configset_")
            for path in configsets
        })
        if not configset_ids:
            configset_ids = ["controller_8bitdo", "controller_xboxone", "controller_generic"]

        for app_key in mouse_app_keys:
            app_dir = cfg_dir / app_key
            for cid in configset_ids:
                if cid.startswith("controller_"):
                    ctype = cid
                elif cid.startswith("45e-"):
                    ctype = "controller_xboxone"
                else:
                    ctype = "controller_8bitdo"
                target = app_dir / f"{cid}.vdf"
                content = render_controller_layout(ctype, f"autosave://{target}", creator=creator)
                if atomic_write(target, content, mode=0o644):
                    layouts_written += 1

        managed_native_cleanup = set()
        for app_key in native_app_keys:
            app_dir = cfg_dir / app_key
            if not app_dir.is_dir():
                continue
            for vdf_file in app_dir.glob("*.vdf"):
                if LAYOUT_TITLE in vdf_file.read_text(encoding="utf-8", errors="replace"):
                    managed_native_cleanup.add(app_key)
                    break

        if not configsets:
            configsets = [cfg_dir / f"configset_{cid}.vdf" for cid in configset_ids]

        for cs_path in configsets:
            parsed = parse_vdf_text(cs_path.read_text(encoding="utf-8", errors="replace")) if cs_path.exists() else {}
            block = parsed.get("controller_config")
            if not isinstance(block, dict):
                block = {}
                parsed["controller_config"] = block
            changed = False
            for app_key in mouse_app_keys:
                desired = {"autosave": "1"}
                if block.get(app_key) != desired:
                    block[app_key] = desired
                    changed = True
            for app_key in managed_native_cleanup:
                if app_key in block and block[app_key] == {"autosave": "1"}:
                    del block[app_key]
                    changed = True
            if changed:
                rendered = dump_vdf_text(parsed) + "\n"
                if atomic_write(cs_path, rendered, mode=0o644):
                    configsets_updated += 1

    print(
        f"Controller layouts written: {layouts_written}; configsets updated: {configsets_updated} "
        f"(for {len(mouse_app_keys)} mouse-mode streaming apps; {len(native_app_keys)} native gamepad apps).",
        flush=True,
    )
    return layouts_written, configsets_updated


def managed_write(path, contents, mode):
    if path.exists():
        old = path.read_text()
        if old == contents:
            return
        if MARKER not in old:
            raise RuntimeError(f"Refusing to replace an existing file: {path.name}")
        backup = path.with_name(f"{path.name}.bak-{time.strftime('%Y%m%d-%H%M%S')}-{time.time_ns()}")
        shutil.copy2(path, backup)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode="w") as stream:
        stream.write(contents)
        tmp = Path(stream.name)
    tmp.chmod(mode)
    os.replace(tmp, path)


def steam_presence(slug):
    needle = f"meu-console-stream-{slug}.desktop".encode()
    return any(
        needle in file.read_bytes()
        for file in STEAM.glob("*/config/shortcuts.vdf")
        if file.is_file()
    )


def make_entry(slug, name, mode, target):
    launcher = LAUNCHERS / f"{slug}.sh"
    entry = APPS / f"meu-console-stream-{slug}.desktop"
    if mode == "flatpak":
        body = f'exec /usr/bin/flatpak run {shlex.quote(target)} "$@"\n'
        icon = target
    else:
        profile = HOME / ".var/app/com.google.Chrome/config/meu-console/profiles" / slug
        body = (
            f"profile={shlex.quote(str(profile))}\n"
            'mkdir -p -- "$profile"\n'
            'exec /usr/bin/flatpak run com.google.Chrome --no-first-run --no-default-browser-check '
            f'--user-data-dir="$profile" --start-fullscreen --app={shlex.quote(target)}\n'
        )
        icon = "com.google.Chrome"
    custom_icon = LAUNCHERS / "icons" / f"{slug}-icon.png"
    if custom_icon.is_file():
        icon = str(custom_icon)
    managed_write(launcher, f"#!/usr/bin/env bash\n# {MARKER}\nset -eu\n{body}", 0o700)
    subprocess.run(["bash", "-n", launcher], check=True)
    managed_write(
        entry, f"[Desktop Entry]\n# {MARKER}\nType=Application\nName={name}\n"
        f'Exec="{launcher}"\nIcon={icon}\nTerminal=false\nCategories=AudioVideo;\n',
        0o644,
    )
    return entry


def register(entries):
    for slug, name, entry in entries:
        if steam_presence(slug):
            print(f"Already in Steam: {name}", flush=True)
            continue
        try:
            result = subprocess.run(
                ["systemd-run", "--user", "--wait", "--collect",
                 f"--unit=meu-console-stream-{slug}-{time.time_ns()}",
                 "--property=Type=exec", "/usr/bin/steamos-add-to-steam", entry],
                capture_output=True, text=True, timeout=20,
            )
        except subprocess.TimeoutExpired:
            print(f"Steam import timed out: {name}", flush=True)
            continue
        if result.returncode:
            print(f"Steam helper failed: {name}: {result.stderr.strip()}", flush=True)
            continue
        for _ in range(16):
            if steam_presence(slug):
                print(f"Verified in Steam: {name}", flush=True)
                break
            time.sleep(.5)
        else:
            print(f"Registration sent; waiting for Steam to persist: {name}", flush=True)


def main():
    if "--controller-layouts-only" in sys.argv:
        install_controller_layouts()
        return
    for directory in (APPS, LAUNCHERS):
        directory.mkdir(parents=True, exist_ok=True)
    entries = [(slug, name, make_entry(slug, name, mode, target)) for slug, name, mode, target, _ in SERVICES]
    install_controller_layouts()
    if "--prepare-only" in sys.argv:
        print(f"Prepared {len(entries)} streaming shortcuts.")
        return
    register(entries)
    print("Steam persisted:", sum(steam_presence(slug) for slug, _, _, _, _ in SERVICES), "/", len(SERVICES), flush=True)


if __name__ == "__main__":
    main()
