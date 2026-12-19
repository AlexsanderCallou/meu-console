# AGENTS.md — `meu-console`

Permanent agent instructions for the public open-source `meu-console` repository.
Keep credentials, personal machine hardware, IPs, MACs, usernames, Steam IDs,
and private planning notes in the private companion repository (`meu-console-priv`),
never here.

## Eukosmia

- Technology: other: Bash
- Profile: simplificado
- Official language: en-US
- Conversation language: pt-BR
- Memory: fallback

Read `ai/memory/CONTEXT.md` at session start and update it after relevant changes
or at session end. Bash has no Eukosmia technology standard; apply
`standards/universal.yaml` and the applicable Eukosmia skills.

## Project purpose

Turn a clean Bazzite Linux installation (`bazzite-deck-nvidia` or equivalent
Gaming Mode edition) into a controller-first living-room gaming console and
media hub operated with a gamepad.

## Hard constraints

- **Zero piracy.** Support only legally owned Steam games, user-provided ROMs
  and BIOS files, and official/legitimate streaming services. Never add ROM
  downloaders, protected BIOS fetchers, or DRM bypasses.
- **Controller-first.** Primary flows must work with a gamepad in Steam Gaming
  Mode; keyboard/mouse is fallback only.
- **AI guardrails.** Never run sensitive host actions (package installs,
  `sudo`, firewall/SSH/network mutations, service changes) silently. Propose
  and confirm explicitly.
- **Reproducible and idempotent.** Re-running setup must produce no unintended
  changes or duplicate entries. Write timestamped backups (`*.bak-<timestamp>`)
  before overwriting existing files. Never force reboots or logouts.
- **No secrets or personal data.** Store credentials strictly outside the
  repository (`~/.config/meu-console/secrets.env`, mode `600`). Keep hardware
  drivers and OS installation as prerequisites outside automation.

## Repository layout and baseline

- `meu-console.sh` — single Bash entry point at repository root (documented
  baseline exception to `src/`, following `meu-*` conventions). Supports
  `--plan` (default, read-only), `--apply`, `--help`, and `bash -s` stdin runs.
- `tools/` — optional idempotent companion Python scripts and theme assets
  validated on Bazzite (Steam streaming with native Vacuumflix/VacuumTube/Stremio
  + controller layouts, ES-DE/RetroArch/PCSX2 emulation setup, Decky CSS Loader
  `meu-console TV` theme, full-performance power + ambient screensaver +
  Bluetooth watchdog, and deferred/opt-in Kodi streaming add-ons).
- `tests/` — Bats test suite with isolated host stubs (`tests/bin/`,
  `tests/fix/`).
- `ai/memory/CONTEXT.md` — continuity handoff (current state, pending items,
  next action; no secrets).
- `.github/workflows/ci.yml` — CI running `bash -n`, `shellcheck`,
  `python3 -m py_compile`, and `bats tests/`.

## Verification before claiming done

- Run `bash -n meu-console.sh`, `python3 -m py_compile tools/*.py`, and
  `bats tests/` (plus `shellcheck meu-console.sh tests/bin/*` when available).
- Keep all prompts, code comments, test titles, and public docs in `en-US`.
- Reply to the user in `pt-BR`.
