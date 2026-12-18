#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "make_app_launcher generates an executable fullscreen launcher with isolated Flatpak profiles and safe URL quoting" {
  local raw_url="https://example.com/watch?a=1&b=2&q=it's\$(touch $BATS_TEST_TMPDIR/pwn)"
  f="$(make_app_launcher "Example TV" "$raw_url")"
  [ -x "$f" ]
  bash -n "$f"
  grep -qF -- "--user-data-dir=" "$f"
  grep -qF -- "--start-fullscreen" "$f"
  grep -qF -- "com.google.Chrome" "$f"
  grep -qF -- ".var/app/com.google.Chrome/config/meu-console/profiles/example-tv" "$f"
  grep -qF -- ".var/app/com.brave.Browser/config/meu-console/profiles/example-tv" "$f"
  local parsed_url
  parsed_url="$(bash -c 'eval "$(grep "^URL=" "$1")"; printf "%s" "$URL"' _ "$f")"
  [ "$parsed_url" = "$raw_url" ]
  [ ! -e "$BATS_TEST_TMPDIR/pwn" ]
}

@test "make_app_launcher is idempotent on repeated runs" {
  f="$(make_app_launcher "Netflix" "https://www.netflix.com")"
  cp -a "$f" "$BATS_TEST_TMPDIR/before"
  make_app_launcher "Netflix" "https://www.netflix.com" >/dev/null
  cmp -s "$f" "$BATS_TEST_TMPDIR/before"
}

@test "add_nonsteam_shortcut records in manifest without duplicating on re-run" {
  add_nonsteam_shortcut "Kodi" "/usr/bin/kodi" "Media"
  add_nonsteam_shortcut "Kodi" "/usr/bin/kodi" "Media"
  run awk -F'\t' '$1=="Kodi"{n++} END{print n+0}' "$MC_STATE_DIR/shortcuts.tsv"
  [ "$output" -eq 1 ]
}

@test "add_nonsteam_shortcut records collections without duplicates" {
  add_nonsteam_shortcut "Kodi" "/usr/bin/kodi" "Media"
  add_nonsteam_shortcut "Stremio" "/usr/bin/stremio" "Media"
  run grep -cxF "Media" "$MC_STATE_DIR/collections.list"
  [ "$output" -eq 1 ]
  [ "$(wc -l < "$MC_STATE_DIR/shortcuts.tsv")" -eq 2 ]
}

@test "add_nonsteam_shortcut reports manual work if Steam integration is unavailable" {
  have() { return 1; }
  add_nonsteam_shortcut "Example" "/bin/true" "Media"
  [[ "${PENDING[*]}" == *Example* ]]
}

@test "native Flatpak shortcuts point to a real executable instead of a shell command" {
  recipe_set media_center kodi
  recipe_set streaming_services ""
  install_media_center
  shortcut="$(awk -F '\t' '$1 == "Kodi" {print $2}' "$MC_STATE_DIR/shortcuts.tsv")"
  [[ "$shortcut" == *.desktop ]]
  grep -Fq 'Type=Application' "$shortcut"
  local launcher="$MC_DATA_DIR/launchers/tv.kodi.Kodi.sh"
  grep -Fqx "Exec=\"$launcher\"" "$shortcut"
  [ -x "$launcher" ]
  grep -Fq 'exec flatpak run tv.kodi.Kodi "$@"' "$launcher"
}

@test "a headless run records pending Steam work and leaves the Steam session alone" {
  INTERACTIVE=1
  export DISPLAY=:0
  export SSH_CONNECTION="192.0.2.1 1234 192.0.2.2 22"
  steam_called=0
  steamos-add-to-steam() { steam_called=1; }
  add_nonsteam_shortcut "Example" "/bin/true" "Media"
  [ "$steam_called" -eq 0 ]
  [[ "${PENDING[*]}" == *Example* ]]
}

@test "a local Steam helper receives a file path once for a new shortcut" {
  INTERACTIVE=1
  unset SSH_CONNECTION
  export DISPLAY=:0
  local seen=0
  steamos-add-to-steam() {
    [ "$#" -eq 1 ] && [ "$1" = /bin/true ] || return 1
    seen=$((seen + 1))
  }
  add_nonsteam_shortcut "Example" "/bin/true" "Media"
  add_nonsteam_shortcut "Example" "/bin/true" "Media"
  [ "$seen" -eq 1 ]
}

@test "a Flatpak shortcut replaces an older manifest command with a file path" {
  add_nonsteam_shortcut "Kodi" "flatpak run tv.kodi.Kodi" "Media"
  add_flatpak_shortcut "Kodi" "tv.kodi.Kodi" "Media"
  [ "$(wc -l < "$MC_STATE_DIR/shortcuts.tsv")" -eq 1 ]
  local shortcut
  shortcut="$(cut -f2 "$MC_STATE_DIR/shortcuts.tsv")"
  [[ "$shortcut" == *.desktop ]]
  [ -f "$shortcut" ]
}
