# Audio reset to default + microphone priority — design

**Date:** 2026-12-25
**Status:** proposed (awaiting owner approval)
**Supersedes:** `2026-12-24-meu-console-audio-router-design.md` (the per-group
audio router is **abandoned**, see Context).

## Context

The owner evaluated the Steam Discord client (SteamCord), which already
provides per-application audio output selection and an output preference.
That removes the reason to build a custom per-group audio router inside
`meu-console`: the app-level tool (SteamCord) owns voice-vs-rest routing and
per-app volume.

Decision: stop building the audio router and bring the system back to
PipeWire/WirePlumber defaults, keeping exactly **one** correction — make the
headset microphone the preferred capture device so the cheap USB keyboard's
microphone is never auto-selected.

Constraints for this session:

- The console is **out of reach**. Deliver ready, idempotent, device-agnostic
  scripts; do **not** deploy or validate live. The owner runs them later.
- `meu-console` refocuses on being the "app store" (streaming apps + emulation
  launcher). Audio is not part of the default `meu-console.sh --apply` flow.

## Owner decisions (2026-12-25)

1. **Branch:** the audio-router branch `2026-12-24-decky-audio-plugin`
   (27 commits, V1 + V2) is **abandoned** — left unmerged in git as a
   preserved experiment. `main` already contains zero audio code, so it is
   already "just the app store." New work starts on a fresh branch cut from
   `main`.
2. **Microphone:** prefer the headset microphone at runtime,
   **device-agnostic** — no hardware name committed to the public repo.
3. **Reset scope:** remove only the V1 daemon/router leftovers; **keep** the
   headset software-volume fix drop-in so the headset's broken hardware volume
   stays worked around.

## Goals

- A ready-to-run correction that resets the console audio to defaults by
  removing every V1 daemon/router artifact, while preserving the headset
  soft-mixer fix.
- A ready-to-run correction that pins the headset microphone as the preferred
  capture source, so the keyboard microphone never auto-wins.
- Idempotent, `--plan`/`--apply`, timestamped backups, no hardcoded device
  names (AGENTS.md).

## Non-goals / anti-goals

- No custom audio UI, no daemon, no systemd unit, no per-app routing — those
  belong to SteamCord now.
- Not wired into `meu-console.sh --apply`. It is a standalone correction tool.
- No live deploy or validation this session (console unreachable). Shipping a
  config that silently breaks capture would be a failure — hence the
  device-agnostic detection and the `--plan` preview.

## Approaches considered

- **(A) WirePlumber priority drop-in favoring the headset mic** — chosen.
  Device-agnostic, persistent, no running process. Matches the owner's "prefer
  the headset mic" decision.
- (B) Disable the keyboard's capture node (`node.disabled = true`). Needs the
  keyboard's name (a hardware identifier → private only) and is less general;
  rejected as the default.
- (C) A login-time `wpctl set-default` service. Adds a background process —
  exactly what this pivot removes. Rejected.

## Deliverable

One Python tool, stdlib only, following the existing `tools/*.py` pattern
(idempotent, `--plan` default / `--apply`), with two independent actions:

### Action `reset`
- Stop + disable the user unit `meu-console-audio.service`, remove its unit
  file under `~/.config/systemd/user/`, then `systemctl --user daemon-reload`.
- Remove the install directory `~/.local/share/meu-console/audio/`.
- Remove the state file `~/.config/meu-console/audio.json`.
- Remove router-era WirePlumber drop-ins if present (e.g. a `53-*` voice-routing
  file). **Keep the headset soft-mixer drop-in** (e.g. a `51-*` volume fix).
- The old iconless `meu-console` non-Steam shortcut is removed **manually** by
  the owner from the Steam library (binary `shortcuts.vdf` surgery is risky and
  out of scope here); the tool prints this as a documented step.

### Action `mic-priority`
- Enumerate `Audio/Source` nodes from `pw-dump`.
- Identify the headset device-agnostically: the preferred source is the one
  whose ALSA card **also exposes an `Audio/Sink`** (a headset has both playback
  and capture on one card; a keyboard microphone is capture-only). Optional
  `--prefer <substr>` override, whose value stays in the owner's local/private
  config, never committed.
- Write `~/.config/wireplumber/wireplumber.conf.d/52-mic-priority.conf` with a
  `monitor.alsa.rules` block matching the detected `node.name`, action
  `update-props` setting `priority.session` and `priority.driver` high enough to
  win (e.g. 2000; sources default ~1600–2000). Back up any existing file as
  `*.bak-<timestamp>` first.
- Clear any stored configured default so priority takes effect
  (`wpctl clear-default` for the audio source), then prompt to restart
  WirePlumber (`systemctl --user restart wireplumber`). The generated `.conf`
  contains the detected name only on the console — the committed tool holds no
  device name.

## Verification

- `unittest` (stdlib) for source enumeration, headset selection heuristic, and
  `.conf` generation, driven by `pw-dump` JSON fixtures (reuse/adapt the
  existing audio fixture).
- `bats` for the tool's `--plan` output and idempotency with stubbed
  `wpctl`/`systemctl` and an isolated `$HOME`.
- `bash -n`, `python3 -m py_compile`, `shellcheck` on touched shell.

## Open calls made (correct me on review)

- Headset identified by "its card exposes both a sink and a source."
- Tool is standalone in `tools/`, not added to the default apply flow.
- Reused filename `52-mic-priority.conf`; priority value 2000.
- Could not be live-verified this session; the owner validates at the console.
