#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }
SECRETS() { echo "$XDG_CONFIG_HOME/meu-console/secrets.env"; }

@test "install_ai_harness installs Command Code via npm when missing" {
  PATH="$(path_without cmd)"
  INTERACTIVE=1
  install_ai_harness <<<"1"
  stub_log_of npm | grep -q "i -g command-code"
  [ "$(recipe_get ai_harness)" = command-code ]
}

@test "install_ai_harness skips npm when already installed" {
  INTERACTIVE=1
  install_ai_harness <<<"1"
  ! stub_called npm
}

@test "install_ai_harness supports skipping installation" {
  INTERACTIVE=1
  install_ai_harness <<<"2"
  [ "$(recipe_get ai_harness)" = none ]
  ! stub_called npm
}

@test "store_ai_key writes outside the repo with mode 600" {
  k="sk-test-$RANDOM$RANDOM$RANDOM"
  store_ai_key <<<"$k"
  f=$(SECRETS)
  [ "$(stat -c %a "$f")" = 600 ]
  grep -q "$k" "$f"
  ! grep -rq "$k" "$REPO" --exclude-dir=.git
}

@test "store_ai_key does not create a file on empty input" {
  store_ai_key <<<""
  [ ! -e "$(SECRETS)" ]
}

@test "store_ai_key preserves quotes and dollar signs when sourced" {
  store_ai_key <<<"ab'c\$d"
  ( source "$(SECRETS)"; [ "$COMMAND_CODE_API_KEY" = "ab'c\$d" ] )
}

@test "configure_ai_provider records auth mode in recipe without secrets" {
  configure_ai_provider
  recipe_write
  grep -q "^ai_auth=" "$RECIPE_PATH"
  ! grep -qi "sk-" "$RECIPE_PATH"
}

@test "write_ai_guardrail requires confirmation, guards sudo, and sets action log" {
  write_ai_guardrail
  g="$XDG_CONFIG_HOME/meu-console/ai-guardrail.md"
  grep -qi "confirm" "$g"
  grep -qi "sudo" "$g"
  grep -qi "pirat" "$g"
  grep -q "ai-actions.log" "$g"
}

@test "validate_ai succeeds when harness responds" {
  recipe_set ai_harness command-code
  run validate_ai
  [ "$status" -eq 0 ]
  stub_log_of cmd | grep -q -- "-p"
}

@test "validate_ai warns without aborting on harness failure" {
  recipe_set ai_harness command-code
  CMD_FAIL=1 run validate_ai
  [ "$status" -eq 0 ]
  [[ "$output" == *"cmd login"* ]]
}

@test "validate_ai skips when harness is none" {
  recipe_set ai_harness none
  run validate_ai
  [ "$status" -eq 0 ]
  ! stub_called cmd
}
