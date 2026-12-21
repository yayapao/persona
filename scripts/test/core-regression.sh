#!/usr/bin/env bash
set -euo pipefail
umask 077

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
CACHE="${PERSONA_TEST_CACHE:-$ROOT/build/lal/test-cache}"
export GOCACHE="${GOCACHE:-$CACHE/go-build}"
export npm_config_cache="${npm_config_cache:-$CACHE/npm}"
mkdir -p "$GOCACHE" "$npm_config_cache"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/persona-core.XXXXXX")"
TEST_HOME="$TMP/home"
TEST_CODEX_HOME="$TEST_HOME/.codex"
MODULE_CACHE="${GOMODCACHE:-$(go env GOMODCACHE)}"
TOOL_MISE_DATA="${MISE_DATA_DIR:-}"
TOOL_PYTHON="$(command -v python3 || true)"
if [[ -z "$TOOL_MISE_DATA" && "$TOOL_PYTHON" == */mise/shims/* ]]; then
  TOOL_MISE_DATA="$(cd "$(dirname "$(dirname "$TOOL_PYTHON")")" && pwd -P)"
fi
TOOL_ENV=()
if [[ -n "$TOOL_MISE_DATA" ]]; then
  TOOL_ENV+=(MISE_DATA_DIR="$TOOL_MISE_DATA")
fi
mkdir -p "$TEST_CODEX_HOME"
cleanup() { rm -rf -- "$TMP"; }
trap cleanup EXIT

# The default Codex home comes from HOME and the environment can add CODEX_HOME.
# Replace all of them so future node tests cannot touch a user's hooks.json.
with_isolated_homes() {
  env "${TOOL_ENV[@]}" HOME="$TEST_HOME" PERSONA_HOME="$TEST_HOME" CODEX_HOME="$TEST_CODEX_HOME" \
    GOMODCACHE="$MODULE_CACHE" "$@"
}

echo "[core] Web typecheck"
(
  cd "$ROOT/web"
  with_isolated_homes npm run typecheck
)

echo "[core] Go contract, hooks, compatibility, migration and recovery regressions"
(
  cd "$ROOT/server"
  with_isolated_homes go test -mod=readonly -count=1 \
    ./internal/configuration \
    ./internal/compat \
    ./internal/compatprobe \
    ./internal/node/hookreceipt \
    ./internal/operations/backup \
    ./internal/operations/recovery
)

echo "[core] Extension SDK protocol regressions"
(
  cd "$ROOT/sdk/go"
  with_isolated_homes go test -mod=readonly -count=1 ./wire ./ext
)

echo "[core] passed"
