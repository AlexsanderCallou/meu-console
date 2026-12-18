#!/usr/bin/env python3
"""Install Decky CSS Loader and the self-contained meu-console TV theme in ~/homebrew."""
from datetime import datetime
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import time
import urllib.request
import zipfile

HOME = Path.home()
HOMEBREW = HOME / "homebrew"
PLUGINS_DIR = HOMEBREW / "plugins"
THEMES_DIR = HOMEBREW / "themes"
THEME_SLUG = "meu-console-tv"

UA = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) meu-console-decky-setup/1.1"}

CSS_LOADER_VERSION = "2.1.3"
CSS_LOADER_HASH = "99beaf1374af82408e6d056e0b0147e5fca544e1035fa7ab88419231697bc231"
CSS_LOADER_URL = f"https://cdn.tzatzikiweeb.moe/file/steam-deck-homebrew/versions/{CSS_LOADER_HASH}.zip"

# Legacy DeckThemes directories previously staged for "Smooth" Experience Redone
# whose 22-char CSS module hashes do not match Steam Big Picture build 1797451042+.
LEGACY_DECKTHEMES_DIRS = (
    '"Smooth" Experience Redone.profile',
    "Art Hero",
    "Avatar Customization Suite",
    "Better Achievements",
    "Better Blur",
    "Better Game Badges",
    "Better Game Icons",
    "Better Main Menu",
    "CapyMenu (Context Menus)",
    "Centered Game Text",
    "Darken Unfocused Games",
    "Deck Store - Better Wishlist",
    "Enhanced Collection",
    "Enhanced Library",
    "Faster Transition Animations",
    "Full Screen Menus",
    "Full Suspend",
    "Game Cover Reflections",
    "Game Header Text Stroke",
    "Hero Zoom Eradication",
    "Home Concealer",
    "Improved Media Details",
    "Kaporli's Tweaks",
    "Main Menu Hide Tabs (hide the Store)",
    "Mini Carousel",
    "More Library Icons",
    "No Focused Library Item Scale",
    "No Play Shine",
    "Percentages",
    "QAM Hide Tabs",
    "Round",
    "Round Main Menu and QAM",
    "Rounded Keyboard",
    "Taller Gameview Hero",
    "Tilted Home",
    "Top Bar Padding",
    "Volume Tweaker",
    "no_home_tabs",
)

THEME_FILES = {
    "theme.json": """{
  "name": "meu-console TV",
  "display_name": "meu-console TV (Clean Console UI)",
  "author": "meu-console",
  "version": "v1.1",
  "manifest_version": 9,
  "inject": {
    "shared.css": [
      "SP"
    ],
    "mainmenu.css": [
      "MainMenu"
    ],
    "quickaccess.css": [
      "QuickAccess"
    ]
  },
  "dependencies": {}
}
""",
    "shared.css": """/* meu-console TV — Clean Console Home & Library (Steam Big Picture build 1797451042+) */

/* 1. Hide What's New / Friends / Recommended ONLY on the Home page (never touch Library) */
.DaA-L7ruhkI-:has(.Q6pMVWlnU08-) .tnXUD5b4-eI-,
.DaA-L7ruhkI-:has(.Q6pMVWlnU08-) .zlF-Nsad4p4- {
  display: none !important;
}

/* 2. Lock Home viewport to full 100vh without dead scroll below the carousel (Home only) */
.DaA-L7ruhkI-:has(.Q6pMVWlnU08-) {
  overflow-y: hidden !important;
}

/* 3. Expand Home Hero artwork container to full screen (PS5 / Xbox style) */
.Q6pMVWlnU08-,
.l3JGrIrMK00-,
.Ii-H-52Dzjw-,
.PNqI-7IfIqw-,
.UEe4OXX8XVo- {
  height: 100vh !important;
  min-height: 100vh !important;
}

img.IwCV8VAmBBE- {
  width: 100vw !important;
  height: 100vh !important;
  object-fit: cover !important;
  object-position: center center !important;
  filter: saturate(1.06) brightness(0.86) !important;
  transition: opacity 0.25s ease !important;
}

/* Soft dark cinematic vignette at top and bottom so titles & covers pop clearly */
.Ii-H-52Dzjw-::after {
  content: "" !important;
  position: absolute !important;
  inset: 0 !important;
  pointer-events: none !important;
  background: linear-gradient(
    to bottom,
    rgba(10, 12, 18, 0.45) 0%,
    rgba(10, 12, 18, 0.08) 28%,
    rgba(10, 12, 18, 0.35) 58%,
    rgba(10, 12, 18, 0.88) 100%
  ) !important;
}

/* 4. Anchor the Recent Games & Apps carousel cleanly in the lower half of the TV */
._4Lb5ZR7PF1g- {
  position: relative !important;
  padding-top: 34vh !important;
  height: auto !important;
  z-index: 2 !important;
}

/* Clean subtle "Recent Games" heading */
.xtBr-L5Owus- {
  letter-spacing: 0.04em !important;
  text-shadow: 0 2px 10px rgba(0, 0, 0, 0.75) !important;
  opacity: 0.92 !important;
}

/* 5. Rounded modern game & streaming app cards in Home & Library grids */
.ReactVirtualized__Grid__innerScrollContainer img._6Z2VeoG4J14- {
  border-radius: 12px !important;
  box-shadow: 0 10px 26px rgba(0, 0, 0, 0.55) !important;
  transition: transform 0.16s ease, box-shadow 0.16s ease !important;
}

.ReactVirtualized__Grid__innerScrollContainer .Panel.gpfocus,
.ReactVirtualized__Grid__innerScrollContainer .Panel.gpfocuswithin {
  border-radius: 12px !important;
}
""",
    "mainmenu.css": """/* meu-console TV — Sleek Floating Glass Main Menu (Steam build 1797451042+) */

.cTzdmBsj0u8- {
  background: rgba(14, 20, 29, 0.84) !important;
  backdrop-filter: blur(18px) saturate(1.2) !important;
  border-radius: 0 20px 20px 0 !important;
  border-right: 1px solid rgba(255, 255, 255, 0.09) !important;
  box-shadow: 12px 0 36px rgba(0, 0, 0, 0.55) !important;
  padding: 12px 8px !important;
  overflow: hidden !important;
}

.kT2EQLNh0vw- {
  margin: 2px 4px !important;
}

.K8qCeOKfwRI- {
  border-radius: 12px !important;
  transition: background 0.15s ease, transform 0.15s ease, box-shadow 0.15s ease !important;
}

.K8qCeOKfwRI-.gpfocus {
  border-radius: 12px !important;
  transform: translateX(4px) !important;
  box-shadow: 0 4px 16px rgba(0, 0, 0, 0.35) !important;
}

.C-IzHDNanCc- {
  border-radius: 6px !important;
  overflow: hidden !important;
}
""",
    "quickaccess.css": """/* meu-console TV — Matching Glass Quick Access Menu (normal width, zero clipping) */

.QC-urYkMmYw- {
  background: rgba(14, 20, 29, 0.86) !important;
  backdrop-filter: blur(18px) saturate(1.2) !important;
  border-radius: 20px 0 0 20px !important;
  border-left: 1px solid rgba(255, 255, 255, 0.09) !important;
  box-shadow: -12px 0 36px rgba(0, 0, 0, 0.55) !important;
  overflow: hidden !important;
}

.fWRX0yh9hj0- {
  background: transparent !important;
}

._7byyHZsSfW4- {
  background: rgba(10, 14, 22, 0.65) !important;
}

.LT92abXnh-k-,
.LXhZzzzRD0Y- {
  border-radius: 10px !important;
}
""",
}


def fetch_bytes(url: str, timeout: int = 30) -> bytes:
    last_err = None
    for attempt in range(3):
        try:
            req = urllib.request.Request(url, headers=UA)
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except Exception as err:
            last_err = err
            if attempt < 2:
                time.sleep(1.5 * (attempt + 1))
    raise RuntimeError(f"Failed to download {url}: {last_err}")


def safe_extract_zip(zip_bytes: bytes, dest_root: Path) -> None:
    root_resolved = dest_root.resolve()
    with zipfile.ZipFile(io.BytesIO(zip_bytes)) as zf:
        for info in zf.infolist():
            name = info.filename
            if not name or name.startswith("/") or ".." in Path(name).parts:
                raise RuntimeError(f"Unsafe zip entry path: {name}")
            target = (dest_root / name).resolve()
            if root_resolved != target and root_resolved not in target.parents:
                raise RuntimeError(f"Zip entry escapes destination: {name}")
        zf.extractall(dest_root)


def write_text_atomic(path: Path, content: str, backup: bool = True) -> bool:
    if path.exists() and path.read_text(encoding="utf-8") == content:
        return False
    if backup and path.exists():
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        shutil.copy2(path, path.with_name(f"{path.name}.bak-{stamp}"))
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode="w", encoding="utf-8") as tmp:
        tmp.write(content)
        tmp_path = Path(tmp.name)
    tmp_path.chmod(0o644)
    os.replace(tmp_path, path)
    return True


def install_css_loader() -> bool:
    PLUGINS_DIR.mkdir(parents=True, exist_ok=True)
    plugin_dir = PLUGINS_DIR / "SDH-CssLoader"
    pkg_json = plugin_dir / "package.json"
    if pkg_json.is_file():
        try:
            if json.loads(pkg_json.read_text(encoding="utf-8")).get("version") == CSS_LOADER_VERSION:
                print(f"CSS Loader {CSS_LOADER_VERSION} already present.", flush=True)
                return False
        except Exception:
            pass
    print(f"Downloading CSS Loader {CSS_LOADER_VERSION}...", flush=True)
    data = fetch_bytes(CSS_LOADER_URL, timeout=60)
    digest = hashlib.sha256(data).hexdigest()
    if digest != CSS_LOADER_HASH:
        raise RuntimeError(f"CSS Loader SHA-256 mismatch: expected {CSS_LOADER_HASH}, got {digest}")
    if plugin_dir.exists():
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        shutil.move(str(plugin_dir), str(PLUGINS_DIR / f"SDH-CssLoader.bak-{stamp}"))
    safe_extract_zip(data, PLUGINS_DIR)
    print(f"Installed CSS Loader {CSS_LOADER_VERSION} into {plugin_dir}.", flush=True)
    return True


def install_meu_console_theme() -> int:
    theme_dir = THEMES_DIR / THEME_SLUG
    theme_dir.mkdir(parents=True, exist_ok=True)
    updated = 0
    for filename, content in THEME_FILES.items():
        if write_text_atomic(theme_dir / filename, content, backup=False):
            updated += 1
    cfg_content = json.dumps({"active": True}, indent=2) + "\n"
    if write_text_atomic(theme_dir / "config_USER.json", cfg_content, backup=False):
        updated += 1
    return updated


def prune_legacy_themes() -> list[str]:
    removed = []
    for name in LEGACY_DECKTHEMES_DIRS:
        candidate = THEMES_DIR / name
        if candidate.is_dir():
            shutil.rmtree(candidate)
            removed.append(name)
    return removed


def main() -> int:
    HOMEBREW.mkdir(parents=True, exist_ok=True)
    THEMES_DIR.mkdir(parents=True, exist_ok=True)

    css_changed = install_css_loader()
    files_updated = install_meu_console_theme()
    pruned = prune_legacy_themes() if "--prune-legacy" in sys.argv else []

    print(
        f"Decky CSS Loader & meu-console TV theme setup complete: "
        f"css_loader_installed={css_changed}, theme_files_updated={files_updated}, "
        f"legacy_themes_pruned={len(pruned)}.",
        flush=True,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
