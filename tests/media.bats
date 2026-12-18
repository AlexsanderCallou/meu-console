#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "install_media_center installs Kodi via user-scope Flatpak (tv.kodi.Kodi)" {
  recipe_set media_center kodi
  install_media_center
  stub_log_of flatpak | grep -q 'install --user -y flathub tv.kodi.Kodi'
}

@test "install_media_center is idempotent when Kodi is already installed" {
  recipe_set media_center kodi
  export FLATPAK_INSTALLED="tv.kodi.Kodi"
  install_media_center
  ! stub_log_of flatpak | grep -q 'install'
}

@test "install_media_center skips Kodi when media_center is none" {
  recipe_set media_center none
  install_media_center
  ! stub_log_of flatpak | grep -q 'tv.kodi.Kodi'
}

@test "install_media_center does not duplicate Stremio installation even when Kodi is enabled" {
  recipe_set media_center kodi
  recipe_set streaming_services "stremio"
  install_media_center
  stub_log_of flatpak | grep -q 'install --user -y flathub tv.kodi.Kodi'
  ! stub_log_of flatpak | grep -q 'com.stremio.Stremio'
}

@test "kodi_local_library generates sources.xml under tv.kodi.Kodi data/userdata" {
  kodi_local_library "/mnt/media/movies"
  [ -f "$HOME/.var/app/tv.kodi.Kodi/data/userdata/sources.xml" ]
  grep -Fq "/mnt/media/movies" "$HOME/.var/app/tv.kodi.Kodi/data/userdata/sources.xml"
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
