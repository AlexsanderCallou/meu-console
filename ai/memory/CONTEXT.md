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
  - Uses Flathub Kodi `tv.kodi.Kodi` with userdata at
    `~/.var/app/tv.kodi.Kodi/data/userdata`, installs Flatpaks in `--user`
    scope, invokes `ujust get-emudeck install` for EmuDeck, removes duplicate
    Stremio installation, generates safely quoted fullscreen Chrome-first web
    launchers with isolated profiles, installs YouTube (`rocks.shy.VacuumTube`)
    and Stremio (`com.stremio.Stremio`) as native Flatpaks, and offers opt-in
    execution of sibling `tools/` scripts (skipped in unattended runs).
- **Validated companion tools (`tools/`):**
  - `tools/register-steam-streaming.py` + `tools/steam-streaming-controller.vdf`:
    registers 12 streaming apps in Steam (9 isolated Chrome web apps + native
    VacuumTube, Vacuumflix, and Stremio) and installs the offline v3 Web Browser
    Steam Input layout across all 10 mouse-mode apps using per-device IDs
    (`<device-id>.vdf`) and `controller_*.vdf`, keeping native gamepad apps and
    games untouched.
  - `tools/setup-kodi-streaming.py`: idempotently installs and enables 22
    legitimate subscription streaming add-ons in Flatpak Kodi (`tv.kodi.Kodi`)
    while preserving existing profiles (`Owner`/`Kids`) and local media sources.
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
- **Launcher decision:** Steam Gaming Mode is the approved primary launcher.
  OpenGamepadUI and a potential Flex Launcher fork remain fallback candidates
  only if Steam fails acceptance testing.
- **Public/private split:** `AGENTS.md` is now sanitized and versioned in the
  public repo; personal hardware specs and legacy research/planning docs live in
  `meu-console-priv`.

## Pending items

- Complete living-room 4K TV validation of NES, SNES, PS1 (`SwanStation` +
  `crt-guest-advanced-hd`), and PS2 (`PCSX2` 4x Vulkan + Widescreen/Anti-Blur)
  games, plus per-app streaming sign-in and 1080p playback checks.
- Backlog: evaluate building a dedicated artwork scraper tool (e.g., ScreenScraper
  / TheGamesDB) for future consoles/titles.
- Validate LAN-only SSH key auth and Ethernet-to-Wi-Fi failover on the target
  while retaining local console access.
- Validate Steam Families / parental controls and real Game Mode schedule
  enforcement (current `child-enforce.sh` only logs outside-window times).

## Next action

- Connect the console to the living-room 4K TV (with Game Mode enabled on the
  HDMI input) and run a final end-to-end gamepad test across Steam, streaming,
  Kodi, and ES-DE.
