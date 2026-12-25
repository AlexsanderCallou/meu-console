#!/usr/bin/env python3
"""Install the meu-console app-store on the console (idempotent).

Deploys the store page and launcher, regenerates the catalog from the live
Steam shortcuts, injects (or updates) the ``meu-console`` non-Steam shortcut in
``shortcuts.vdf``, and places the cover + icon grid art. ``--plan`` (default)
only reports; ``--apply`` performs the changes. A ``*.bak-store-<ts>`` backup is
written before ``shortcuts.vdf`` is overwritten.

The ``shortcuts.vdf`` edit must run while Steam is stopped, because Steam
rewrites the file on exit and would clobber a live edit. The tool refuses that
one step when it detects a running Steam (unless ``--force``); every other step
still runs. Stopping and restarting the Game Mode session is the caller's job.
"""

from __future__ import annotations

import argparse
import copy
import datetime as _dt
import glob
import importlib.util
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import shortcuts_vdf as vdf  # noqa: E402

APPNAME = "meu-console"


def _load_catalog_module():
    path = os.path.join(HERE, "generate-catalog.py")
    spec = importlib.util.spec_from_file_location("mc_generate_catalog", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def steam_running():
    try:
        return subprocess.run(
            ["pgrep", "-x", "steam"], stdout=subprocess.DEVNULL
        ).returncode == 0
    except OSError:
        return False


def find_vdf(home):
    matches = glob.glob(
        home + "/.local/share/Steam/userdata/*/config/shortcuts.vdf"
    )
    return matches[0] if matches else None


def _ensure_entry(root, exe_field, start_dir, icon_path, signed_appid):
    """Create or update the meu-console entry; return (entry, created)."""
    entry = vdf.find_entry(root, APPNAME)
    created = False
    if entry is None:
        smap = vdf.shortcuts_map(root)
        template = None
        for _t, _k, value in smap:
            template = value
            break
        if template is None:
            raise RuntimeError("shortcuts.vdf has no entry to use as a template")
        entry = copy.deepcopy(template)
        tags = vdf.get_field(entry, b"tags")
        if isinstance(tags, list):
            del tags[:]
        key = str(sum(1 for _ in vdf.entries(root))).encode("ascii")
        smap.append([vdf.MAP, key, entry])
        created = True

    vdf.set_field(entry, b"appname", APPNAME.encode("utf-8"))
    vdf.set_field(entry, b"exe", exe_field.encode("utf-8"))
    vdf.set_field(entry, b"StartDir", start_dir.encode("utf-8"))
    vdf.set_field(entry, b"icon", icon_path.encode("utf-8"))
    vdf.set_field(entry, b"LaunchOptions", b"")
    vdf.set_field(entry, b"appid", signed_appid)
    vdf.set_field(entry, b"IsHidden", 0)
    vdf.set_field(entry, b"LastPlayTime", 0)
    return entry, created


def install(src, icon, cover, home, vdf_path, apply, force, log):
    data_dir = os.path.join(home, ".local", "share", "meu-console")
    store_dir = os.path.join(data_dir, "store")
    launchers_dir = os.path.join(data_dir, "launchers")
    launcher_dest = os.path.join(launchers_dir, "meu-console.sh")
    icon_dest = os.path.join(data_dir, "meu-console-icon.png")

    exe_field = '"%s"' % launcher_dest
    signed, unsigned = vdf.shortcut_ids(exe_field, APPNAME)
    grid_dir = os.path.join(os.path.dirname(vdf_path), "grid")
    cover_dest = os.path.join(grid_dir, "%dp.png" % unsigned)

    catalog = _load_catalog_module()

    def do(msg, fn):
        log("  - " + msg)
        if apply:
            fn()

    log("meu-console store install (%s)" % ("APPLY" if apply else "PLAN"))
    log("  appid: %d (unsigned %d) · cover: %dp.png" % (signed, unsigned, unsigned))

    do("deploy store page -> %s" % os.path.join(store_dir, "index.html"),
       lambda: (os.makedirs(store_dir, exist_ok=True),
                shutil.copy2(os.path.join(src, "index.html"),
                             os.path.join(store_dir, "index.html"))))

    def gen_catalog():
        with open(vdf_path, "rb") as handle:
            root = vdf.load(handle.read())
        with open(os.path.join(store_dir, "catalog.js"), "w", encoding="utf-8") as handle:
            handle.write(catalog.render_js(catalog.build_catalog(root)))
    do("generate catalog.js from live shortcuts", gen_catalog)

    do("deploy launcher -> %s" % launcher_dest,
       lambda: (os.makedirs(launchers_dir, exist_ok=True),
                shutil.copy2(os.path.join(src, "launcher.sh"), launcher_dest),
                os.chmod(launcher_dest, 0o755)))

    do("install icon -> %s" % icon_dest,
       lambda: shutil.copy2(icon, icon_dest))

    do("install cover -> %s" % cover_dest,
       lambda: (os.makedirs(grid_dir, exist_ok=True),
                shutil.copy2(cover, cover_dest)))

    # shortcuts.vdf: the one step that needs Steam stopped.
    running = steam_running()
    if running and not force:
        log("  ! SKIP shortcuts.vdf: Steam is running (stop the session, or --force)")
        return False
    with open(vdf_path, "rb") as handle:
        raw = handle.read()
    root = vdf.load(raw)
    assert vdf.dump(root) == raw, "VDF round-trip mismatch; refusing to edit"
    entry, created = _ensure_entry(root, exe_field, launchers_dir + os.sep,
                                   icon_dest, signed)
    new_raw = vdf.dump(root)
    verb = "add" if created else "update"
    log("  - %s shortcut '%s' in shortcuts.vdf (%d bytes)" % (verb, APPNAME, len(new_raw)))
    if apply:
        ts = _dt.datetime.now().strftime("%Y%m%d-%H%M%S")
        shutil.copy2(vdf_path, vdf_path + ".bak-store-" + ts)
        tmp = vdf_path + ".tmp"
        with open(tmp, "wb") as handle:
            handle.write(new_raw)
        os.replace(tmp, vdf_path)
    return True


def main(argv=None):
    parser = argparse.ArgumentParser(description="Install the meu-console store.")
    parser.add_argument("--src", default=HERE, help="store source dir")
    parser.add_argument("--icon", required=True, help="icon PNG (kit art)")
    parser.add_argument("--cover", required=True, help="cover PNG (kit art)")
    parser.add_argument("--home", default=os.path.expanduser("~"))
    parser.add_argument("--vdf", help="shortcuts.vdf path (default: autodetect)")
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--force", action="store_true",
                        help="edit shortcuts.vdf even if Steam is running")
    args = parser.parse_args(argv)

    vdf_path = args.vdf or find_vdf(args.home)
    if not vdf_path:
        parser.error("shortcuts.vdf not found; pass --vdf")

    install(args.src, args.icon, args.cover, args.home, vdf_path,
            args.apply, args.force, print)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
