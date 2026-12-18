#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "ai_execute_rest: nao age (nao chama o harness) em modo nao-interativo" {
  recipe_set store_apps "app.fora.do.catalogo"
  ai_execute_rest
  ! stub_called cmd
}

@test "ai_execute_rest: item fora do catalogo vira pendencia" {
  recipe_set store_apps "app.fora.do.catalogo"
  ai_execute_rest
  printf '%s\n' "${PENDING[@]}" | grep -q "app.fora.do.catalogo"
}

@test "ai_execute_rest: tudo no catalogo = nada pra IA" {
  recipe_set store_apps "com.spotify.Client"
  ai_execute_rest
  ! stub_called cmd
  printf '%s\n' "${PENDING[@]:-}" | grep -qv "com.spotify.Client"
}

@test "guarda-corpo exige confirmacao (propoe->confirma)" {
  write_ai_guardrail
  grep -qi "confirm" "$MC_CONFIG_DIR"/ai-guardrail*
}

@test "ai_execute_rest lists pending apps without starting the agent interactively" {
  INTERACTIVE=1
  recipe_set store_apps "app.outside.Catalog"
  ai_execute_rest <<< y
  ! stub_called cmd
  [[ "${PENDING[*]}" == *app.outside.Catalog* ]]
}
