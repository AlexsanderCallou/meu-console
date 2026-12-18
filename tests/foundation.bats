#!/usr/bin/env bats
load helpers
setup() { setup_isolated; }

@test "ask_yes_no uses default yes on Enter" {
  INTERACTIVE=1
  run ask_yes_no "Proceed?" y <<<""
  [ "$status" -eq 0 ]
}

@test "ask_yes_no accepts explicit no answer" {
  INTERACTIVE=1
  run ask_yes_no "Proceed?" y <<<"n"
  [ "$status" -eq 1 ]
}

@test "ask_yes_no uses default in non-interactive mode" {
  INTERACTIVE=0
  run ask_yes_no "Proceed?" n
  [ "$status" -eq 1 ]
}

@test "ask_choice returns the default option on Enter" {
  INTERACTIVE=1
  [ "$(ask_choice "Pick" 2 a b c 2>/dev/null <<<"")" = b ]
}

@test "ask_choice selects the numbered option" {
  INTERACTIVE=1
  [ "$(ask_choice "Pick" 1 a b c 2>/dev/null <<<"3")" = c ]
}

@test "ask_choice returns the default in non-interactive mode" {
  INTERACTIVE=0
  [ "$(ask_choice "Pick" 1 a b 2>/dev/null)" = a ]
}

@test "ask_choice rejects more than 3 options" {
  run ask_choice "Pick" 1 a b c d
  [ "$status" -ne 0 ]
}

@test "ask_text returns the default on Enter" {
  INTERACTIVE=1
  [ "$(ask_text "Name" "player" 2>/dev/null <<<"")" = player ]
}

@test "INTERACTIVE respects MEU_CONSOLE_INTERACTIVE" {
  run bash -c "MEU_CONSOLE_INTERACTIVE=0 source '$REPO/meu-console.sh'; echo \$INTERACTIVE"
  [ "$output" = 0 ]
}

@test "is_bazzite returns true on Bazzite" {
  OS_RELEASE="$REPO/tests/fix/bazzite" run is_bazzite
  [ "$status" -eq 0 ]
}

@test "is_bazzite returns false on Ubuntu and plain Fedora" {
  OS_RELEASE="$REPO/tests/fix/ubuntu" run is_bazzite
  [ "$status" -ne 0 ]
  OS_RELEASE="$REPO/tests/fix/fedora" run is_bazzite
  [ "$status" -ne 0 ]
}

@test "is_nvidia_image detects the NVIDIA variant" {
  OS_RELEASE="$REPO/tests/fix/bazzite" run is_nvidia_image
  [ "$status" -eq 0 ]
  OS_RELEASE="$REPO/tests/fix/bazzite-amd" run is_nvidia_image
  [ "$status" -ne 0 ]
}

@test "require_bazzite_or_refuse exits 2 outside Bazzite" {
  OS_RELEASE="$REPO/tests/fix/ubuntu" run require_bazzite_or_refuse
  [ "$status" -eq 2 ]
  [[ "$output" == *Bazzite* ]]
}

@test "backup_file creates a timestamped copy preserving contents" {
  f="$BATS_TEST_TMPDIR/sample"; echo content > "$f"
  backup_file "$f"
  b=$(ls "$f".bak-*)
  [ "$(cat "$b")" = content ]
}

@test "backup_file is a no-op for missing files" {
  run backup_file "$BATS_TEST_TMPDIR/missing"
  [ "$status" -eq 0 ]
  ! ls "$BATS_TEST_TMPDIR"/missing.bak-* 2>/dev/null
}

@test "write_if_changed avoids rewriting or backing up unchanged files" {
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
