#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "kodi_child_profile creates Kids profile with gamepad lock and limited library" {
  kodi_child_profile "/mnt/media/kids"
  grep -q "<name>Kids</name>" "$(kodi_userdata_dir)/profiles.xml"
  grep -qi "gamepad" "$(kodi_userdata_dir)/profiles.xml"
  grep -rq "/mnt/media/kids" "$(kodi_userdata_dir)/profiles/Kids"
}

@test "kodi_child_profile keeps Owner profile unlocked (lockmode 0)" {
  kodi_child_profile "/mnt/media/kids"
  grep -q "<lockmode>0</lockmode>" "$(kodi_userdata_dir)/profiles.xml"
}

@test "kodi_child_profile does not duplicate Kids profile on re-run" {
  kodi_child_profile "/mnt/media/kids"
  kodi_child_profile "/mnt/media/kids"
  [ "$(grep -c '<name>Kids</name>' "$(kodi_userdata_dir)/profiles.xml")" -eq 1 ]
}

@test "child_mode_notes reminds user to lock desktop and test Kodi" {
  child_mode_notes
  printf '%s\n' "${PENDING[@]}" | grep -qi "desktop"
  printf '%s\n' "${PENDING[@]}" | grep -qi "Kodi"
}
