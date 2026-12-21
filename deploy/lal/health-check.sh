#!/usr/bin/env bash
set -euo pipefail
umask 077

BASE="${1:-http://127.0.0.1:${PERSONA_LAL_PORT:-28660}}"
case "$BASE" in
  http://127.0.0.1:*|http://localhost:*) ;;
  *)
    echo "health-check only accepts a loopback URL" >&2
    exit 2
    ;;
esac

command -v curl >/dev/null || { echo "missing required tool: curl" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/persona-health.XXXXXX")"
TEST_HOME="$TMP/home"
TEST_CODEX_HOME="$TEST_HOME/.codex"
mkdir -p "$TEST_CODEX_HOME"
cleanup() { rm -rf -- "$TMP"; }
trap cleanup EXIT

isolated() {
  env HOME="$TEST_HOME" PERSONA_HOME="$TEST_HOME" CODEX_HOME="$TEST_CODEX_HOME" "$@"
}
isolated curl -q --fail --silent --show-error --max-time 5 "$BASE/api/v1/health"
isolated curl -q --fail --silent --show-error --max-time 5 "$BASE/healthz"
echo
