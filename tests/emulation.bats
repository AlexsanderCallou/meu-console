#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "detect_roms_mount: retorna um caminho (com fallback)" {
  run detect_roms_mount
  [ -n "$output" ]
}

@test "install_emulation: usa ujust quando disponivel e nao baixa conteudo" {
  recipe_set roms_path "/mnt/roms"
  recipe_set emulation_frontend emudeck
  install_emulation
  stub_called ujust
  ! grep -Eiq "download|wget|curl .*rom|bios" "$STUB_LOG_DIR"/*.log
}

@test "install_emulation: front-end diferente de emudeck nao chama ujust" {
  recipe_set emulation_frontend es-de
  install_emulation
  ! stub_called ujust
}
