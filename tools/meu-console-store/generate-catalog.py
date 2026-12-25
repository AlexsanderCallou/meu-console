#!/usr/bin/env python3
"""Generate the app-store catalog from the live Steam shortcuts.

Reads ``shortcuts.vdf`` and emits ``catalog.js`` (a small JavaScript file that
sets ``window.MEU_CONSOLE_CATALOG``). The store page includes that file with a
``<script>`` tag, which avoids ``fetch()`` of a local file. Names, launch ids
and categories come from the live shortcuts, so the store always mirrors what
is actually installed. The ``meu-console`` entry itself is left out.

Usage:
    generate-catalog.py [--vdf PATH] [--out PATH]
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shortcuts_vdf as vdf  # noqa: E402

ACCENT = "#3a9bff"

# name (normalized) -> (color, category). Category drives the store segments.
KNOWN = {
    "netflix": ("#e50914", "streaming"),
    "youtube": ("#ff0000", "streaming"),
    "stremio": ("#8a5cf6", "streaming"),
    "disney": ("#1f80e0", "streaming"),
    "hbomax": ("#7b2ff7", "streaming"),
    "primevideo": ("#00a8e1", "streaming"),
    "globoplay": ("#ff4a4a", "streaming"),
    "clarotv": ("#e2001a", "streaming"),
    "appletv": ("#cfcfcf", "streaming"),
    "paramount": ("#0064ff", "streaming"),
    "plutotv": ("#ffe000", "streaming"),
    "crunchyroll": ("#f47521", "streaming"),
    "emulators": (ACCENT, "jogos"),
}

CATEGORY_LABEL = {"streaming": "Streaming", "jogos": "Jogos"}


def _norm(name):
    return "".join(c for c in name.lower() if c.isalnum())


def build_catalog(root):
    """Return the catalog dict from a parsed shortcuts.vdf root map."""
    items = []
    for _key, entry in vdf.entries(root):
        name = (vdf.get_field(entry, b"appname") or b"").decode("utf-8", "replace")
        if not name or name == "meu-console":
            continue
        appid = vdf.get_field(entry, b"appid")
        if appid is None:
            continue
        unsigned = appid & 0xFFFFFFFF
        color, cat = KNOWN.get(_norm(name), (ACCENT, "streaming"))
        items.append({
            "id": _norm(name) or str(unsigned),
            "name": name,
            "type": CATEGORY_LABEL.get(cat, "App"),
            "color": color,
            "cat": cat,
            "rungameid": str(vdf.run_game_id(unsigned)),
        })
    return {"generatedAt": int(time.time()), "items": items}


def render_js(catalog):
    """Render the catalog as a ``window.MEU_CONSOLE_CATALOG`` assignment."""
    payload = json.dumps(catalog, ensure_ascii=False, indent=2)
    return "window.MEU_CONSOLE_CATALOG = %s;\n" % payload


def main(argv=None):
    parser = argparse.ArgumentParser(description="Generate the store catalog.")
    parser.add_argument("--vdf", help="path to shortcuts.vdf")
    parser.add_argument("--out", help="output catalog.js path (default: stdout)")
    args = parser.parse_args(argv)

    path = args.vdf
    if not path:
        matches = glob.glob(
            os.path.expanduser("~")
            + "/.local/share/Steam/userdata/*/config/shortcuts.vdf"
        )
        if not matches:
            parser.error("shortcuts.vdf not found; pass --vdf")
        path = matches[0]

    with open(path, "rb") as handle:
        root = vdf.load(handle.read())
    js = render_js(build_catalog(root))

    if args.out:
        with open(args.out, "w", encoding="utf-8") as handle:
            handle.write(js)
    else:
        sys.stdout.write(js)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
