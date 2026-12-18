#!/usr/bin/env bats
load helpers
setup() { setup_isolated; }

@test "main: nao-interativo de ponta a ponta (mockado) sai 0 e reporta .local" {
  run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 0 ]
  [[ "$output" == *".local"* ]]
  [ -s "$XDG_CONFIG_HOME/meu-console/receita.conf" ]
}
@test "main: fase console roda e cita o perfil Kids no resumo" {
  run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 0 ]
  [[ "$output" == *Kids* ]]
}
@test "main: com Kodi, gera a fonte local (Netflix offline) do Kodi" {
  run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 0 ]
  [ -f "$HOME/.var/app/org.xbmc.Kodi/.kodi/userdata/sources.xml" ]
}
@test "script usa bazzite-deck-nvidia (nao o rotulo antigo do desktop)" {
  grep -q "bazzite-deck-nvidia" "$REPO/meu-console.sh"
  ! grep -qE "bazzite-nvidia([^-]|\$)" "$REPO/meu-console.sh"
}
@test "main: recusa fora do Bazzite sem mutar nada" {
  OS_RELEASE="$REPO/tests/fix/ubuntu" run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 2 ]
  [ -z "$(ls -A "$STUB_LOG_DIR")" ]
}
@test "main: rodar 2x e idempotente para a receita" {
  "$REPO/meu-console.sh" --apply >/dev/null 2>&1
  "$REPO/meu-console.sh" --apply >/dev/null 2>&1
  ! ls "$XDG_CONFIG_HOME"/meu-console/receita.conf.bak-* 2>/dev/null
}
@test "main: --help nao muta nada" {
  run "$REPO/meu-console.sh" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *Usage* ]]
  [ -z "$(ls -A "$STUB_LOG_DIR")" ]
}
@test "main: nao forca reboot" {
  run "$REPO/meu-console.sh" --apply
  ! grep -rq "reboot\|systemctl.*poweroff" "$STUB_LOG_DIR"
}

@test "main: the default run previews changes without writing files or calling system commands" {
  run "$REPO/meu-console.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Proposed console selections"* ]]
  [ ! -e "$XDG_CONFIG_HOME/meu-console" ]
  [ ! -e "$HOME/.var/app" ]
  [ ! -e "$XDG_STATE_HOME/meu-console" ]
  [ ! -e "$MC_DATA_DIR" ]
  [ -z "$(ls -A "$STUB_LOG_DIR")" ]
}

@test "main: an unattended apply leaves the AI assistant and network services alone" {
  run "$REPO/meu-console.sh" --apply
  [ "$status" -eq 0 ]
  [ ! -s "$STUB_LOG_DIR/npm.log" ]
  [ ! -s "$STUB_LOG_DIR/cmd.log" ]
  [ ! -s "$STUB_LOG_DIR/systemctl.log" ]
}
