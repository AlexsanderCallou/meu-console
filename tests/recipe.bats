#!/usr/bin/env bats
load helpers
setup() { setup_isolated; P="$BATS_TEST_TMPDIR/receita.conf"; recipe_init "$P"; }

@test "recipe_set and recipe_get round-trip values" {
  recipe_set hub steam-gamemode
  [ "$(recipe_get hub)" = steam-gamemode ]
}

@test "recipe_set overwrites an existing key without duplicates" {
  recipe_set hub a; recipe_set hub b; recipe_write
  [ "$(grep -c '^hub=' "$P")" -eq 1 ]
  grep -q '^hub=b$' "$P"
}

@test "recipe_set rejects secret key names" {
  for k in ai_api_key steam_password gh_token app_secret; do
    run recipe_set "$k" x
    [ "$status" -ne 0 ]
  done
}

@test "recipe_set rejects invalid keys and multiline values" {
  run recipe_set "Bad Key" x
  [ "$status" -ne 0 ]
  run recipe_set ok $'a\nb'
  [ "$status" -ne 0 ]
}

@test "recipe_init reloads existing recipe preserving previous answers" {
  recipe_set roms_path /mnt/roms; recipe_write
  recipe_init "$P"
  [ "$(recipe_get roms_path)" = /mnt/roms ]
}

@test "recipe_write avoids creating backups when unchanged" {
  recipe_set a 1; recipe_write; recipe_write
  ! ls "$P".bak-* 2>/dev/null
}

@test "recipe_init parses files without executing embedded shell code" {
  printf 'x=$(touch %s/pwned)\n' "$BATS_TEST_TMPDIR" > "$P"
  recipe_init "$P"
  [ ! -e "$BATS_TEST_TMPDIR/pwned" ]
  [ "$(recipe_get x)" = "\$(touch $BATS_TEST_TMPDIR/pwned)" ]
}

@test "recipe_init stores default recipe outside the repository under XDG" {
  recipe_init
  [[ "$RECIPE_PATH" == "$XDG_CONFIG_HOME/meu-console/"* ]]
}
