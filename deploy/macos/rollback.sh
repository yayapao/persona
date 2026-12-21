#!/usr/bin/env bash
set -euo pipefail
umask 077

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"

BACKUP=""
APPS_DIR="/Applications"
APPLY=0
while (($#)); do
  case "$1" in
    --backup-dir) need_value "$1" "${2-}"; BACKUP="$2"; shift 2 ;;
    --applications-dir) need_value "$1" "${2-}"; APPS_DIR="$2"; shift 2 ;;
    --apply) APPLY=1; shift ;;
    -h|--help)
      printf 'usage: rollback.sh --backup-dir <outside-path> [--applications-dir <dir>] [--apply]\n'
      exit 0
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

require_macos_arm64
[[ -n "$BACKUP" ]] || die "--backup-dir is required"
require_absolute "--backup-dir" "$BACKUP"
require_absolute "--applications-dir" "$APPS_DIR"
BACKUP="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$BACKUP")"
APPS_DIR="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$APPS_DIR")"

HOME_DIR="${HOME-}"
[[ -n "$HOME_DIR" ]] || die "HOME is not set"
require_absolute "HOME" "$HOME_DIR"
CODEX_HOME_DIR="${CODEX_HOME:-$HOME_DIR/.codex}"
require_absolute "CODEX_HOME" "$CODEX_HOME_DIR"
HOME_DIR="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$HOME_DIR")"
CODEX_HOME_DIR="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$CODEX_HOME_DIR")"
TARGET="$APPS_DIR/Persona.app"
PROFILE="$HOME_DIR/Library/Application Support/Persona"
PREFERENCES="$HOME_DIR/Library/Preferences/com.example.persona.desktop.plist"
HOOKS="$CODEX_HOME_DIR/hooks.json"
OLD_APP="$BACKUP/app/Persona.app"

[[ -d "$BACKUP" && -d "$OLD_APP" ]] || die "backup does not contain an App bundle"
validate_backup_location "$BACKUP" "$TARGET" "$PROFILE" "$CODEX_HOME_DIR"
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$BACKUP/backup.json" \
  --path app="$OLD_APP" --path profile="$BACKUP/profile/Persona" \
  --path preferences="$BACKUP/preferences/com.example.persona.desktop.plist" \
  --path codexHooks="$BACKUP/hooks/hooks.json"

BACKUP_BUNDLE="$("$TOOL_NODE" -e 'const s=require(process.argv[1]);process.stdout.write(s.meta?.bundleId??"")' "$BACKUP/backup.json")"
[[ "$BACKUP_BUNDLE" == com.example.persona.desktop ]] || die "backup bundle identity is invalid"
[[ "$(app_bundle_id "$OLD_APP")" == com.example.persona.desktop ]] || die "backed-up app bundle identity is invalid"
"$TOOL_NODE" "$MACOS_DIR/verify.mjs" --static --app "$OLD_APP" --signing valid >/dev/null
[[ -d "$TARGET" ]] || die "current Persona.app was not found at $TARGET"
[[ "$(app_bundle_id "$TARGET")" == com.example.persona.desktop ]] \
  || die "current app does not use bundle identifier com.example.persona.desktop"

if ((!APPLY)); then
  printf 'mode: dry-run (no files changed)\n'
  printf 'backup: %s\n' "$BACKUP"
  printf 'target: %s\n' "$TARGET"
  printf 'restore: %s\n' "$OLD_APP"
  printf 'running: %s\n' "$([[ -n "$(app_pids "$TARGET")" ]] && echo yes || echo no)"
  printf 'protected data: Electron profile, Preferences and Codex hooks remain in place; rollback restores only Persona.app\n'
  printf 'apply: quit Persona normally and atomically swap the verified App; verification failures restore the current App\n'
  exit 0
fi

quit_app_normally "$TARGET"

RUN_TMP="$(mktemp -d "${TMPDIR:-/tmp}/persona-macos-rollback.XXXXXX")"
STAGE="$APPS_DIR/.Persona.app.rollback.$$"
APPLIED=0
cleanup() {
  local status=$?
  trap - EXIT HUP INT TERM
  if ((APPLIED)); then
    printf 'rollback verification failed; restoring the current Persona.app\n' >&2
    if "$TOOL_PYTHON" "$MACOS_DIR/atomic-swap.py" "$TARGET" "$STAGE"; then
      APPLIED=0
    else
      printf 'fatal: automatic rollback swap failed; retained %s for recovery\n' "$STAGE" >&2
      status=98
    fi
  fi
  if [[ -d "$STAGE" && "$STAGE" == "$APPS_DIR/.Persona.app.rollback."* ]]; then
    rm -rf -- "$STAGE"
  fi
  rm -rf -- "$RUN_TMP"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

"$TOOL_NODE" "$MACOS_DIR/state.mjs" capture "$RUN_TMP/protected-before.json" \
  --path profile="$PROFILE" --path preferences="$PREFERENCES" --path codexHooks="$HOOKS"
"$TOOL_NODE" "$MACOS_DIR/state.mjs" capture "$RUN_TMP/backup-app.json" --path app="$OLD_APP"

[[ ! -e "$STAGE" ]] || die "rollback staging path already exists"
/usr/bin/ditto "$OLD_APP" "$STAGE"
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$RUN_TMP/backup-app.json" --path app="$STAGE"
"$TOOL_NODE" "$MACOS_DIR/verify.mjs" --static --app "$STAGE" --signing valid >/dev/null

"$TOOL_PYTHON" "$MACOS_DIR/atomic-swap.py" "$STAGE" "$TARGET"
APPLIED=1

# This test-only injector uses the same fully temporary fixture guard as install.
if [[ "${PERSONA_MAC_INJECT_FAILURE_AFTER_SWAP:-}" == 1 \
  && -n "${PERSONA_MAC_TEST_ROOT:-}" \
  && "$HOME_DIR" == "$PERSONA_MAC_TEST_ROOT/home" \
  && "$APPS_DIR" == "$PERSONA_MAC_TEST_ROOT/apps" ]]; then
  die "injected post-swap verification failure"
fi

"$TOOL_NODE" "$MACOS_DIR/verify.mjs" --static --app "$TARGET" --signing valid --backup-dir "$BACKUP" \
  --report "$RUN_TMP/rollback-verification.json" >/dev/null
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$RUN_TMP/protected-before.json" \
  --path profile="$PROFILE" --path preferences="$PREFERENCES" --path codexHooks="$HOOKS"

APPLIED=0
rm -rf -- "$STAGE"
/bin/cp -p "$RUN_TMP/rollback-verification.json" "$BACKUP/rollback-verification.json"
printf 'rollback complete: %s\nrestored: %s\nprotected data: unchanged (profile, Preferences, Codex hooks)\n' \
  "$TARGET" "$OLD_APP"
