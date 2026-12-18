#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }
SECRETS() { echo "$XDG_CONFIG_HOME/meu-console/secrets.env"; }

@test "install_ai_harness: instala Command Code via npm se ausente" {
  PATH="$(path_without cmd)"
  INTERACTIVE=1
  install_ai_harness <<<"1"
  stub_log_of npm | grep -q "i -g command-code"
  [ "$(recipe_get ai_harness)" = command-code ]
}
@test "install_ai_harness: ja instalado = nao reinstala" {
  INTERACTIVE=1
  install_ai_harness <<<"1"
  ! stub_called npm
}
@test "install_ai_harness: opcao 'nenhum'" {
  INTERACTIVE=1
  install_ai_harness <<<"2"
  [ "$(recipe_get ai_harness)" = none ]
  ! stub_called npm
}
@test "store_ai_key: grava fora do repo com 600 e nunca no repo" {
  k="sk-teste-$RANDOM$RANDOM$RANDOM"
  store_ai_key <<<"$k"
  f=$(SECRETS)
  [ "$(stat -c %a "$f")" = 600 ]
  grep -q "$k" "$f"
  ! grep -rq "$k" "$REPO" --exclude-dir=.git
}
@test "store_ai_key: entrada vazia nao cria arquivo" {
  store_ai_key <<<""
  [ ! -e "$(SECRETS)" ]
}
@test "store_ai_key: chave com aspas e preservada ao reler" {
  store_ai_key <<<"ab'c\$d"
  ( source "$(SECRETS)"; [ "$COMMAND_CODE_API_KEY" = "ab'c\$d" ] )
}
@test "configure_ai_provider: grava modo de auth na receita, sem chave" {
  configure_ai_provider
  recipe_write
  grep -q "^ai_auth=" "$RECIPE_PATH"
  ! grep -qi "sk-" "$RECIPE_PATH"
}
@test "write_ai_guardrail: exige confirmacao, proibe sudo silencioso, define log" {
  write_ai_guardrail
  g="$XDG_CONFIG_HOME/meu-console/ai-guardrail.md"
  grep -qi "confirm" "$g"
  grep -qi "sudo" "$g"
  grep -qi "pirat" "$g"
  grep -q "ai-actions.log" "$g"
}
@test "validate_ai: ok com o harness respondendo" {
  recipe_set ai_harness command-code
  run validate_ai
  [ "$status" -eq 0 ]
  stub_log_of cmd | grep -q -- "-p"
}
@test "validate_ai: falha vira aviso, nao derruba o script" {
  recipe_set ai_harness command-code
  CMD_FAIL=1 run validate_ai
  [ "$status" -eq 0 ]
  [[ "$output" == *"cmd login"* ]]
}
@test "validate_ai: harness 'none' pula" {
  recipe_set ai_harness none
  run validate_ai
  [ "$status" -eq 0 ]
  ! stub_called cmd
}
