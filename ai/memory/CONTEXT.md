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
- Validate LAN-only SSH key auth and Ethernet-to-Wi-Fi failover on the target
  while retaining local console access.
- Validate Steam Families / parental controls and real Game Mode schedule
  enforcement (current `child-enforce.sh` only logs outside-window times).
- Run official GitHub Actions CI (`shellcheck` + `bats`) after pushing the
  updated `meu-console.sh`, `tests/`, and `tools/setup-power-performance.py`.

## Next action

- Commit and push the reviewed changes to `meu-console` (and sync updated
  private research/machine notes to `meu-console-priv`), then verify green CI on
  GitHub Actions and resume per-app streaming sign-in validation on the console.
