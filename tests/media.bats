#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "install_media_center: instala Kodi via flatpak" {
  recipe_set media_center kodi
  install_media_center
  stub_log_of flatpak | grep -q 'install .*org.xbmc.Kodi'
}

@test "install_media_center: idempotente (Kodi ja instalado = nao reinstala)" {
  recipe_set media_center kodi
  export FLATPAK_INSTALLED="org.xbmc.Kodi"
  install_media_center
  ! stub_log_of flatpak | grep -q 'install'
}

@test "install_media_center: media_center=none nao instala Kodi" {
  recipe_set media_center none
  install_media_center
  ! stub_log_of flatpak | grep -q 'org.xbmc.Kodi'
}

@test "install_media_center: Stremio nativo quando marcado no streaming" {
  recipe_set media_center none
  recipe_set streaming_services "stremio"
  install_media_center
  stub_log_of flatpak | grep -q 'com.stremio.Stremio'
}

@test "kodi_local_library: gera sources.xml apontando o acervo do usuario" {
  kodi_local_library "/mnt/midia/filmes"
  grep -rq "/mnt/midia/filmes" "$HOME/.var/app/org.xbmc.Kodi"
}

@test "kodi_local_library preserves an existing sources file" {
  local source_file
  source_file="$(kodi_userdata_dir)/sources.xml"
  mkdir -p "$(dirname "$source_file")"
  printf '<sources><video><source><name>Existing</name></source></video></sources>\n' > "$source_file"
  cp "$source_file" "$BATS_TEST_TMPDIR/expected.xml"
  kodi_local_library "/mnt/Movies"
  cmp "$BATS_TEST_TMPDIR/expected.xml" "$source_file"
}

@test "kodi_local_library escapes ampersands and angle brackets in a path" {
  kodi_local_library '/mnt/Movies & TV <4K>'
  grep -Fq '/mnt/Movies &amp; TV &lt;4K&gt;/' "$(kodi_userdata_dir)/sources.xml"
}
