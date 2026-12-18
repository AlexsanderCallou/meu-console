#!/usr/bin/env bats
load helpers
setup() { setup_isolated; }

@test "main non-interactive apply exits 0 and reports .local" {
  run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 0 ]
  [[ "$output" == *".local"* ]]
  [ -s "$XDG_CONFIG_HOME/meu-console/receita.conf" ]
}

@test "main console phase runs and mentions Kids profile in summary" {
  run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 0 ]
  [[ "$output" == *Kids* ]]
}

@test "main with Kodi creates local sources.xml under tv.kodi.Kodi data/userdata" {
  run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 0 ]
  [ -f "$HOME/.var/app/tv.kodi.Kodi/data/userdata/sources.xml" ]
}

@test "main installs Stremio only once during full apply" {
  run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 0 ]
  [ "$(grep -c 'install --user -y flathub com.stremio.Stremio' "$STUB_LOG_DIR/flatpak.log")" -eq 1 ]
}

@test "script references bazzite-deck-nvidia instead of legacy desktop label" {
  grep -q "bazzite-deck-nvidia" "$REPO/meu-console.sh"
  ! grep -qE "bazzite-nvidia([^-]|\$)" "$REPO/meu-console.sh"
}

@test "main refuses to run outside Bazzite without mutating system" {
  OS_RELEASE="$REPO/tests/fix/ubuntu" run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 2 ]
  [ -z "$(ls -A "$STUB_LOG_DIR")" ]
}

@test "main is idempotent for recipe on repeated apply runs" {
  "$REPO/meu-console.sh" --apply >/dev/null 2>&1
  "$REPO/meu-console.sh" --apply >/dev/null 2>&1
  ! ls "$XDG_CONFIG_HOME"/meu-console/receita.conf.bak-* 2>/dev/null
}

@test "main --help prints usage without mutating system" {
  run "$REPO/meu-console.sh" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *Usage* ]]
  [ -z "$(ls -A "$STUB_LOG_DIR")" ]
}

@test "main never forces reboot or poweroff" {
  run "$REPO/meu-console.sh" --apply
  ! grep -rq "reboot\|systemctl.*poweroff" "$STUB_LOG_DIR"
}

@test "main default run previews selections on stdout in order without writing files or calling commands" {
  local stdout_file="$BATS_TEST_TMPDIR/plan.out"
  "$REPO/meu-console.sh" >"$stdout_file" 2>/dev/null
  grep -q '^== Proposed console selections ==$' "$stdout_file"
  grep -q '^media_center=kodi$' "$stdout_file"
  local hdr_line val_line
  hdr_line="$(grep -n '^== Proposed console selections ==$' "$stdout_file" | cut -d: -f1)"
  val_line="$(grep -n '^media_center=kodi$' "$stdout_file" | cut -d: -f1)"
  [ "$hdr_line" -lt "$val_line" ]
  [ ! -e "$XDG_CONFIG_HOME/meu-console" ]
  [ ! -e "$HOME/.var/app" ]
  [ ! -e "$XDG_STATE_HOME/meu-console" ]
  [ ! -e "$MC_DATA_DIR" ]
  [ -z "$(ls -A "$STUB_LOG_DIR")" ]
}

@test "main executes --plan when piped via bash -s from stdin" {
  run bash -c "bash -s -- --plan < '$REPO/meu-console.sh'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Proposed console selections"* ]]
  [ ! -e "$XDG_CONFIG_HOME/meu-console" ]
}

@test "main unattended apply leaves AI assistant, network services, and companion tools alone" {
  local fake_tools="$BATS_TEST_TMPDIR/tools"
  local marker="$BATS_TEST_TMPDIR/tool-ran"
  mkdir -p "$fake_tools"
  cat > "$fake_tools/register-steam-streaming.py" <<EOF
open("$marker", "w").write("ran")
EOF
  MC_TOOLS_DIR="$fake_tools" run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 0 ]
  [ ! -s "$STUB_LOG_DIR/npm.log" ]
  [ ! -s "$STUB_LOG_DIR/cmd.log" ]
  [ ! -s "$STUB_LOG_DIR/systemctl.log" ]
  [ ! -e "$marker" ]
}

@test "run_companion_tools defaults to skip on interactive Enter" {
  local fake_tools="$BATS_TEST_TMPDIR/tools"
  local marker="$BATS_TEST_TMPDIR/tool-ran"
  mkdir -p "$fake_tools"
  cat > "$fake_tools/register-steam-streaming.py" <<EOF
open("$marker", "w").write("ran")
EOF
  MC_TOOLS_DIR="$fake_tools" INTERACTIVE=1 run_companion_tools <<<$'\n'
  [ ! -e "$marker" ]
  [[ "${PENDING[*]}" == *"register-steam-streaming.py"* ]]
}

@test "run_companion_tools runs opted-in scripts from sibling tools directory" {
  local fake_tools="$BATS_TEST_TMPDIR/tools"
  local marker="$BATS_TEST_TMPDIR/ran.log"
  mkdir -p "$fake_tools"
  cat > "$fake_tools/register-steam-streaming.py" <<EOF
open("$marker", "a").write("streaming\n")
EOF
  cat > "$fake_tools/setup-kodi-streaming.py" <<EOF
open("$marker", "a").write("kodi\n")
EOF
  cat > "$fake_tools/setup-emulation.py" <<EOF
import sys
open("$marker", "a").write("emulation:" + " ".join(sys.argv[1:]) + "\n")
EOF
  cat > "$fake_tools/setup-decky-theme.py" <<EOF
open("$marker", "a").write("decky\n")
EOF
  cat > "$fake_tools/setup-power-performance.py" <<EOF
open("$marker", "a").write("power\n")
EOF
  recipe_init "$BATS_TEST_TMPDIR/r.conf"
  recipe_set roms_path "/var/mnt/custom-roms"
  MC_TOOLS_DIR="$fake_tools" INTERACTIVE=1 run_companion_tools <<<$'y\ny\ny\ny\ny\n'
  grep -qxF "streaming" "$marker"
  grep -qxF "kodi" "$marker"
  grep -qxF "emulation:--roms-root /var/mnt/custom-roms --non-interactive" "$marker"
  grep -qxF "decky" "$marker"
  grep -qxF "power" "$marker"
}

@test "run_companion_tools skips cleanly without pending notes when tools directory is absent" {
  PENDING=()
  MC_TOOLS_DIR="$BATS_TEST_TMPDIR/missing-tools" INTERACTIVE=1 run_companion_tools <<<$'y\n'
  [ "${#PENDING[@]}" -eq 0 ]
}
