#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "make_app_launcher: gera launcher executavel --app com a url" {
  f="$(make_app_launcher "Netflix" "https://www.netflix.com")"
  [ -x "$f" ]
  grep -qF -- "--app=https://www.netflix.com" "$f"
}

@test "make_app_launcher: idempotente (re-run nao muda o arquivo)" {
  f="$(make_app_launcher "Netflix" "https://www.netflix.com")"
  cp -a "$f" "$BATS_TEST_TMPDIR/antes"
  make_app_launcher "Netflix" "https://www.netflix.com" >/dev/null
  cmp -s "$f" "$BATS_TEST_TMPDIR/antes"
}

@test "add_nonsteam_shortcut: registra no manifesto e nao duplica em re-run" {
  add_nonsteam_shortcut "Kodi" "/usr/bin/kodi" "Midia"
  add_nonsteam_shortcut "Kodi" "/usr/bin/kodi" "Midia"
  run awk -F'\t' '$1=="Kodi"{n++} END{print n+0}' "$MC_STATE_DIR/shortcuts.tsv"
  [ "$output" -eq 1 ]
}

@test "add_nonsteam_shortcut: registra a collection sem duplicar" {
  add_nonsteam_shortcut "Kodi" "/usr/bin/kodi" "Midia"
  add_nonsteam_shortcut "Stremio" "/usr/bin/stremio" "Midia"
  run grep -cxF "Midia" "$MC_STATE_DIR/collections.list"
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
  local launcher="$MC_DATA_DIR/launchers/org.xbmc.Kodi.sh"
  grep -Fqx "Exec=\"$launcher\"" "$shortcut"
  [ -x "$launcher" ]
  grep -Fq 'exec flatpak run org.xbmc.Kodi "$@"' "$launcher"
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
  add_nonsteam_shortcut "Kodi" "flatpak run org.xbmc.Kodi" "Media"
  add_flatpak_shortcut "Kodi" "org.xbmc.Kodi" "Media"
  [ "$(wc -l < "$MC_STATE_DIR/shortcuts.tsv")" -eq 1 ]
  local shortcut
  shortcut="$(cut -f2 "$MC_STATE_DIR/shortcuts.tsv")"
  [[ "$shortcut" == *.desktop ]]
  [ -f "$shortcut" ]
}
