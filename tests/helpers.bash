# shellcheck shell=bash
# Setup comum: HOME isolado, stubs no PATH, logs por teste, nada toca o sistema.
REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
STUBS="$REPO/tests/bin"

setup_isolated() {
  export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state"
  export STUB_LOG_DIR="$BATS_TEST_TMPDIR/log"; mkdir -p "$STUB_LOG_DIR"
  export MEU_CONSOLE_ROOT="$BATS_TEST_TMPDIR/root"; mkdir -p "$MEU_CONSOLE_ROOT"
  export PATH="$STUBS:$PATH"
  export MEU_CONSOLE_INTERACTIVE=0
  export OS_RELEASE="$REPO/tests/fix/bazzite"
  # shellcheck source=../meu-console.sh
  source "$REPO/meu-console.sh"
}

# PATH com os stubs, exceto os nomes dados (simula comando ausente).
path_without() {
  local d="$BATS_TEST_TMPDIR/bin-sem" f
  mkdir -p "$d"
  for f in "$STUBS"/*; do
    local n; n="$(basename "$f")"
    [[ " $* " == *" $n "* ]] || ln -sf "$f" "$d/$n"
  done
  # mantem utilitarios do sistema, mas sem os stubs originais
  printf '%s' "$d:/usr/local/bin:/usr/bin:/bin"
}

stub_called() { [[ -s "$STUB_LOG_DIR/$1.log" ]]; }
stub_log_of() { cat "$STUB_LOG_DIR/$1.log" 2>/dev/null; }
