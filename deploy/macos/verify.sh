#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"

if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then
  cat <<'EOF'
usage: verify.sh --app <Persona.app> [--static] [--hub-url <url>] [--isolated]
                 [--signing <ad-hoc|valid>] [--backup-dir <dir>] [--previous-app <Persona.app>]
                 [--report <json>]

--static limits the run to package/source checks. Full verification also probes <hub-url>/healthz.
EOF
  exit 0
fi

require_macos_arm64
exec "$TOOL_NODE" "$MACOS_DIR/verify.mjs" "$@"
