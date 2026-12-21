#!/usr/bin/env bash
set -euo pipefail
umask 077

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
if [[ "$#" -gt 0 && "${1:-}" != "--dry-run" ]]; then
  echo "this entry only accepts --dry-run; real deployment is intentionally unsupported" >&2
  exit 2
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/persona-deploy-dry-run.XXXXXX")"
TEST_HOME="$TMP/home"
TEST_CODEX_HOME="$TEST_HOME/.codex"
mkdir -p "$TEST_CODEX_HOME"
cleanup() { rm -rf -- "$TMP"; }
trap cleanup EXIT

TOOL_MISE_DATA="${MISE_DATA_DIR:-}"
TOOL_PYTHON="$(command -v python3 || true)"
if [[ -z "$TOOL_MISE_DATA" && "$TOOL_PYTHON" == */mise/shims/* ]]; then
  TOOL_MISE_DATA="$(cd "$(dirname "$(dirname "$TOOL_PYTHON")")" && pwd -P)"
fi
TOOL_ENV=()
if [[ -n "$TOOL_MISE_DATA" ]]; then
  TOOL_ENV+=(MISE_DATA_DIR="$TOOL_MISE_DATA")
fi

env "${TOOL_ENV[@]}" HOME="$TEST_HOME" PERSONA_HOME="$TEST_HOME" CODEX_HOME="$TEST_CODEX_HOME" \
  python3 -I - "$ROOT" <<'PY'
import json
import os
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
config_path = root / ".lal.json"
manifest_path = root / "build" / "lal" / "manifest.json"

if not config_path.is_file():
    raise SystemExit("missing .lal.json")
config = json.loads(config_path.read_text(encoding="utf-8"))
if config.get("releaseCommand"):
    raise SystemExit("LAL config must not define releaseCommand")
url = str(config.get("url", ""))
if not (url.startswith("http://127.0.0.1:") or url.startswith("http://localhost:")):
    raise SystemExit("LAL config URL must be loopback-only")
targets = config.get("launchTargets") or []
if not targets or any(not str(item.get("command", "")).endswith("deploy/lal/run-isolated.sh") for item in targets):
    raise SystemExit("every LAL launch target must use deploy/lal/run-isolated.sh")

if not manifest_path.is_file():
    raise SystemExit("missing isolated build manifest; run deploy/lal/build-isolated.sh first")
manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
for program in manifest.get("programs", []):
    path = manifest_path.parent / "bin" / program
    if not path.is_file():
        raise SystemExit(f"missing isolated binary: {program}")

try:
    hub_port = int(os.environ.get("PERSONA_LAL_PORT", "28660"))
    postgres_port = int(os.environ.get("PERSONA_LAL_PG_PORT", "28661"))
except ValueError as error:
    raise SystemExit(f"invalid isolated port: {error}")
if not (1024 <= hub_port <= 65535 and 1024 <= postgres_port <= 65535) or hub_port == postgres_port:
    raise SystemExit("isolated ports must be distinct values between 1024 and 65535")

plan = {
    "mode": "dry-run",
    "deploy": False,
    "official_release": False,
    "scope": "loopback-only",
    "data": {"kind": "temporary", "persistent": False},
    "build": str(manifest_path.parent),
    "url": url,
    "ports": {
        "hub": hub_port,
        "postgres": postgres_port,
    },
    "steps": [
        "deploy/lal/build-isolated.sh",
        "deploy/lal/run-isolated.sh",
        f"deploy/lal/health-check.sh http://127.0.0.1:{hub_port}",
    ],
    "safety": [
        "loopback-only listeners",
        "temporary PostgreSQL cluster",
        "temporary HOME, PERSONA_HOME and CODEX_HOME",
        "no production state or credentials",
        "no release workflow",
    ],
}
print(json.dumps(plan, indent=2, sort_keys=True))
PY
