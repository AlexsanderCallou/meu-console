# shellcheck shell=bash
# Common test setup: isolated HOME, stubs on PATH, per-test logs, no host mutations.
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

# Build a PATH with all stubs except the named commands (simulates missing tools).
path_without() {
  local d="$BATS_TEST_TMPDIR/bin-without" f
  mkdir -p "$d"
  for f in "$STUBS"/*; do
    local n; n="$(basename "$f")"
    [[ " $* " == *" $n "* ]] || ln -sf "$f" "$d/$n"
  done
  printf '%s' "$d:/usr/local/bin:/usr/bin:/bin"
}

stub_called() { [[ -s "$STUB_LOG_DIR/$1.log" ]]; }
stub_log_of() { cat "$STUB_LOG_DIR/$1.log" 2>/dev/null; }
