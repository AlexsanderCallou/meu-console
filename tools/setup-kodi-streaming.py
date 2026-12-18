#!/usr/bin/env python3
"""Install and enable legitimate subscription streaming addons in Kodi (Flatpak)."""
from datetime import datetime
import gzip
import io
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import urllib.request
import xml.etree.ElementTree as ET
import zipfile

HOME = Path.home()
KODI_DATA = HOME / ".var/app/tv.kodi.Kodi/data"
KODI_ADDONS = KODI_DATA / "addons"
KODI_USERDATA = KODI_DATA / "userdata"
KODI_DB = KODI_USERDATA / "Database/Addons33.db"
KODI_GUI = KODI_USERDATA / "guisettings.xml"
KODI_SOURCES = KODI_USERDATA / "sources.xml"

REPOS = (
    (
        "repository.slyguy",
        "https://slyguy.uk/.repo/repository.slyguy/addons.xml",
        "https://slyguy.uk/.repo/repository.slyguy/",
        False,
    ),
    (
        "repository.sandmann79.plugins",
        "https://raw.githubusercontent.com/Sandmann79/xbmc/master/packages-py3/addons.xml",
        "https://raw.githubusercontent.com/Sandmann79/xbmc/master/packages-py3/",
        False,
    ),
    (
        "repository.xbmc.org",
        "https://mirrors.kodi.tv/addons/omega/addons.xml.gz",
        "https://mirrors.kodi.tv/addons/omega/",
        True,
    ),
)

DIRECT_ZIPS = {
    "repository.sandmann79.plugins": (
        "1.0.4",
        "https://github.com/Sandmann79/xbmc/releases/download/Repository/repository.sandmann79.plugins-1.0.4.zip",
        "repository.sandmann79.plugins",
    ),
}

TARGET_ADDONS = (
    "repository.slyguy",
    "repository.sandmann79.plugins",
    "script.module.inputstreamhelper",
    "slyguy.disney.plus",
    "slyguy.max",
    "slyguy.paramount.plus",
    "slyguy.pluto.tv.provider",
    "plugin.video.amazon-test",
)

BUILTIN_PREFIXES = ("xbmc.", "kodi.")


def kodi_running():
    for proc in Path("/proc").glob("[0-9]*/comm"):
        try:
            if proc.stat().st_uid == os.getuid() and proc.read_text().strip().startswith("kodi"):
                return True
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            pass
    return False


def fetch(url, timeout=30):
    req = urllib.request.Request(url, headers={"User-Agent": "Kodi/21.3 (meu-console)"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def backup_file(path):
    if not path.exists():
        return None
    dst = path.with_name(f"{path.name}.bak-{time.strftime('%Y%m%d-%H%M%S')}-{time.time_ns()}")
    shutil.copy2(path, dst)
    return dst


def bundled_addon_ids():
    try:
        out = subprocess.check_output(
            [
                "flatpak",
                "run",
                "--command=sh",
                "tv.kodi.Kodi",
                "-c",
                "ls -1 /app/share/kodi/addons /app/lib/kodi/addons 2>/dev/null || true",
            ],
            text=True,
            timeout=20,
        )
        return {line.strip() for line in out.splitlines() if line.strip()}
    except Exception:
        return {"inputstream.adaptive", "peripheral.joystick"}


def installed_version(addon_id):
    xml_path = KODI_ADDONS / addon_id / "addon.xml"
    if not xml_path.is_file():
        return None
    try:
        return ET.parse(xml_path).getroot().attrib.get("version")
    except Exception:
        return None


def load_catalog():
    catalog = {}
    for repo_id, xml_url, datadir, is_gz in REPOS:
        raw = fetch(xml_url)
        if is_gz:
            raw = gzip.decompress(raw)
        root = ET.fromstring(raw)
        for addon in root.findall("addon"):
            aid = addon.attrib.get("id", "")
            ver = addon.attrib.get("version", "")
            if not aid or not ver:
                continue
            if aid in catalog:
                continue
            deps = []
            for imp in addon.findall("./requires/import"):
                dep_id = imp.attrib.get("addon", "")
                optional = imp.attrib.get("optional", "false").lower() == "true"
                if dep_id and not optional:
                    deps.append(dep_id)
            zip_url = f"{datadir}{aid}/{aid}-{ver}.zip"
            catalog[aid] = (ver, zip_url, repo_id, deps)
    for aid, (ver, url, repo_id) in DIRECT_ZIPS.items():
        catalog[aid] = (ver, url, repo_id, [])
    return catalog


def resolve_plan(catalog, bundled):
    order = []
    seen = set()

    def visit(aid):
        if aid in seen or aid in bundled or aid.startswith(BUILTIN_PREFIXES):
            return
        if aid not in catalog:
            raise RuntimeError(f"Required Kodi addon not found in configured repositories: {aid}")
        seen.add(aid)
        _, _, _, deps = catalog[aid]
        for dep in deps:
            visit(dep)
        order.append(aid)

    for target in TARGET_ADDONS:
        visit(target)
    return order


def safe_extract_zip(data, dest_dir):
    dest_root = dest_dir.resolve()
    with zipfile.ZipFile(io.BytesIO(data)) as zf:
        for member in zf.infolist():
            member_path = (dest_root / member.filename).resolve()
            if not str(member_path).startswith(str(dest_root) + os.sep) and member_path != dest_root:
                raise RuntimeError(f"Unsafe path in zip: {member.filename}")
        zf.extractall(dest_root)


def install_addons(plan, catalog):
    KODI_ADDONS.mkdir(parents=True, exist_ok=True)
    installed_now = []
    for aid in plan:
        ver, url, repo_id, _ = catalog[aid]
        cur = installed_version(aid)
        if cur == ver:
            continue
        print(f"Installing {aid} ({ver}) from {repo_id}...", flush=True)
        data = fetch(url, timeout=60)
        target_dir = KODI_ADDONS / aid
        with tempfile.TemporaryDirectory(dir=KODI_ADDONS) as tmp:
            tmp_path = Path(tmp)
            safe_extract_zip(data, tmp_path)
            extracted = tmp_path / aid
            if not extracted.is_dir():
                subdirs = [p for p in tmp_path.iterdir() if p.is_dir()]
                if len(subdirs) == 1:
                    extracted = subdirs[0]
                else:
                    raise RuntimeError(f"Unexpected zip structure for {aid}")
            if target_dir.exists():
                shutil.rmtree(target_dir)
            shutil.move(str(extracted), str(target_dir))
        installed_now.append((aid, ver, repo_id))
    return installed_now


def enable_unknown_sources():
    if not KODI_GUI.is_file():
        return False
    tree = ET.parse(KODI_GUI)
    root = tree.getroot()
    changed = False
    for setting in root.findall("setting"):
        if setting.attrib.get("id") == "addons.unknownsources":
            if setting.text != "true" or setting.attrib.get("default") == "true":
                setting.text = "true"
                setting.attrib.pop("default", None)
                changed = True
            break
    if changed:
        backup_file(KODI_GUI)
        tree.write(KODI_GUI, encoding="utf-8", xml_declaration=True)
    return changed


def ensure_slyguy_file_source():
    if not KODI_SOURCES.is_file():
        return False
    tree = ET.parse(KODI_SOURCES)
    root = tree.getroot()
    files_node = root.find("files")
    if files_node is None:
        files_node = ET.SubElement(root, "files")
    for src in files_node.findall("source"):
        path_el = src.find("path")
        if path_el is not None and (path_el.text or "").strip().rstrip("/") == "https://slyguy.uk":
            return False
    src = ET.SubElement(files_node, "source")
    ET.SubElement(src, "name").text = "SlyGuy"
    p = ET.SubElement(src, "path", {"pathversion": "1"})
    p.text = "https://slyguy.uk/"
    ET.SubElement(src, "allowsharing").text = "true"
    backup_file(KODI_SOURCES)
    tree.write(KODI_SOURCES, encoding="utf-8", xml_declaration=True)
    return True


def enable_in_database(plan, catalog):
    if not KODI_DB.is_file():
        print("Kodi Addons33.db not found; skipping DB registration.", flush=True)
        return 0
    now = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    con = sqlite3.connect(KODI_DB)
    try:
        cur = con.cursor()
        changes = []
        for aid in plan:
            _, _, repo_id, _ = catalog[aid]
            origin = "" if aid.startswith("repository.") else repo_id
            row = cur.execute(
                "SELECT enabled, disabledReason, origin FROM installed WHERE addonID = ?", (aid,)
            ).fetchone()
            if row is None:
                changes.append(("insert", aid, origin))
            elif row[0] != 1 or row[1] != 0:
                changes.append(("update", aid, origin))
        if not changes:
            return 0
        con.close()
        backup_file(KODI_DB)
        con = sqlite3.connect(KODI_DB)
        cur = con.cursor()
        for action, aid, origin in changes:
            if action == "insert":
                cur.execute(
                    "INSERT INTO installed (addonID, enabled, installDate, lastUpdated, lastUsed, origin, disabledReason) "
                    "VALUES (?, 1, ?, ?, '', ?, 0)",
                    (aid, now, now, origin),
                )
            else:
                cur.execute(
                    "UPDATE installed SET enabled = 1, disabledReason = 0, lastUpdated = ? WHERE addonID = ?",
                    (now, aid),
                )
        con.commit()
        return len(changes)
    finally:
        con.close()


def main():
    if kodi_running():
        raise SystemExit("Kodi is currently running. Close Kodi before modifying addons and databases.")
    if not KODI_DATA.is_dir():
        raise SystemExit(f"Kodi data directory not found: {KODI_DATA}")

    bundled = bundled_addon_ids()
    catalog = load_catalog()
    plan = resolve_plan(catalog, bundled)
    installed_now = install_addons(plan, catalog)
    gui_changed = enable_unknown_sources()
    src_changed = ensure_slyguy_file_source()
    db_changed = enable_in_database(plan, catalog)

    print(
        f"Kodi streaming setup complete: {len(installed_now)} addons installed/updated "
        f"(total resolved: {len(plan)}), DB rows updated: {db_changed}, "
        f"unknownsources updated: {gui_changed}, file source added: {src_changed}.",
        flush=True,
    )
    print("Resolved addons:", ", ".join(plan), flush=True)


if __name__ == "__main__":
    main()
