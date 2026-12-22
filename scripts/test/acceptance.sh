#!/usr/bin/env bash
set -euo pipefail
umask 077

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/persona-acceptance.XXXXXX")"
TEST_HOME="$TMP/home"
TEST_CODEX_HOME="$TEST_HOME/.codex"
PORT="${PERSONA_ACCEPTANCE_PORT:-28680}"
PGPORT="${PERSONA_ACCEPTANCE_PG_PORT:-28681}"
RUN_PID=""
CACHE="$ROOT/build/lal/test-cache"
export GOCACHE="${GOCACHE:-$CACHE/go-build}"
export npm_config_cache="${npm_config_cache:-$CACHE/npm}"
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

# ensureCodexHooks rewrites <CODEX_HOME>/hooks.json with selfProgram. Always
# replace HOME, PERSONA_HOME and CODEX_HOME, even when the caller exported them.
with_isolated_homes() {
  env "${TOOL_ENV[@]}" HOME="$TEST_HOME" PERSONA_HOME="$TEST_HOME" CODEX_HOME="$TEST_CODEX_HOME" \
    GOMODCACHE="$MODULE_CACHE" "$@"
}

stop_run() {
  if [[ -n "$RUN_PID" ]] && kill -0 "$RUN_PID" 2>/dev/null; then
    kill -TERM "$RUN_PID" 2>/dev/null || true
    wait "$RUN_PID" 2>/dev/null || true
  fi
  RUN_PID=""
}
cleanup() {
  trap - EXIT INT TERM
  stop_run
  rm -rf -- "$TMP"
}
trap cleanup EXIT
trap 'exit 0' INT TERM

step() { printf '[%s/5] %s\n' "$1" "$2"; }

step 1 "clean build, isolated start, embedded Web and health"
with_isolated_homes bash "$ROOT/deploy/lal/clean-isolated.sh" >/dev/null
with_isolated_homes bash "$ROOT/deploy/lal/build-isolated.sh"
for program in personad persona-node persona-hub persona-manager; do
  [[ -x "$ROOT/build/lal/bin/$program" ]]
done
with_isolated_homes python3 -I - "$ROOT/build/lal/manifest.json" <<'PY'
import json
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
data = json.loads(path.read_text(encoding="utf-8"))
assert data["kind"] == "persona-local-isolated"
assert data.get("deployed") is not True
assert data["deploy_mode"] == "dry-run-only"
assert data["programs"] == ["personad", "persona-node", "persona-hub", "persona-manager"]
assert data["files"]["bin/personad"]
PY

# Launch run-isolated as the background PID itself (rather than through the
# shell-function wrapper) so stop_run's TERM reaches its EXIT cleanup and the
# temporary PostgreSQL process cannot outlive the acceptance run.
env "${TOOL_ENV[@]}" HOME="$TEST_HOME" PERSONA_HOME="$TEST_HOME" CODEX_HOME="$TEST_CODEX_HOME" \
  GOMODCACHE="$MODULE_CACHE" PERSONA_LAL_PORT="$PORT" PERSONA_LAL_PG_PORT="$PGPORT" \
  bash "$ROOT/deploy/lal/run-isolated.sh" >"$TMP/run.log" 2>&1 &
RUN_PID=$!
BASE="http://127.0.0.1:$PORT"
for _ in {1..160}; do
  if ! kill -0 "$RUN_PID" 2>/dev/null; then
    echo "isolated Hub exited before acceptance readiness" >&2
    exit 1
  fi
  if with_isolated_homes curl -q --fail --silent --max-time 1 "$BASE/healthz" >/dev/null 2>&1; then
    break
  fi
  sleep 0.25
done
with_isolated_homes curl -q --fail --silent --max-time 5 "$BASE/healthz" >/dev/null
with_isolated_homes curl -q --fail --silent --max-time 5 "$BASE/" >"$TMP/index.html"
grep -Eiq '<!doctype html|<html' "$TMP/index.html"
if [[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]]; then
  bash "$ROOT/deploy/macos/test-isolated.sh"
fi

step 2 "isolated Codex hook boundary and core task execution"
with_isolated_homes python3 -I "$ROOT/scripts/test/lark-node-stdio.py" "$ROOT/build/lal/bin/persona-node" \
  "$ROOT/server/internal/modules/lark/connector/larkcli/testdata/lark-cli-node.sh"
hook_output="$(
  printf '%s' '{"session_id":"11111111-1111-4111-8111-111111111111","hook_event_name":"PostToolUse","tool_name":"Bash","tool_use_id":"synthetic","cwd":"/tmp"}' |
    with_isolated_homes "$ROOT/build/lal/bin/persona-node" codex-hook
)"
[[ -z "$hook_output" ]]
printf '# Synthetic acceptance task\n\n- [x] isolated execution\n' >"$TMP/task.md"
with_isolated_homes \
  "$ROOT/build/lal/bin/personad" office docx "$TMP/task.md" -o "$TMP/task.docx" --title "Persona acceptance" >/dev/null
[[ -s "$TMP/task.docx" ]]
with_isolated_homes \
  "$ROOT/build/lal/bin/personad" office check "$TMP/task.docx" >/dev/null

step 3 "fresh schema migration and backup/recovery regression"
migrations="$(with_isolated_homes psql -X -h 127.0.0.1 -p "$PGPORT" -U persona -d persona -Atqc 'SELECT count(*) FROM schema_migrations')"
tables="$(with_isolated_homes psql -X -h 127.0.0.1 -p "$PGPORT" -U persona -d persona -Atqc "SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public'")"
[[ "$migrations" =~ ^[0-9]+$ ]] && (( migrations > 0 ))
[[ "$tables" =~ ^[0-9]+$ ]] && (( tables > 0 ))
(
  cd "$ROOT/server"
  with_isolated_homes go test -mod=readonly -count=1 ./internal/operations/backup ./internal/operations/recovery
)

step 4 "official App compatibility and protocol contract"
with_isolated_homes curl -q --fail --silent --max-time 5 "$BASE/api/v1/health" >"$TMP/health.json"
with_isolated_homes python3 -I - "$TMP/health.json" <<'PY'
import json
import pathlib
import sys

health = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
assert health.get("ok") is True, health
assert isinstance(health.get("protocol"), int), health
PY
(
  cd "$ROOT/server"
  with_isolated_homes go test -mod=readonly -count=1 ./internal/compat ./internal/compatprobe
)

step 5 "LAL isolation, health checks and deploy dry-run"
with_isolated_homes bash "$ROOT/deploy/lal/health-check.sh" "$BASE" >/dev/null
with_isolated_homes env PERSONA_LAL_PORT="$PORT" PERSONA_LAL_PG_PORT="$PGPORT" \
  bash "$ROOT/deploy/lal/deploy-dry-run.sh" --dry-run >"$TMP/deploy-plan.json"
with_isolated_homes python3 -I - "$TMP/deploy-plan.json" "$PORT" "$PGPORT" <<'PY'
import json
import pathlib
import sys

plan = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
assert plan["mode"] == "dry-run"
assert plan["deploy"] is False
assert plan["official_release"] is False
assert plan["scope"] == "loopback-only"
assert plan["data"] == {"kind": "temporary", "persistent": False}
assert "temporary HOME, PERSONA_HOME and CODEX_HOME" in plan["safety"]
assert plan["ports"] == {"hub": int(sys.argv[2]), "postgres": int(sys.argv[3])}
PY

stop_run
with_isolated_homes python3 -I - "$PORT" "$PGPORT" <<'PY'
import socket
import sys

for raw in sys.argv[1:]:
    probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        probe.bind(("127.0.0.1", int(raw)))
    except OSError as error:
        raise SystemExit(f"isolated port {raw} was not released: {error}")
    finally:
        probe.close()
PY

echo "[acceptance] all 5 checks passed"
