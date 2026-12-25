# meu-console project context

## Working agreement

- Treat this Markdown file as the continuity record (`Memory: fallback`) between
  development and target-machine validation.
- Use US English (`en-US`) for code, prompts, tests, and public documentation;
  use Brazilian Portuguese (`pt-BR`) for user conversation.
- Keep credentials, personal hardware inventories, network details, and private
  planning notes in the private companion repository (`meu-console-priv`).

## Current state

- **Public entry point (`meu-console.sh`):**
  - Default run (`--plan`) is a read-only preview printed in order on stdout;
    `--apply` writes the recipe and runs setup. Works both as a local file and
    when piped via `bash -s`.
  - Aligned with the validated Bazzite target console as reference: defaults to
    `emulation_frontend=es-de` (with `/var/mnt/roms` detection),
    `media_center=none`, and `child_profile=no` (Kodi and Jellyfin stay out
    until further notice; Kodi remains opt-in only). Installs user-scope
    Flathub apps (`rocks.shy.VacuumTube`, `com.stremio.Stremio`), maps Netflix
    to native `io.vacuumflix.Vacuumflix` (official release Flatpak bundle, not
    Flathub), generates safely quoted fullscreen Chrome-first launchers for the
    9 web streaming services, and offers opt-in execution of sibling `tools/`
    scripts (skipping `setup-kodi-streaming.py` unless `media_center=kodi`).
- **Validated companion tools (`tools/`):**
  - `tools/register-steam-streaming.py` + `tools/steam-streaming-controller.vdf`:
    registers 12 streaming apps in Steam (9 isolated Chrome web apps + native
    Vacuumflix, VacuumTube, and Stremio) and installs the offline v3 Web Browser
    Steam Input layout across all 10 mouse-mode apps using per-device IDs
    (`<device-id>.vdf`) and `controller_*.vdf`, keeping native gamepad apps and
    games untouched.
  - `tools/setup-kodi-streaming.py` *(deferred / opt-in)*: idempotently installs
    and enables legitimate subscription streaming add-ons in Flatpak Kodi
    (`tv.kodi.Kodi`) while preserving existing profiles and local media sources.
  - `tools/setup-emulation.py`: idempotently installs and configures **ES-DE**
    (official Linux x64 AppImage with checksum verification, readable default
    theme), **RetroArch** (`org.libretro.RetroArch` with `glcore`, `wayland`
    input, `sdl2` joypad, `pause_nonactive=false`, direct SDL2 Player 1
    bindings, `Mesen`/`FCEUmm`/`Snes9x` with `crt-guest-advanced.slangp` 4K CRT
    shader, and `SwanStation` 4x + PGXP + True Color +
    `crt-guest-advanced-hd.slangp` shader + Slot 1 per-game & Slot 2 shared
    memory cards), and **PCSX2** (`net.pcsx2.PCSX2` Vulkan 4x 1440p, 16x AF,
    Anti-Blur, Widescreen & No-Interlacing patches, CAS 35%, FXAA, plus
    pre-formatted Folder Memory Cards for Slots 1 & 2), creates the clean
    ROM/BIOS/save/media folder tree, configures unified `Select`-modifier
    gamepad hotkeys (`Select + Start` exit, `Select + Y` menu, `Select + RB/LB`
    save/load), and registers a single `Emulators` shortcut in Steam Gaming
    Mode. Manual/AI-assisted ROM and BIOS placement conventions are documented
    in `README.md`.
  - `tools/setup-decky-theme.py` + `tools/meu-console-tv-theme/`: deploys the
    self-contained `meu-console TV` v1.1 CSS Loader theme targeting Steam's
    12-character CSS module hashes (Home cleanup preserving Library, full-screen
    Hero, rounded dark-glass Main Menu and Quick Access).
  - `tools/setup-power-performance.py` + `tools/bt-watchdog.py`: disables
    suspend and power-saving throttles in Steam Game Mode (CEF
    `SteamClient.Settings`) and KDE (`powerdevilrc`), installs the native
    20-minute ambient wallpaper screensaver (`meu-console-ambient`) with 2-hour
    blackout, installs the user-session `meu-console-bt-watchdog.service`
    (auto-recovers BlueZ BLE HOGP `bt_uhid_input: Invalid argument` stalls and
    idle disconnects without interrupting active devices), pairs with
    `tuned-adm profile throughput-performance-bazzite`, and supports
    `sudo python3 tools/setup-power-performance.py --bluetooth` to disable USB
    Bluetooth autosuspend (`btusb` + `udev`) and BLE privacy rotation
    (`Privacy=off`, `FastConnectable=true`).
- **Target console audit & cleanup (2026-12-18):**
  - Verified byte-for-byte parity between the repository and target console for
    `tools/bt-watchdog.py`, `tools/meu-console-tv-theme/*`, and
    `tools/steam-streaming-controller.vdf` (installed as `controller-layout.vdf`
    on target), plus 13 clean Steam shortcuts (12 streaming + `Emulators`),
    active `meu-console-bt-watchdog.service`, `throughput-performance-bazzite`,
    and zero failed systemd units.
  - Stopped two orphaned `org.jellyfin.JellyfinDesktop` transient Flatpak scopes
    and removed leftover `~/.var/app/tv.kodi.Kodi`, `~/.var/app/com.google.ChromeDev`,
    obsolete `prototype`/`meu-console-home-preview.desktop`, empty `~/AppDir`,
    and stale `.desktop.bak-*` clutter in `~/.local/share/applications/`.
- **Launcher decision:** Steam Gaming Mode is the approved primary launcher.
  OpenGamepadUI and a potential Flex Launcher fork remain fallback candidates
  only if Steam fails acceptance testing.
- **Public/private split:** `AGENTS.md` is sanitized and versioned in the public
  repo; personal hardware specs and legacy research/planning docs live in
  `meu-console-priv`.
- **Audio (2026-12-25 pivot):** the custom audio router is **abandoned** —
  SteamCord (the Steam Discord client) already does per-app output selection and
  preference, so `meu-console` does not own audio routing. All router work
  (V1 daemon + V2 on-demand router, 27 commits) stays parked, unmerged, on the
  branch `2026-12-24-decky-audio-plugin`; `main` has no audio code. The only
  kept audio behavior is a correction tool, `tools/fix-audio.py` (standalone,
  idempotent, `--plan`/`--apply`): `reset` removes the V1 daemon/router
  leftovers (unit, install dir, saved state, `53-*` drop-ins) while keeping
  the headset soft-mixer drop-in; `mic-priority` detects the headset mic
  device-agnostically (the `Audio/Source` whose card also exposes an
  `Audio/Sink`) and writes a WirePlumber priority drop-in so the cheap USB
  keyboard mic never auto-wins. Design in
  `ai/specifications/2026-12-25-audio-reset-and-mic-priority-design.md`;
  unit-tested offline but **not yet validated live** on the console.

## Pending items

- Complete living-room 4K TV validation of NES, SNES, PS1 (`SwanStation` +
  `crt-guest-advanced-hd`), and PS2 (`PCSX2` 4x Vulkan + Widescreen/Anti-Blur +
  formatted Folder Memory Cards) games, plus per-app streaming sign-in and 1080p
  playback checks.
- Re-evaluate the local media / child-profile architecture after owner research
  (Kodi and Jellyfin were both removed from the target console; local Kids video
  files remain on disk under `/var/mnt/roms/videos/kids/`).
- Backlog: evaluate building a dedicated artwork scraper tool (e.g., ScreenScraper
  / TheGamesDB) for future consoles/titles.
- Validate LAN-only SSH key auth and Ethernet-to-Wi-Fi failover on the target
  while retaining local console access.
- `tools/fix-audio.py --reset` was **applied live on the console (2026-12-25)**:
  the V1 unit, install dir and saved state are gone; the daemon is now
  `not-found`. Live inspection found a **hand-tuned mic drop-in already in place**
  that is stronger than the generated one (regex prefer + disables the keyboard
  mic) and is working, so `mic-priority` was deliberately **not** run there;
  the headset soft-mixer drop-in was preserved. The dead audio-shortcut launcher
  files were moved to `~/.local/share/meu-console/.removed-<ts>/`. The old
  iconless `meu-console` non-Steam shortcut was **removed live (2026-12-25)** by
  stopping `gamescope-session-plus@ogui-steam.service`, rewriting `shortcuts.vdf`
  with a round-trip-verified binary-VDF parser (14→13 entries, meu-console
  dropped, renumbered), then restarting the session (Steam came back; a
  `.bak-apply-*` restore point was kept). It was then **rebuilt (2026-12-25) as
  the app store** — see below — so the live library again has a `meu-console`
  tile (14 entries), now with real cover + icon art.
- **Shortcut artwork ("arte própria") — essentially already done on the console.**
  Live inspection of `userdata/<id>/config/grid/` showed the 11 streaming apps
  **and Paramount+** all have real covers (SteamGridDB), and the Emulators
  shortcut (owner calls it "rooms") has custom PNG art. The
  only art-less tile was the dead audio `meu-console` shortcut, which is being
  removed (not re-arted). Grid naming convention here: `<unsigned-appid>p.png`
  (portrait "capa"), `<appid>.png`, `_hero`, `_logo`. A reusable meu-console
  brand kit (gamepad concept A: icon 256 + cover 600x900 + Pillow generator)
  lives in `tools/meu-console-art/`. **It is now in use:** the rebuilt
  `meu-console` app-store tile uses the cover as its `3601921228p.png` capa and
  the icon as the shortcut icon.
- **App store (`tools/meu-console-store/`, 2026-12-25):** the `meu-console`
  non-Steam shortcut is now a controller-first **loja de apps** (the approved
  prototype, minus the audio section). `index.html` is a dark tile grid,
  controller-navigable via the Gamepad API, that opens each installed service
  via `steam://rungameid/<id>`; `catalog.js` is generated from the live
  `shortcuts.vdf` so it mirrors what is installed; `launcher.sh` serves it on
  `127.0.0.1` and opens Flatpak Chrome `--app` fullscreen (the proven streaming
  pattern); `install-store.py` is the idempotent installer (deploys page +
  launcher, regenerates the catalog, injects/updates the shortcut via the
  round-trip-verified `shortcuts_vdf.py` codec, places the grid art). Unit-tested
  (`tests/test_store.py`, 12 tests). **Installed live on the console** and
  verified present after a Steam restart; the visual/controller/launch behavior
  itself was not watched (no display over SSH) and needs an on-console look.
  Visible UI copy is pt-BR (living-room product UI); code/comments en-US.
  Ops note: for the `shortcuts.vdf` edit, `systemctl --user stop
  gamescope-session-plus@ogui-steam.service` alone did **not** reliably kill
  Steam this time (it respawns via `bazzite-steam`); a graceful `steam -shutdown`
  after the stop cleared it, then the edit + session restart worked.
- **V1 Decky audio plugin removed (2026-12-25, confirmed live).** The owner ran
  `~/remove-meu-console-decky.sh` (it needed sudo — the console has **no
  passwordless sudo**, so it could not be done over SSH). `~/homebrew/plugins/`
  now holds only `SDH-CssLoader` and `Steamcord`; the old plugin is backed up at
  `~/.local/share/meu-console/.decky-removed-20261225-153908`; `plugin_loader`
  is active. No custom meu-console audio code remains on the console.

## Next action

- Audio pivot + artwork + app-store rebuild + Decky cleanup are **all done and
  owner-approved** (console + repo). The owner confirmed the `meu-console`
  app-store tile looks and works right on-screen.
- **Next phase:** the owner is validating the whole system first, then wants to
  **evolve `meu-console`** (grow the app-store / console experience). No specific
  tasks defined yet — brainstorm the direction when they return to it.
- The branch `2026-12-25-audio-reset-mic-priority` is pushed to GitHub (origin).
  Merging it to `main`, or opening a PR, is still owner-gated.
- Wait for the owner's decision on the local media and child-profile approach
  after independent research; the console remains clean for Steam games,
  emulation (ES-DE), and streaming apps.
