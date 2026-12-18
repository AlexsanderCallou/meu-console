#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "wizard_console: nao-interativo grava os campos-chave na receita" {
  wizard_console
  recipe_write
  grep -q '^emulation_frontend=emudeck' "$RECIPE_PATH"
  grep -q '^media_center=kodi' "$RECIPE_PATH"
  grep -q '^roms_path=' "$RECIPE_PATH"
  grep -q '^streaming_services=' "$RECIPE_PATH"
}

@test "wizard_console: com Kodi grava a pasta do acervo (media_library_path)" {
  wizard_console
  [ "$(recipe_get media_center)" = kodi ]
  [ -n "$(recipe_get media_library_path)" ]
}

@test "wizard_console: perfil Kids ligado grava child_profile + pasta + horario" {
  wizard_console
  [ "$(recipe_get child_profile)" = yes ]
  [ -n "$(recipe_get child_library_path)" ]
  [ -n "$(recipe_get child_time_start)" ]
  [ -n "$(recipe_get child_time_end)" ]
}

@test "wizard_console: catalogo de streaming default inclui os 12 servicos do dono" {
  wizard_console
  local svc="$(recipe_get streaming_services)"
  [[ "$svc" == *netflix* ]]
  [[ "$svc" == *stremio* ]]
  [[ "$svc" == *globoplay* ]]
}

@test "wizard_console: nunca grava segredo na receita" {
  wizard_console
  recipe_write
  # só linhas de dados (ignora comentários do cabeçalho)
  ! grep -v '^#' "$RECIPE_PATH" | grep -Eiq 'password|token|secret|_key=|sk-'
}

@test "wizard_console: idempotente — re-run nao duplica chaves" {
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
