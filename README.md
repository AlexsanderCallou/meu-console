# meu-console

Turn a Bazzite PC into a TV console for Steam games, legally obtained ROMs,
and media. The project follows the `meu-*` conventions: one Bash entry point,
interactive choices, a reusable recipe, and repeatable setup steps.

## Review the setup

Install [Bazzite](https://bazzite.gg/) first. Use the edition that supports
Steam Gaming Mode and your GPU. For a compatible NVIDIA GPU, select
`bazzite-deck-nvidia`.

```bash
./meu-console.sh --plan
```

The preview shows the proposed console selections. It leaves files and
installed applications alone. Running the script without flags opens this
same preview. The script and its prompts use US English.

`./meu-console.sh --apply` writes the recipe and runs setup. Use this mode
for controlled testing with local access to the machine. Confirm network
changes separately from a local session. SSH runs leave network settings as they are. Keep credentials and personal data outside this repository.

## Validation status

Bats exercises the setup with simulated system commands. The following
require validation on the installed console:

- Boot into Gaming Mode, HDMI display and audio, controller reconnection,
  and a complete game launch.
- Steam shortcuts and collections. Review the manual steps in the setup
  report and check what actually appears in Steam. An SSH run prepares the executable launchers for manual import in Desktop Mode.
- Existing Kodi profiles and libraries, plus approved access from the
  child profile. The schedule check only reports times outside the window.
- LAN-only SSH using a key, mDNS, and network failover. Retain local
  access while testing changes.
- Playback resolution and controller navigation for each streaming service.

Record the revision tested and keep machine-specific results in the private
project documentation.

## Alpha companion tools (`tools/`)

While the single-entry Bash orchestrator (`meu-console.sh`) is being consolidated with real-device findings from Bazzite, `tools/` holds the idempotent scripts already validated on target hardware:

- `tools/register-steam-streaming.py` — registers the streaming catalog in Steam (isolated Chrome profiles + native VacuumTube, Vacuumflix, and Stremio) and writes per-device Steam Input mouse layouts (`tools/steam-streaming-controller.vdf`) for web/mouse apps while keeping native gamepad apps untouched.
- `tools/setup-kodi-streaming.py` — installs and enables legitimate subscription streaming add-ons in Flatpak Kodi (`tv.kodi.Kodi`) without overwriting existing profiles or local media sources.
- `tools/setup-decky-theme.py` & `tools/meu-console-tv-theme/` — installs Decky CSS Loader and the lightweight `meu-console TV` console UI theme (Home cleanup, full-screen Hero art, and rounded glass menus).

## Development

```bash
bash -n meu-console.sh
shellcheck meu-console.sh tests/bin/*
bats tests/
```

The project starts from a local Markdown [handoff](ai/memory/CONTEXT.md).
