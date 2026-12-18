#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "setup_streaming: so os servicos marcados viram atalho PWA" {
  recipe_set streaming_services "netflix,globoplay"
  setup_streaming
  grep -rq -- "--app=.*netflix" "$MC_DATA_DIR"
  grep -rq -- "--app=.*globoplay" "$MC_DATA_DIR"
  ! grep -rq -- "--app=.*disney" "$MC_DATA_DIR"
}

@test "setup_streaming: Stremio via app nativo (flatpak), nao PWA" {
  recipe_set streaming_services "stremio"
  setup_streaming
  stub_log_of flatpak | grep -q 'com.stremio.Stremio'
  [ ! -f "$MC_DATA_DIR/launchers/stremio.sh" ]
}

@test "setup_streaming: adiciona os itens na collection Streaming" {
  recipe_set streaming_services "netflix"
  setup_streaming
  grep -qxF "Streaming" "$MC_STATE_DIR/collections.list"
  awk -F'\t' '$3=="Streaming"{n++} END{exit !(n>=1)}' "$MC_STATE_DIR/shortcuts.tsv"
}

@test "setup_streaming: sem servicos marcados = no-op" {
  recipe_set streaming_services ""
  setup_streaming
  [ ! -d "$MC_DATA_DIR/launchers" ] || [ -z "$(ls -A "$MC_DATA_DIR/launchers")" ]
}
