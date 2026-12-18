# meu-console

Turn a Bazzite PC into a TV console for Steam games, legally obtained ROMs,
and media. The project follows the `meu-*` conventions: one Bash entry point,
interactive choices, a reusable recipe, and repeatable setup steps.

## Quick start

Install [Bazzite](https://bazzite.gg/) first. Use the edition that supports
Steam Gaming Mode and your GPU. For a compatible NVIDIA GPU, select
`bazzite-deck-nvidia`.

```bash
./meu-console.sh --plan
```

The preview shows the proposed console selections on stdout without writing
files or installing applications. Running the script without flags opens this
same preview, and piped execution (`bash -s -- --plan < meu-console.sh`) is
also supported. Prompts, logs, and documentation use US English.

```bash
./meu-console.sh --apply
```

`--apply` writes the recipe (`~/.config/meu-console/receita.conf`) and applies
the selected setup steps:

- Installs user-scope Flathub applications (`tv.kodi.Kodi`,
  `rocks.shy.VacuumTube`, `com.stremio.Stremio`, and opt-in catalog apps).
- Configures Kodi local library and optional Kids profile under
  `~/.var/app/tv.kodi.Kodi/data/userdata` without overwriting existing files.
- Launches EmuDeck via `ujust get-emudeck install` when selected.
- Generates isolated fullscreen browser launchers (preferring Flathub Google
  Chrome) for web streaming services.
- Prompts interactively before changing network/LAN-SSH/mDNS settings (skipped
  over SSH) or running optional companion scripts in `tools/`.

Keep credentials and personal machine details outside this repository.

## Companion tools (`tools/`)

When running from a full repository checkout, `meu-console.sh --apply` offers
to run these idempotent companion scripts interactively (each can also be run
directly on Bazzite):

- `tools/register-steam-streaming.py` — registers the streaming catalog in Steam
  (isolated Chrome profiles + native VacuumTube, Vacuumflix, and Stremio) and
  writes per-device Steam Input mouse layouts
  (`tools/steam-streaming-controller.vdf`) for web/mouse apps while keeping
  native gamepad apps untouched.
- `tools/setup-kodi-streaming.py` — installs and enables legitimate subscription
  streaming add-ons in Flatpak Kodi (`tv.kodi.Kodi`) without overwriting
  existing profiles or local media sources.
- `tools/setup-decky-theme.py` & `tools/meu-console-tv-theme/` — installs Decky
  CSS Loader and the lightweight `meu-console TV` console UI theme (Home
  cleanup, full-screen Hero art, and rounded glass menus).
- `tools/setup-power-performance.py` — disables suspend and power-saving
  throttles in Steam Game Mode and KDE, installs the native 20-minute ambient
  wallpaper screensaver (`meu-console-ambient`) with 2-hour blackout, and
  configures 2-hour display-off in KDE.

## Validation status

Bats exercises the Bash orchestrator with simulated system commands. The
following require validation on the target console:

- Boot into Gaming Mode, HDMI display and audio, controller reconnection, and a
  complete game launch.
- Steam shortcuts, collections, and per-app streaming sign-in, 1080p playback,
  and controller navigation.
- Existing Kodi profiles and libraries, plus approved access from the child
  profile (the schedule check currently only reports times outside the window).
- LAN-only SSH using a key, mDNS, and Ethernet-to-Wi-Fi failover. Retain local
  access while testing network changes.

## Development

```bash
bash -n meu-console.sh
shellcheck meu-console.sh tests/bin/*
python3 -m py_compile tools/*.py
bats tests/
```

See [AGENTS.md](AGENTS.md) for project conventions and
[ai/memory/CONTEXT.md](ai/memory/CONTEXT.md) for current continuity context.
