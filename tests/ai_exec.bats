#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "ai_execute_rest does not invoke the harness in non-interactive mode" {
  recipe_set store_apps "app.outside.Catalog"
  ai_execute_rest
  ! stub_called cmd
}

@test "ai_execute_rest records off-catalog apps as pending manual review" {
  recipe_set store_apps "app.outside.Catalog"
  ai_execute_rest
  printf '%s\n' "${PENDING[@]}" | grep -q "app.outside.Catalog"
}

@test "ai_execute_rest is a no-op when all apps are in the catalog" {
  recipe_set store_apps "com.spotify.Client"
  ai_execute_rest
  ! stub_called cmd
  printf '%s\n' "${PENDING[@]:-}" | grep -qv "com.spotify.Client"
}

@test "guardrail policy requires explicit confirmation" {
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
