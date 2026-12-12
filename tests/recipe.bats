#!/usr/bin/env bats
load helpers
setup() { setup_isolated; P="$BATS_TEST_TMPDIR/receita.conf"; recipe_init "$P"; }

@test "recipe_set/get: round-trip" {
  recipe_set hub steam-gamemode
  [ "$(recipe_get hub)" = steam-gamemode ]
}
@test "recipe_set: re-set nao duplica a chave" {
  recipe_set hub a; recipe_set hub b; recipe_write
  [ "$(grep -c '^hub=' "$P")" -eq 1 ]
  grep -q '^hub=b$' "$P"
}
@test "recipe: rejeita chave de segredo" {
  for k in ai_api_key steam_password gh_token app_secret; do
    run recipe_set "$k" x
    [ "$status" -ne 0 ]
  done
}
@test "recipe: rejeita chave invalida e valor multilinha" {
  run recipe_set "Chave Ruim" x
  [ "$status" -ne 0 ]
  run recipe_set ok $'a\nb'
  [ "$status" -ne 0 ]
}
@test "recipe_init: carrega receita existente (re-run mantem respostas)" {
  recipe_set roms_path /mnt/roms; recipe_write
  recipe_init "$P"
  [ "$(recipe_get roms_path)" = /mnt/roms ]
}
@test "recipe_write: re-run sem mudanca nao cria backup" {
  recipe_set a 1; recipe_write; recipe_write
  ! ls "$P".bak-* 2>/dev/null
}
@test "recipe: arquivo e lido sem executar codigo" {
  printf 'x=$(touch %s/pwned)\n' "$BATS_TEST_TMPDIR" > "$P"
  recipe_init "$P"
  [ ! -e "$BATS_TEST_TMPDIR/pwned" ]
  [ "$(recipe_get x)" = "\$(touch $BATS_TEST_TMPDIR/pwned)" ]
}
@test "recipe: caminho default fica fora do repo (XDG)" {
  recipe_init
  [[ "$RECIPE_PATH" == "$XDG_CONFIG_HOME/meu-console/"* ]]
}
