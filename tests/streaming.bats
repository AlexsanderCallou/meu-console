#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "setup_streaming creates isolated web launchers only for selected web services" {
  recipe_set streaming_services "disneyplus,globoplay"
  setup_streaming
  grep -rq -- "--app=" "$MC_DATA_DIR/launchers/disney.sh"
  grep -rq -- "disneyplus" "$MC_DATA_DIR/launchers/disney.sh"
  grep -rq -- "globoplay" "$MC_DATA_DIR/launchers/globoplay.sh"
  [ ! -f "$MC_DATA_DIR/launchers/hbo-max.sh" ]
  [ "$(find "$MC_DATA_DIR/launchers" -maxdepth 1 -name '*.sh' | wc -l)" -eq 2 ]
}

@test "setup_streaming treats Netflix as native Vacuumflix without Flathub install or web launcher" {
  recipe_set streaming_services "netflix"
  export FLATPAK_INSTALLED="io.vacuumflix.Vacuumflix"
  setup_streaming
  [ ! -f "$MC_DATA_DIR/launchers/netflix.sh" ]
  [ -x "$MC_DATA_DIR/launchers/io.vacuumflix.Vacuumflix.sh" ]
  grep -q 'flatpak run io.vacuumflix.Vacuumflix' "$MC_DATA_DIR/launchers/io.vacuumflix.Vacuumflix.sh"
  ! stub_log_of flatpak | grep -q 'install --user -y flathub io.vacuumflix.Vacuumflix'
}

@test "setup_streaming records a pending bundle note when Vacuumflix is not installed" {
  recipe_set streaming_services "netflix"
  setup_streaming
  [ ! -f "$MC_DATA_DIR/launchers/netflix.sh" ]
  [ ! -f "$MC_DATA_DIR/launchers/io.vacuumflix.Vacuumflix.sh" ]
  ! stub_log_of flatpak | grep -q 'install --user -y flathub io.vacuumflix.Vacuumflix'
  printf '%s\n' "${PENDING[@]}" | grep -q 'io.vacuumflix.Vacuumflix'
}

@test "setup_streaming installs Stremio and YouTube as native user-scope Flatpaks" {
  recipe_set streaming_services "stremio,youtube"
  setup_streaming
  stub_log_of flatpak | grep -q 'install --user -y flathub com.stremio.Stremio'
  stub_log_of flatpak | grep -q 'install --user -y flathub rocks.shy.VacuumTube'
  [ ! -f "$MC_DATA_DIR/launchers/stremio.sh" ]
  [ ! -f "$MC_DATA_DIR/launchers/youtube.sh" ]
}

@test "setup_streaming adds items to the Streaming collection" {
  recipe_set streaming_services "globoplay"
  setup_streaming
  grep -qxF "Streaming" "$MC_STATE_DIR/collections.list"
  awk -F'\t' '$3=="Streaming"{n++} END{exit !(n>=1)}' "$MC_STATE_DIR/shortcuts.tsv"
}

@test "setup_streaming is a no-op when no services are selected" {
  recipe_set streaming_services ""
  setup_streaming
  [ ! -d "$MC_DATA_DIR/launchers" ] || [ -z "$(ls -A "$MC_DATA_DIR/launchers")" ]
}
