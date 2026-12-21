#!/usr/bin/env bash
set -euo pipefail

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
    echo "refusing to clean outside build/ or a dedicated temporary directory: $OUT" >&2
    exit 2
    ;;
esac
if [[ -L "$OUT" ]]; then
  echo "refusing to clean through a symlink: $OUT" >&2
  exit 2
fi

rm -rf -- "$OUT"
echo "removed local isolated build: $OUT"
