# meu-console store

The `meu-console` non-Steam shortcut: a controller-first **app store / launcher**
for the living-room console. It shows the installed streaming services and apps
and opens each one. It does **not** control audio — SteamCord owns per-app audio
now — so this is purely the "loja de apps".

The visible copy is pt-BR because this is the living-room product UI shown on the
TV (it mirrors the approved prototype). Code, comments and identifiers stay
en-US, per the repository rules.

## Files

| File | Role |
|------|------|
| `index.html` | The store page. Dark grid of tiles, segmented by category, controller-navigable via the Gamepad API (no dependency on a specific Steam Input layout). Activating a tile opens `steam://rungameid/<id>`. |
| `catalog.js` *(generated)* | `window.MEU_CONSOLE_CATALOG` — the tiles. Produced from the live `shortcuts.vdf` so it always mirrors what is installed. Not committed. |
| `generate-catalog.py` | Reads `shortcuts.vdf`, writes `catalog.js` (name, color, category, `rungameid`), excluding the `meu-console` entry itself. |
| `launcher.sh` | Serves the store on `127.0.0.1` and opens it fullscreen in an isolated browser profile — the same pattern the streaming shortcuts use, proven inside Steam Game Mode (Flatpak Chrome shares the host network namespace). |
| `install-store.py` | Idempotent installer: deploys the page + launcher, regenerates the catalog, injects/updates the `meu-console` non-Steam shortcut, and places the cover + icon grid art. `--plan` (default) / `--apply`. |
| `shortcuts_vdf.py` | Binary `shortcuts.vdf` reader/writer (round-trip verified before any overwrite) and non-Steam app-id helpers. |
| `tests/test_store.py` | `unittest` suite for the VDF codec, app-id math, catalog generation and shortcut injection. |

## Install (on the console)

The `shortcuts.vdf` edit must run while Steam is stopped — Steam rewrites the
file on exit and would clobber a live edit. `install-store.py` refuses that one
step while Steam is running; stopping/starting the Game Mode session is the
caller's job:

```bash
systemctl --user stop gamescope-session-plus@ogui-steam.service
# wait for Steam to exit (a graceful `steam -shutdown` helps if it lingers)
python3 install-store.py --apply \
  --src . \
  --icon ../meu-console-art/meu-console-icon.png \
  --cover ../meu-console-art/meu-console-cover.png
systemctl --user start gamescope-session-plus@ogui-steam.service
```

Re-running is safe: it updates the existing shortcut instead of duplicating it,
and writes a `shortcuts.vdf.bak-store-<timestamp>` backup first.

## Verify

```bash
python3 -m py_compile shortcuts_vdf.py generate-catalog.py install-store.py
python3 tests/test_store.py
bash -n launcher.sh && shellcheck launcher.sh
```

## Notes

- The tile's grid art id is the non-Steam app id derived from the launcher path
  and the name `meu-console`; the cover is placed as `<unsigned-appid>p.png`.
- The first time a tile opens a `steam://` link, the browser/portal may ask once
  to allow Steam to handle the link; after allowing it, launches are seamless.
