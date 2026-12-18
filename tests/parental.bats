#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "kodi_child_profile: cria perfil Kids com trava gamepad e biblioteca limitada" {
  kodi_child_profile "/mnt/midia/desenhos"
  grep -q "<name>Kids</name>" "$(kodi_userdata_dir)/profiles.xml"
  grep -qi "gamepad" "$(kodi_userdata_dir)/profiles.xml"
  grep -rq "/mnt/midia/desenhos" "$(kodi_userdata_dir)/profiles/Kids"
}

@test "kodi_child_profile: perfil do dono nao tem trava (lockmode 0)" {
  kodi_child_profile "/mnt/midia/desenhos"
  # o dono vê tudo: existe um perfil com lockmode 0
  grep -q "<lockmode>0</lockmode>" "$(kodi_userdata_dir)/profiles.xml"
}

@test "kodi_child_profile: re-run nao duplica o perfil Kids" {
  kodi_child_profile "/mnt/midia/desenhos"
  kodi_child_profile "/mnt/midia/desenhos"
  [ "$(grep -c '<name>Kids</name>' "$(kodi_userdata_dir)/profiles.xml")" -eq 1 ]
}

@test "child_mode_notes: lembra de trancar o desktop e deixar so o Kodi" {
  child_mode_notes
  printf '%s\n' "${PENDING[@]}" | grep -qi "desktop"
  printf '%s\n' "${PENDING[@]}" | grep -qi "Kodi"
}
