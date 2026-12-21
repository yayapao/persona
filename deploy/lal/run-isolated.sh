#!/usr/bin/env bash
set -euo pipefail
umask 077

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
BIN="${PERSONA_LAL_BIN:-$ROOT/build/lal/bin/personad}"
PORT="${PERSONA_LAL_PORT:-28660}"
PGPORT="${PERSONA_LAL_PG_PORT:-28661}"

[[ -x "$BIN" ]] || { echo "isolated binary is missing; run deploy/lal/build-isolated.sh first" >&2; exit 2; }
for tool in curl initdb pg_ctl createdb psql python3; do
  command -v "$tool" >/dev/null || { echo "missing required tool: $tool" >&2; exit 2; }
done
for port in "$PORT" "$PGPORT"; do
  [[ "$port" =~ ^[0-9]+$ ]] && (( port >= 1024 && port <= 65535 )) || {
    echo "invalid isolated port: $port" >&2
    exit 2
  }
done
[[ "$PORT" != "$PGPORT" ]] || { echo "Hub and PostgreSQL ports must differ" >&2; exit 2; }

ISO_DIR="$(mktemp -d "${TMPDIR:-/tmp}/persona-lal.XXXXXX")"
HOME_DIR="$ISO_DIR/home"
CODEX_HOME_DIR="$HOME_DIR/.codex"
PGDATA="$ISO_DIR/postgres"
PGSOCK="$ISO_DIR/socket"
LOGDIR="$ISO_DIR/log"
HUB_PID=""
PG_STARTED=0

TOOL_MISE_DATA="${MISE_DATA_DIR:-}"
TOOL_PYTHON="$(command -v python3 || true)"
if [[ -z "$TOOL_MISE_DATA" && "$TOOL_PYTHON" == */mise/shims/* ]]; then
  TOOL_MISE_DATA="$(cd "$(dirname "$(dirname "$TOOL_PYTHON")")" && pwd -P)"
fi
TOOL_ENV=()
if [[ -n "$TOOL_MISE_DATA" ]]; then
  TOOL_ENV+=(MISE_DATA_DIR="$TOOL_MISE_DATA")
fi

# ensureCodexHooks can rewrite <CODEX_HOME>/hooks.json with selfProgram. Override
# every home explicitly so neither the Hub nor its children can reach real state.
isolated() {
  env "${TOOL_ENV[@]}" HOME="$HOME_DIR" PERSONA_HOME="$HOME_DIR" CODEX_HOME="$CODEX_HOME_DIR" "$@"
}

cleanup() {
  trap - EXIT INT TERM
  if [[ -n "$HUB_PID" ]] && kill -0 "$HUB_PID" 2>/dev/null; then
    kill -TERM "$HUB_PID" 2>/dev/null || true
    wait "$HUB_PID" 2>/dev/null || true
  fi
  if [[ "$PG_STARTED" -eq 1 ]]; then
    isolated pg_ctl -D "$PGDATA" -m fast -w stop >/dev/null 2>&1 || true
  fi
  if [[ "${PERSONA_LAL_KEEP_TMP:-0}" == "1" ]]; then
    echo "kept isolated data: $ISO_DIR" >&2
  else
    rm -rf -- "$ISO_DIR"
  fi
}
trap cleanup EXIT
trap 'exit 0' HUP INT TERM
mkdir -p "$HOME_DIR" "$CODEX_HOME_DIR" "$PGSOCK" "$LOGDIR"

isolated python3 -I - "$PORT" "$PGPORT" <<'PY'
import socket
import sys

for raw in sys.argv[1:]:
    port = int(raw)
    probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        probe.bind(("127.0.0.1", port))
    except OSError as error:
        raise SystemExit(f"isolated port {port} is unavailable: {error}")
    finally:
        probe.close()
PY

isolated initdb -D "$PGDATA" -U persona --auth=trust --encoding=UTF8 --no-locale >"$LOGDIR/initdb.log" 2>&1
isolated pg_ctl -D "$PGDATA" -l "$LOGDIR/postgres.log" \
  -o "-h 127.0.0.1 -p $PGPORT -k $PGSOCK -F" -w start >/dev/null
PG_STARTED=1
isolated createdb -h 127.0.0.1 -p "$PGPORT" -U persona persona

isolated python3 -I - "$HOME_DIR/hub.json" "$PORT" "$PGPORT" <<'PY'
import json
import pathlib
import secrets
import sys

path = pathlib.Path(sys.argv[1])
port = int(sys.argv[2])
pgport = int(sys.argv[3])
config = {
    "name": "persona-lal-isolated",
    "listen": f"127.0.0.1:{port}",
    "token": secrets.token_hex(24),
    "public_url": f"http://127.0.0.1:{port}",
    "database_url": f"postgres://persona@127.0.0.1:{pgport}/persona?sslmode=disable",
    "machines": [],
    "assistant": {"mode": "service"},
    "node_packages": {"url": "off"},
}
path.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
PY
chmod 600 "$HOME_DIR/hub.json"

export PERSONA_DATABASE_URL="postgres://persona@127.0.0.1:$PGPORT/persona?sslmode=disable"
export PERSONA_LISTEN="127.0.0.1:$PORT"
export PERSONA_PUBLIC_URL="http://127.0.0.1:$PORT"
export PERSONA_LOCAL_NODE=0

# Keep the background PID on the executable itself. Wrapping this through the
# isolated shell function would make HUB_PID a short-lived shell parent, so
# cleanup could signal that shell and leave the Hub listening after it returns.
env "${TOOL_ENV[@]}" HOME="$HOME_DIR" PERSONA_HOME="$HOME_DIR" CODEX_HOME="$CODEX_HOME_DIR" \
  "$BIN" hub run >"$LOGDIR/hub.log" 2>&1 &
HUB_PID=$!

base="http://127.0.0.1:$PORT"
for _ in {1..120}; do
  if ! kill -0 "$HUB_PID" 2>/dev/null; then
    echo "isolated Hub exited before becoming ready" >&2
    exit 1
  fi
  if isolated curl -q --fail --silent --max-time 1 "$base/api/v1/health" >/dev/null 2>&1 &&
     isolated curl -q --fail --silent --max-time 1 "$base/healthz" >/dev/null 2>&1; then
    echo "Persona isolated Hub ready at $base (temporary data: $ISO_DIR)" >&2
    wait "$HUB_PID"
    exit $?
  fi
  sleep 0.25
done

echo "isolated Hub did not become ready within 30 seconds" >&2
exit 1
