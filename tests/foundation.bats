#!/usr/bin/env bats
load helpers
setup() { setup_isolated; }

@test "ask_yes_no: Enter usa o default (sim)" {
  INTERACTIVE=1
  run ask_yes_no "x?" s <<<""
  [ "$status" -eq 0 ]
}
@test "ask_yes_no: resposta 'n' explicita" {
  INTERACTIVE=1
  run ask_yes_no "x?" s <<<"n"
  [ "$status" -eq 1 ]
}
@test "ask_yes_no: nao-interativo usa o default sem travar" {
  INTERACTIVE=0
  run ask_yes_no "x?" n
  [ "$status" -eq 1 ]
}
@test "ask_choice: Enter devolve a opcao default" {
  INTERACTIVE=1
  [ "$(ask_choice "p" 2 a b c 2>/dev/null <<<"")" = b ]
}
@test "ask_choice: numero escolhe a opcao" {
  INTERACTIVE=1
  [ "$(ask_choice "p" 1 a b c 2>/dev/null <<<"3")" = c ]
}
@test "ask_choice: nao-interativo devolve o default" {
  INTERACTIVE=0
  [ "$(ask_choice "p" 1 a b 2>/dev/null)" = a ]
}
@test "ask_choice: recusa mais de 3 opcoes" {
  run ask_choice "p" 1 a b c d
  [ "$status" -ne 0 ]
}
@test "ask_text: Enter usa o default" {
  INTERACTIVE=1
  [ "$(ask_text "nome" "fulano" 2>/dev/null <<<"")" = fulano ]
}
@test "INTERACTIVE respeita MEU_CONSOLE_INTERACTIVE" {
  run bash -c "MEU_CONSOLE_INTERACTIVE=0 source '$REPO/meu-console.sh'; echo \$INTERACTIVE"
  [ "$output" = 0 ]
}
@test "is_bazzite: verdadeiro no Bazzite" {
  OS_RELEASE="$REPO/tests/fix/bazzite" run is_bazzite
  [ "$status" -eq 0 ]
}
@test "is_bazzite: falso no Ubuntu e no Fedora puro" {
  OS_RELEASE="$REPO/tests/fix/ubuntu" run is_bazzite
  [ "$status" -ne 0 ]
  OS_RELEASE="$REPO/tests/fix/fedora" run is_bazzite
  [ "$status" -ne 0 ]
}
@test "is_nvidia_image: detecta a variante nvidia" {
  OS_RELEASE="$REPO/tests/fix/bazzite" run is_nvidia_image
  [ "$status" -eq 0 ]
  OS_RELEASE="$REPO/tests/fix/bazzite-amd" run is_nvidia_image
  [ "$status" -ne 0 ]
}
@test "require_bazzite_or_refuse: sai 2 fora do Bazzite" {
  OS_RELEASE="$REPO/tests/fix/ubuntu" run require_bazzite_or_refuse
  [ "$status" -eq 2 ]
  [[ "$output" == *Bazzite* ]]
}
@test "backup_file: cria copia com timestamp e preserva o conteudo" {
  f="$BATS_TEST_TMPDIR/arq"; echo conteudo > "$f"
  backup_file "$f"
  b=$(ls "$f".bak-*)
  [ "$(cat "$b")" = conteudo ]
}
@test "backup_file: arquivo inexistente e no-op" {
  run backup_file "$BATS_TEST_TMPDIR/nao-existe"
  [ "$status" -eq 0 ]
  ! ls "$BATS_TEST_TMPDIR"/nao-existe.bak-* 2>/dev/null
}
@test "write_if_changed: nao reescreve (nem faz backup) se igual" {
  f="$BATS_TEST_TMPDIR/cfg"
  printf 'a\n' | write_if_changed "$f"
  printf 'a\n' | write_if_changed "$f"
  ! ls "$f".bak-* 2>/dev/null
  printf 'b\n' | write_if_changed "$f"
  ls "$f".bak-* >/dev/null
  [ "$(cat "$f")" = b ]
}

@test "write_if_changed reports a failed write even when called as a condition" {
  local blocked="$BATS_TEST_TMPDIR/file"
  touch "$blocked"
  if write_if_changed "$blocked/child" <<<content; then return 1; fi
}
