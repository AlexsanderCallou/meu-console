#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "detect_roms_mount selects the largest /var/mnt or /mnt mount and falls back to /var/mnt/roms" {
  df() {
    printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
    printf '/dev/sdb1 200000 100000 100000 50%% /mnt/small\n'
    printf '/dev/sda1 400000 100000 300000 25%% /var/mnt/games\n'
  }
  run detect_roms_mount
  [ "$output" = "/var/mnt/games" ]

  df() {
    printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
    printf '/dev/nvme0n1p1 400000 100000 300000 25%% /\n'
  }
  run detect_roms_mount
  [ "$output" = "/var/mnt/roms" ]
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
