#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "install_store_apps: instala os marcados via flatpak" {
  recipe_set store_apps "com.spotify.Client"
  install_store_apps
  stub_log_of flatpak | grep -q 'install .*com.spotify.Client'
}

@test "install_store_apps: idempotente (ja instalado = nao reinstala)" {
  recipe_set store_apps "com.spotify.Client"
  export FLATPAK_INSTALLED="com.spotify.Client"
  install_store_apps
  ! stub_log_of flatpak | grep -q 'install'
}

@test "install_store_apps: sem marcados = no-op" {
  recipe_set store_apps ""
  install_store_apps
  ! stub_called flatpak
}

@test "install_store_apps skips applications outside the catalog" {
  recipe_set store_apps "app.outside.Catalog"
  install_store_apps
  ! stub_called flatpak
}
