#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "wizard_console records key console fields non-interactively" {
  wizard_console
  recipe_write
  grep -q '^emulation_frontend=es-de' "$RECIPE_PATH"
  grep -q '^media_center=none' "$RECIPE_PATH"
  grep -q '^child_profile=no' "$RECIPE_PATH"
  grep -q '^roms_path=' "$RECIPE_PATH"
  grep -q '^streaming_services=' "$RECIPE_PATH"
}

@test "wizard_console records media_library_path when Kodi is explicitly enabled" {
  recipe_set media_center kodi
  wizard_console
  [ "$(recipe_get media_center)" = kodi ]
  [ -n "$(recipe_get media_library_path)" ]
}

@test "wizard_console records child profile path and schedule when explicitly enabled" {
  recipe_set child_profile yes
  wizard_console
  [ "$(recipe_get child_profile)" = yes ]
  [ -n "$(recipe_get child_library_path)" ]
  [ -n "$(recipe_get child_time_start)" ]
  [ -n "$(recipe_get child_time_end)" ]
}

@test "wizard_console default streaming catalog includes expected services" {
  wizard_console
  local svc
  svc="$(recipe_get streaming_services)"
  [[ "$svc" == *netflix* ]]
  [[ "$svc" == *stremio* ]]
  [[ "$svc" == *globoplay* ]]
  [[ "$svc" == *youtube* ]]
}

@test "wizard_console never writes secrets into the recipe" {
  wizard_console
  recipe_write
  ! grep -v '^#' "$RECIPE_PATH" | grep -Eiq 'password|token|secret|_key=|sk-'
}

@test "wizard_console is idempotent and does not duplicate keys on re-run" {
  wizard_console; recipe_write
  recipe_init "$RECIPE_PATH"; wizard_console; recipe_write
  [ "$(grep -c '^media_center=' "$RECIPE_PATH")" -eq 1 ]
}

@test "wizard_console preserves saved streaming and app choices, including empty streaming" {
  recipe_set streaming_services ""
  recipe_set store_apps "com.spotify.Client,app.outside.Catalog"
  recipe_set child_profile no
  wizard_console
  [ "$(recipe_get streaming_services)" = "" ]
  [ "$(recipe_get store_apps)" = "com.spotify.Client,app.outside.Catalog" ]
  [ "$(recipe_get child_profile)" = no ]
}
