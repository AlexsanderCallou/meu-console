# meu-console project context

## Working agreement

- Treat this Markdown file as the handoff between development and target-machine validation.
- Use US English for the project and console UI, and Portuguese (Brazil) for conversation.
- Keep the single Bash entry point at the repository root.
- Keep credentials, inventories, personal profiles, and machine-specific results in private storage.

## Release baseline

- Public foundation: commit `5cf984f`.
- The original console phase is available through the private recovery bundle.
- The original phase passed Bash syntax checking, ShellCheck, and 104 Bats tests with system commands stubbed.


## US English review candidate

- The default run is a read-only preview. Applying setup requires `--apply`.
- The defaults skip network changes and AI installation. Off-catalog apps are reported for manual review.
- Kodi setup preserves existing source and profile files. Missing Steam integration is reported as a manual step.
- Bash syntax checking, ShellCheck, and 120 Bats tests passed on the review candidate. Bats uses simulated system commands.
- The installed Bazzite Steam helper expects a file path. The review candidate now generates Steam-compatible desktop entries for executable launchers and avoids opening Steam from SSH.
- The review patch applied to a clean foundation export on Bazzite. The English help and read-only preview ran there without creating XDG configuration, state, or data directories.
- A second target-machine check confirmed that KDE recognizes the generated shortcut as application/x-desktop and that an SSH run does not open Steam. The real Steam import is still pending.
- Full setup, Game Mode integration, actual firewall zones and failover, streaming playback, and child time enforcement are pending real-device validation.
- Legacy private research and some existing source comments and test titles still use Portuguese.

## Before running setup on a real console

- The user confirmed that the controller works on the target. The operating system detected the Bluetooth gamepad with an active input device.

- Verify Steam Gaming Mode boot, HDMI audio, controller reconnection after reboot, and game launch.
- Confirm which shortcuts and collections actually appear in Steam.
- Check that an existing Kodi library and profiles survive repeated runs.
- Verify LAN-only SSH with key authentication and test Ethernet-to-Wi-Fi failover. Keep another way to access the machine during the test.
- Treat parental controls, scheduling, and agent-driven changes as incomplete until verified separately.
- Record the candidate commit, Bazzite image, steps, and outcomes in the private test notes.

## Home prototype and real-device progress

- The user confirmed launching and exiting a Steam title in Gaming Mode with the controller.
- Kodi was installed from Flathub. The current app ID is `tv.kodi.Kodi` and the verified Flatpak userdata path ends in `data/userdata`.
- Steam persisted the native Kodi shortcut. Keep Kodi installation, the Steam shortcut, and Kodi profile selection distinct when reporting validation.
- Review the Home prototype in `ai/workspace/console-home.html`. It demonstrates app selection, Owner/Kids visibility, and proposed integration routes. It does not launch real applications or enforce access restrictions.
- The user approved Steam Gaming Mode as the primary launcher. Keep the separate Home prototype paused.
- The December 17 launcher review records Steam Gaming Mode as the approved launcher and OpenGamepadUI and a potential Flex Launcher fork as fallbacks. The separate Home prototype is paused while this option is evaluated. See the launcher review in `third-party-solutions.md`.
- A read-only check on the target found OpenGamepadUI installed as a desktop app. The registered Steam Big Picture Plus session still launches Steam and adds the OpenGamepadUI quick-access menu. No standalone OpenGamepadUI session was registered.
- OpenGamepadUI is an installed alternative to evaluate if needed. Flex Launcher is the approved fork candidate if a custom launcher becomes necessary. Do not start the fork while the Steam integration is being evaluated.

## Steam streaming setup

- All 12 catalog entries were persisted in Steam through Bazzite's shortcut helper.
- Google Chrome from Flathub now launches nine web streaming services through separate profiles (`Disney+`, `HBO Max`, `Prime Video`, `Globoplay`, `Claro tv+`, `Apple TV+`, `Paramount+`, `Pluto TV`, `Crunchyroll`). `YouTube` runs native **VacuumTube** (`rocks.shy.VacuumTube`, Flathub `--user`) and `Netflix` was switched to native **Vacuumflix** `v1.5.3` (`io.vacuumflix.Vacuumflix`, official GitHub release `.flatpak`, SHA-256 verified, `--user`, with `devices=all` and `/run/udev:ro`), both keeping their existing Steam shortcuts and artwork while using native Gamepad mode. `Stremio` stays a native Flatpak (`com.stremio.Stremio`), and old Firefox/Chrome YouTube and Netflix profiles were retained. [Chrome on Flathub](https://flathub.org/en/apps/com.google.Chrome) · [VacuumTube on GitHub](https://github.com/shy1132/VacuumTube) · [Vacuumflix on GitHub](https://github.com/Ciphay/Vacuumflix)
- The earlier Firefox pass showed ten recognizable signed-out pages and stalled on the Disney+ loading screen. Check launches and playback in Game Mode with Chrome and VacuumTube. The HBO Max shortcut uses the Brazilian landing page.
- Verified all 39 replacement artwork files (portrait, landscape, and hero) across the twelve streaming shortcuts and Kodi. Prior art was backed up. The new art uses each service's mark, with the [current HBO Max mark](https://commons.wikimedia.org/wiki/File:HBO_Max_(2025).svg) and [Claro's Claro tv+ mark](https://mondrian.claro.com.br/brands/horizontal/tertiary/claro-tvmais.svg). The Steam library database contained no Console Home Prototype shortcut.
- Installed individual icon PNGs. A bounded one-shot job waits for Steam to close normally before updating the shortcut icon paths. The VDF change passed a dry run against a copy of the target database, including a second run with no changes. Confirm the actual library after refresh.
- Added a self-contained offline Steam Input layout (`Console Streaming (meu-console)` v2) in `ai/workspace/steam-streaming-controller.vdf` and integrated its idempotent installation into `ai/workspace/register-steam-streaming.py` (`--controller-layouts-only`, `--prepare-only`, or full run). It maps Left Stick to mouse (with Hold `LT` mode-shift to Precision Cursor), `A` to Left Click, `B` to Back, `X` to Virtual Keyboard, `Y` to Play/Pause (`Space`), Right Stick to vertical scroll and horizontal seek (`R3` = `F`), D-pad to arrow keys, `LB`/`RB` to Volume Down/Up, `RT` to `Enter`, `Start` to `Esc`, `Select` to `Ctrl+W`, and back paddles to Right Click / `F5` / `F` / `F11`.
- Applied the v2 mouse layout across the 10 mouse-mode streaming shortcuts (9 Chrome web apps + Stremio) on the target with timestamped backups, fixed `register-steam-streaming.py` after `controller_ui.txt` showed Steam looks up per-device Bluetooth/USB IDs (`<device-id>.vdf`) rather than only `controller_*.vdf` (wrote 40 per-device layout files across all 10 mouse-mode apps), kept `youtube` and `netflix` in native Gamepad mode for VacuumTube/Vacuumflix, preserved existing game bindings, and left Kodi untouched. User confirmed the controller now works across Stremio and the streaming apps, and asked to revisit the button mapping next session to match the earlier preferred key layout.
- Kodi's live profile configuration contains Owner and Kids, English (US), and a reduced Estuary menu (with the `Add-ons` menu tab re-enabled via `homemenunoprogramsbutton=false` with a timestamped backup).
- Added idempotent Kodi legitimate streaming addon setup in `ai/workspace/setup-kodi-streaming.py` and applied it on the target (with timestamped backups of `guisettings.xml`, `sources.xml`, and `Addons33.db`, preserving the existing `Movies and TV` video source and `Owner`/`Kids` profiles). Installed and enabled 22 addons total: `repository.slyguy` (0.0.9), `repository.sandmann79.plugins` (1.0.4), `script.module.inputstreamhelper` (0.8.6), `slyguy.disney.plus` (Disney+), `slyguy.max` (HBO Max), `slyguy.paramount.plus` (Paramount+), `slyguy.pluto.tv.provider` (Pluto TV), `plugin.video.amazon-test` (Amazon Prime Video), plus transitive dependencies alongside bundled `inputstream.adaptive` and `peripheral.joystick`. Chrome Steam shortcuts remain intact as fallback.
- User confirmed `VacuumTube` works very well on the target console with the 8BitDo controller. Installed **Decky Loader** `v4.0.0` (`plugin_loader.service` enabled and active, SELinux `bin_t` applied, `/home/deck` symlink created, `.cef-enable-remote-debugging` enabled) and **CSS Loader** `2.1.3` (`~/homebrew/plugins/SDH-CssLoader`). Live CEF inspection (confirmed by upstream reports) revealed that Steam build `1797451042` (Dec 2026) switched to 12-character trailing-dash CSS module hashes, whereas DeckThemes' `stable.json` and `beta.json` still map only legacy 22-character hashes. Built and deployed a clean self-contained theme **`meu-console TV` v1.1** (`ai/workspace/meu-console-tv-theme/` and idempotent `ai/workspace/setup-decky-theme.py --prune-legacy`) targeting the live Steam build directly: hides What's New / Friends / Recommended on Home only (preserving Library), expands Hero artwork to full-screen `100vh` with vignette, anchors the Recent Games/Apps carousel in the lower half with rounded cards (`shared.css`), and styles Main Menu (`mainmenu.css`) and Quick Access (`quickaccess.css`) as rounded dark-glass panels with normal width and zero clipping. Pruned all 38 non-functional legacy DeckThemes directories from `~/homebrew/themes/` and verified zero-change idempotency on a second run. User confirmed Home/Library/borders working and is now signing in and testing streaming apps one by one.
- Keep launch and return tests separate from sign-in, playback authorization, 1080p, and 8BitDo navigation tests.

## Target power settings

- KDE is configured on AC for no automatic suspend and display off after 7,200 seconds, including on the lock screen. Steam Game Mode has independent idle settings. Its previous observed AC suspend was at 3,600 seconds. Changing and validating Game Mode's AC settings is pending.
