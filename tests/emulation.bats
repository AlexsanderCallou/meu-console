#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "detect_roms_mount returns a path with fallback" {
  run detect_roms_mount
  [ -n "$output" ]
}

@test "install_emulation invokes ujust get-emudeck install without downloading ROMs or BIOS" {
  recipe_set roms_path "/mnt/roms"
  recipe_set emulation_frontend emudeck
  install_emulation
  stub_log_of ujust | grep -qxF "get-emudeck install"
  ! grep -Eiq "download|wget|curl .*rom|bios" "$STUB_LOG_DIR"/*.log
}

@test "install_emulation skips ujust when frontend is not emudeck" {
  recipe_set emulation_frontend es-de
  install_emulation
  ! stub_called ujust
}
