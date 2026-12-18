# shellcheck shell=bash
# Helper comum dos stubs: registra a chamada em $STUB_LOG_DIR/<nome>.log.
stub_log() {
  local name="$1"; shift
  [[ -n "${STUB_LOG_DIR:-}" ]] || return 0
  printf '%s\n' "$*" >> "$STUB_LOG_DIR/$name.log"
}
