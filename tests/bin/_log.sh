# shellcheck shell=bash
# Common stub helper: records each invocation in $STUB_LOG_DIR/<name>.log.
stub_log() {
  local name="$1"; shift
  [[ -n "${STUB_LOG_DIR:-}" ]] || return 0
  printf '%s\n' "$*" >> "$STUB_LOG_DIR/$name.log"
}
