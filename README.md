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

- Installs user-scope Flathub applications (`rocks.shy.VacuumTube`,
  `com.stremio.Stremio`, and opt-in catalog apps) and links Netflix to the
  native `io.vacuumflix.Vacuumflix` Flatpak release bundle when installed.
- Keeps local media center (`media_center=none`) and child profile
  (`child_profile=no`) deferred by default while the local media / child-profile
  architecture is under re-evaluation; Kodi (`tv.kodi.Kodi`) remains available
  as an explicit opt-in without overwriting existing userdata files.
- Defaults emulation to **ES-DE + RetroArch + PCSX2** (via
  `tools/setup-emulation.py` with `/var/mnt/roms` detection); EmuDeck
  (`ujust get-emudeck install`) remains available as an alternative.
- Generates isolated fullscreen browser launchers (preferring Flathub Google
  Chrome) for the 9 web streaming services.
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
- `tools/setup-kodi-streaming.py` — *(optional / deferred)* installs and enables
  legitimate subscription streaming add-ons in Flatpak Kodi (`tv.kodi.Kodi`)
  without overwriting existing profiles or local media sources; only offered by
  `meu-console.sh` when `media_center=kodi` is explicitly chosen.
- `tools/setup-emulation.py` — installs and configures **ES-DE** (official
  Linux x64 AppImage), **RetroArch** (`org.libretro.RetroArch` + `Mesen`,
  `FCEUmm`, `Snes9x` with `crt-guest-advanced.slangp` 4K CRT shader, and
  `SwanStation` with 4x/PGXP/True Color + `crt-guest-advanced-hd.slangp` +
  Slot 1 per-game and Slot 2 shared memory cards), and **PCSX2**
  (`net.pcsx2.PCSX2` Vulkan 4x 1440p, 16x AF, Anti-Blur, Widescreen &
  No-Interlacing patches, CAS 35%, FXAA, plus pre-formatted Folder Memory Cards
  for Slots 1 & 2), prompts for the emulation storage root, creates the folder
  tree, configures unified `Select`-modifier controller hotkeys, and registers a
  single `Emulators` shortcut in Steam Gaming Mode.
- `tools/setup-decky-theme.py` & `tools/meu-console-tv-theme/` — installs Decky
  CSS Loader and the lightweight `meu-console TV` console UI theme (Home
  cleanup, full-screen Hero art, and rounded glass menus).
- `tools/setup-power-performance.py` & `tools/bt-watchdog.py` — disables
  suspend and power-saving throttles in Steam Game Mode and KDE, installs the
  native 20-minute ambient wallpaper screensaver (`meu-console-ambient`) with
  2-hour blackout, configures 2-hour display-off in KDE, and installs a
  user-session Bluetooth watchdog (`meu-console-bt-watchdog.service`) that
  automatically clears BlueZ BLE HOGP reconnect stalls (`bt_uhid_input: Invalid
  argument`) and idle-disconnect states without disrupting active devices. Also
  supports `--bluetooth` (run with `sudo`) to disable Bluetooth USB autosuspend
  (`btusb` + `udev`) and BLE address rotation (`Privacy=off`,
  `FastConnectable=true`).

## Organizing ROMs and BIOS files (manual or AI-assisted)

`tools/setup-emulation.py` intentionally stops at installing/configuring the
emulators and creating an empty folder skeleton. Organizing, unpacking, and
renaming user-owned ROMs and BIOS files is kept outside the script because real
collections vary widely (nested folders, `.7z`/`.zip`, multi-disc sets, and
regional BIOS names).

After running `python3 tools/setup-emulation.py`, place your legally obtained
files into the generated root directory (for example `/var/mnt/roms`):

```text
<roms-root>/
├── roms/
│   ├── nes/     # .nes or .zip (read directly by RetroArch)
│   ├── snes/    # .sfc, .smc, or .zip (read directly by RetroArch)
│   ├── psx/     # Extracted images (SwanStation/ES-DE do not play .7z CDs):
│   │            #   - .chd files directly in roms/psx/
│   │            #   - Single-disc .cue+.bin inside a "<Game>.cue/" folder
│   │            #     (so ES-DE shows one entry and hides .bin tracks)
│   │            #   - Multi-disc sets inside a "<Game>.m3u/" folder with a
│   │            #     "<Game>.m3u" playlist listing each .cue file in order
│   └── ps2/     # Extracted .iso or .chd files (PCSX2 does not read .7z)
├── bios/
│   ├── scph1001.bin (or scph5501.bin / scph5500.bin / scph5502.bin for PS1)
│   └── pcsx2/   # PS2 BIOS files (.bin/.NVM/.MEC/.ROM1/.ROM2/.EROM)
├── saves/       # Persistent memory cards and SRAM (outside the OS disk)
├── states/      # Save states organized per system
└── media/       # ES-DE game artwork (covers, screenshots, titlescreens)
```

Default controller hotkeys configured across RetroArch and PCSX2 (using `Select`
as modifier to avoid conflicts with `L3`/`R3` in PS1/PS2 games):

- **`Select + Start`** — exit game and return to ES-DE.
- **`Select + Y` (top face button / Triangle)** — open emulator Quick Menu /
  Pause Menu (save/load state, disc control, video options).
- **`Select + RB` / `Select + LB`** — quick save / quick load state.

## Validation status

Bats exercises the Bash orchestrator and companion tools with isolated stubs.
The reference console runs Bazzite (`bazzite-deck-nvidia`) with Steam Gaming
Mode, 12 streaming shortcuts (native Vacuumflix, VacuumTube, Stremio + 9
isolated Chrome apps), ES-DE + RetroArch + PCSX2, Decky CSS Loader
(`meu-console TV`), ambient screensaver, and the Bluetooth watchdog active.
The following remain to complete living-room acceptance validation:

- 4K living-room TV check across NES, SNES, PS1 (`SwanStation` +
  `crt-guest-advanced-hd`), and PS2 (`PCSX2` 4x Vulkan + Widescreen/Anti-Blur +
  formatted Folder Memory Cards) games.
- Per-app streaming sign-in, 1080p playback, and controller navigation check.
- Local media and child-profile solution (Kodi and Jellyfin are currently
  removed from the target console pending architecture selection).
- LAN-only SSH key auth, mDNS, and Ethernet-to-Wi-Fi failover while retaining
  local access.

## Development

```bash
bash -n meu-console.sh
shellcheck meu-console.sh tests/bin/*
python3 -m py_compile tools/*.py
bats tests/
```

See [AGENTS.md](AGENTS.md) for project conventions and
[ai/memory/CONTEXT.md](ai/memory/CONTEXT.md) for current continuity context.
