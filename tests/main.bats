#!/usr/bin/env bats
load helpers
setup() { setup_isolated; }

@test "main: nao-interativo de ponta a ponta (mockado) sai 0 e reporta .local" {
  run "$REPO/meu-console.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *".local"* ]]
  [ -s "$XDG_CONFIG_HOME/meu-console/receita.conf" ]
}
@test "main: recusa fora do Bazzite sem mutar nada" {
  OS_RELEASE="$REPO/tests/fix/ubuntu" run "$REPO/meu-console.sh"
  [ "$status" -eq 2 ]
  [ -z "$(ls -A "$STUB_LOG_DIR")" ]
}
@test "main: rodar 2x e idempotente para a receita" {
  "$REPO/meu-console.sh" >/dev/null 2>&1
  "$REPO/meu-console.sh" >/dev/null 2>&1
  ! ls "$XDG_CONFIG_HOME"/meu-console/receita.conf.bak-* 2>/dev/null
}
@test "main: --help nao muta nada" {
  run "$REPO/meu-console.sh" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *Uso* ]]
  [ -z "$(ls -A "$STUB_LOG_DIR")" ]
}
@test "main: nao forca reboot" {
  run "$REPO/meu-console.sh"
  ! grep -rq "reboot\|systemctl.*poweroff" "$STUB_LOG_DIR"
}
