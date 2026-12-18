#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "setup_child_schedule generates check script, systemd service, and timer" {
  setup_child_schedule "09:00" "20:00"
  grep -q "09:00" "$MC_DATA_DIR/child-enforce.sh"
  grep -q "20:00" "$MC_DATA_DIR/child-enforce.sh"
  [ -x "$MC_DATA_DIR/child-enforce.sh" ]
  [ -f "$HOME/.config/systemd/user/meu-console-child.timer" ]
  grep -q "child-enforce.sh" "$HOME/.config/systemd/user/meu-console-child.service"
}

@test "setup_child_schedule is idempotent on repeated runs" {
  setup_child_schedule "09:00" "20:00"
  cp -a "$MC_DATA_DIR/child-enforce.sh" "$BATS_TEST_TMPDIR/before"
  setup_child_schedule "09:00" "20:00"
  cmp -s "$MC_DATA_DIR/child-enforce.sh" "$BATS_TEST_TMPDIR/before"
}

@test "setup_child_schedule leaves the systemd timer disabled as a pending step" {
  setup_child_schedule "09:00" "20:00"
  ! stub_called systemctl
}

@test "setup_child_schedule skips invalid input before generating a shell script" {
  setup_child_schedule '09:00" invalid' "20:00"
  [ ! -e "$MC_DATA_DIR/child-enforce.sh" ]
  [[ "${PENDING[*]}" == *HH:MM* ]]
}
