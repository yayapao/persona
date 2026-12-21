#!/usr/bin/env bash
set -euo pipefail
umask 077

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
OUT="${PERSONA_LAL_OUT:-$ROOT/build/lal}"
TMP_ROOT="${TMPDIR:-/tmp}"
TMP_ROOT="${TMP_ROOT%/}"
OUT_REAL="$(python3 - "$OUT" <<'PY'
import os
import sys

print(os.path.realpath(sys.argv[1]))
PY
)"

case "$OUT_REAL" in
  "$ROOT"/build/*|"$TMP_ROOT"/persona-lal-build.*) ;;
  *)
    echo "refusing LAL output outside build/ or a dedicated temporary directory: $OUT" >&2
    exit 2
    ;;
esac

if [[ ! -d "$ROOT/web/node_modules" ]]; then
  echo "web/node_modules is missing; install the locked Web dependencies once before using local LAL builds" >&2
  exit 2
fi

for tool in go node npm python3 rsync; do
  command -v "$tool" >/dev/null || { echo "missing required tool: $tool" >&2; exit 2; }
done

CACHE="${PERSONA_LAL_CACHE:-$OUT/cache}"
WEB_OUT="$OUT/web/dist"
WEBDIST="$ROOT/server/internal/hub/webdist"
BUILD_TAGS="$(tr -d '\r\n' < "$ROOT/server/build-tags.txt")"

if [[ -n "$(find "$WEBDIST" -mindepth 1 ! -name README.md -print -quit 2>/dev/null)" ]]; then
  echo "refusing to replace non-empty embedded Web staging directory: $WEBDIST" >&2
  exit 2
fi

export GOCACHE="${GOCACHE:-$CACHE/go-build}"
export npm_config_cache="${npm_config_cache:-$CACHE/npm}"
mkdir -p "$OUT/bin" "$OUT/share" "$WEB_OUT" "$GOCACHE" "$npm_config_cache"

cleanup_webdist() {
  if [[ -d "$WEBDIST" && ! -L "$WEBDIST" ]]; then
    find "$WEBDIST" -depth -mindepth 1 ! -name README.md -exec rm -rf {} + 2>/dev/null || true
  fi
}
trap cleanup_webdist EXIT

echo "building the embedded Web client in $WEB_OUT"
(
  cd "$ROOT/web"
  PERSONA_WEB_OUT_DIR="$WEB_OUT" npm run build
)

cleanup_webdist
rsync -a --delete --exclude README.md "$WEB_OUT/" "$WEBDIST/"
python3 "$ROOT/scripts/release/check_bundle_privacy.py" --no-local-config --whole-short "$WEBDIST"
(
  cd "$ROOT/server"
  go run -mod=readonly ./internal/webasset/precompress internal/hub/webdist
)

echo "building local-only server binaries"
(
  cd "$ROOT/server"
  CGO_ENABLED=0 go build -mod=readonly -trimpath -tags "$BUILD_TAGS" \
    -ldflags "-s -w -X main.version=lal-local -X main.channel=lal" \
    -o "$OUT/bin/" \
    ./cmd/personad ./cmd/persona-node ./cmd/persona-hub ./cmd/persona-manager
)

python3 "$ROOT/scripts/release/check_bundle_privacy.py" --no-local-config --whole-short "$OUT/bin"
cp "$ROOT/LICENSE" "$ROOT/THIRD_PARTY_NOTICES.md" "$OUT/share/"

COMMIT="$(git -C "$ROOT" rev-parse HEAD)"
if [[ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]]; then
  DIRTY=true
else
  DIRTY=false
fi

python3 - "$OUT" "$COMMIT" "$DIRTY" <<'PY'
import hashlib
import json
import pathlib
import sys
from datetime import datetime, timezone

out = pathlib.Path(sys.argv[1])
commit = sys.argv[2]
dirty = sys.argv[3] == "true"

def digest(path: pathlib.Path) -> str:
    value = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(chunk)
    return value.hexdigest()

files = {}
for path in sorted(out.rglob("*")):
    if not path.is_file() or path == out / "manifest.json" or "cache" in path.parts:
        continue
    files[str(path.relative_to(out))] = digest(path)

manifest = {
    "schema": 1,
    "kind": "persona-local-isolated",
    "created_at": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
    "source_commit": commit,
    "source_dirty": dirty,
    "programs": ["personad", "persona-node", "persona-hub", "persona-manager"],
    "embedded_web": True,
    "entry": "deploy/lal/run-isolated.sh",
    "deploy_mode": "dry-run-only",
    "files": files,
}
(out / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
PY

echo "local isolated build ready: $OUT"
