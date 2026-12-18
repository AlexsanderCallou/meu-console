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
    bindings, and `Mesen`, `FCEUmm`, `Snes9x`, and `SwanStation` cores), and
    **PCSX2** (`net.pcsx2.PCSX2` Vulkan 1080p), creates the clean
    ROM/BIOS/save/media folder tree, configures unified `Select`-modifier
    gamepad hotkeys (`Select + Start` exit, `Select + Y` menu, `Select + RB/LB`
    save/load), and registers a single `Emulators` shortcut in Steam Gaming
    Mode. Manual/AI-assisted ROM and BIOS placement conventions are documented
    in `README.md`.
  - `tools/setup-decky-theme.py` + `tools/meu-console-tv-theme/`: deploys the
    self-contained `meu-console TV` v1.1 CSS Loader theme targeting Steam's
    12-character CSS module hashes (Home cleanup preserving Library, full-screen
    Hero, rounded dark-glass Main Menu and Quick Access).
  - `tools/setup-power-performance.py`: disables suspend and power-saving
    throttles in Steam Game Mode (CEF `SteamClient.Settings`) and KDE
    (`powerdevilrc`), installs the native 20-minute ambient wallpaper
    screensaver (`meu-console-ambient`) with 2-hour blackout, and pairs with
    `tuned-adm profile throughput-performance-bazzite`.
- **Launcher decision:** Steam Gaming Mode is the approved primary launcher.
  OpenGamepadUI and a potential Flex Launcher fork remain fallback candidates
  only if Steam fails acceptance testing.
- **Public/private split:** `AGENTS.md` is now sanitized and versioned in the
  public repo; personal hardware specs and legacy research/planning docs live in
  `meu-console-priv`.

## Pending items

- Complete per-app sign-in, 1080p playback verification, and gamepad navigation
  checks on the target console across all 12 streaming apps and Kodi add-ons.
- Test launching NES, SNES, PS1 (including multi-disc `.m3u`), and PS2 games
  from `Emulators` (ES-DE) in Steam Gaming Mode and verify `Select + Start`
  exit, `Select + Y` quick menu, and `Select + RB/LB` save/load hotkeys.
- Decide and apply optional PS1 (`SwanStation` + `crt-guest-advanced` / PGXP
  tweaks) and PS2 (`PCSX2` 16x AF, Anti-Blur, Widescreen Patches, CAS/FXAA)
  visual enhancements on the target console.
- Backlog: evaluate building a dedicated artwork scraper tool (e.g., ScreenScraper
  / TheGamesDB) for any titles missing from Libretro Thumbnails.
- Validate LAN-only SSH key auth and Ethernet-to-Wi-Fi failover on the target
  while retaining local console access.
- Validate Steam Families / parental controls and real Game Mode schedule
  enforcement (current `child-enforce.sh` only logs outside-window times).

## Next action

- Confirm PS1 cover display and visual enhancement preferences (SwanStation and
  PCSX2) in Steam Gaming Mode on the TV.
