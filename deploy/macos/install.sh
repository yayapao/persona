#!/usr/bin/env bash
set -euo pipefail
umask 077

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"

PACKAGE=""
BACKUP=""
APPS_DIR="/Applications"
APPLY=0
while (($#)); do
  case "$1" in
    --package) need_value "$1" "${2-}"; PACKAGE="$2"; shift 2 ;;
    --backup-dir) need_value "$1" "${2-}"; BACKUP="$2"; shift 2 ;;
    --applications-dir) need_value "$1" "${2-}"; APPS_DIR="$2"; shift 2 ;;
    --apply) APPLY=1; shift ;;
    -h|--help)
      printf 'usage: install.sh --package <build-output> [--backup-dir <outside-path>] [--applications-dir <dir>] [--apply]\n'
      exit 0
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

require_macos_arm64
[[ -n "$PACKAGE" ]] || die "--package is required"
require_absolute "--package" "$PACKAGE"
require_absolute "--applications-dir" "$APPS_DIR"
PACKAGE="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$PACKAGE")"
APPS_DIR="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$APPS_DIR")"

HOME_DIR="${HOME-}"
[[ -n "$HOME_DIR" ]] || die "HOME is not set"
require_absolute "HOME" "$HOME_DIR"
CODEX_HOME_DIR="${CODEX_HOME:-$HOME_DIR/.codex}"
require_absolute "CODEX_HOME" "$CODEX_HOME_DIR"
HOME_DIR="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$HOME_DIR")"
CODEX_HOME_DIR="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$CODEX_HOME_DIR")"
TARGET="$APPS_DIR/Persona.app"
PROFILE_NAME="$(electron_user_data_directory)"
PROFILE="$HOME_DIR/Library/Application Support/$PROFILE_NAME"
PREFERENCES="$HOME_DIR/Library/Preferences/com.example.persona.desktop.plist"
HOOKS="$CODEX_HOME_DIR/hooks.json"

"$TOOL_NODE" "$MACOS_DIR/manifest.mjs" verify --output "$PACKAGE" >/dev/null
"$TOOL_NODE" "$MACOS_DIR/verify.mjs" --static --app "$PACKAGE/Persona.app" >/dev/null
[[ -d "$TARGET" ]] || die "existing Persona.app was not found at $TARGET; this installer only performs replacements"
[[ "$(app_bundle_id "$TARGET")" == com.example.persona.desktop ]] \
  || die "existing app does not use bundle identifier com.example.persona.desktop"
PROFILE_METADATA="$(profile_metadata "$PROFILE")"
require_profile_directory "$PROFILE" "$PROFILE_NAME" "$PROFILE_METADATA"

if [[ -n "$BACKUP" ]]; then
  require_absolute "--backup-dir" "$BACKUP"
  BACKUP="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$BACKUP")"
  validate_backup_location "$BACKUP" "$TARGET" "$PROFILE" "$CODEX_HOME_DIR"
  if [[ -e "$BACKUP" ]]; then
    [[ -d "$BACKUP" && -z "$(ls -A "$BACKUP")" ]] || die "backup directory must not already exist or must be an empty directory"
  fi
fi

if ((APPLY)); then
  [[ -n "$BACKUP" ]] || die "--apply requires an explicit --backup-dir outside the repository and user data"
else
  printf 'mode: dry-run (no files changed)\n'
  printf 'package: %s\n' "$PACKAGE"
  printf 'target: %s\n' "$TARGET"
  printf 'backup: %s\n' "${BACKUP:-<required with --apply>}"
  printf 'profile: %s (metadata: %s; backup only; never overwritten)\n' "$PROFILE" "$PROFILE_METADATA"
  printf 'preferences: %s (backup only; never overwritten)\n' "$PREFERENCES"
  printf 'codex hooks: %s (backup only; never overwritten)\n' "$HOOKS"
  printf 'running: %s\n' "$([[ -n "$(app_pids "$TARGET")" ]] && echo yes || echo no)"
  printf 'apply: quit Persona normally, complete and verify the backup, then atomically swap the App; failures roll back automatically\n'
  printf 'not touched: ~/.persona, LaunchAgents, persona-node/persona-link services, M100\n'
  exit 0
fi

quit_app_normally "$TARGET"
require_profile_directory "$PROFILE" "$PROFILE_NAME" "$(profile_metadata "$PROFILE")"

RUN_TMP="$(mktemp -d "${TMPDIR:-/tmp}/persona-macos-install.XXXXXX")"
BACKUP_STAGE=""
INSTALL_STAGE="$APPS_DIR/.Persona.app.install.$$"
APPLIED=0
cleanup() {
  local status=$?
  trap - EXIT HUP INT TERM
  if ((APPLIED)); then
    printf 'install verification failed; restoring the prior Persona.app\n' >&2
    if "$TOOL_PYTHON" "$MACOS_DIR/atomic-swap.py" "$TARGET" "$INSTALL_STAGE"; then
      APPLIED=0
    else
      printf 'fatal: automatic rollback swap failed; retained %s for recovery\n' "$INSTALL_STAGE" >&2
      status=98
    fi
  fi
  if [[ -n "$BACKUP_STAGE" && -d "$BACKUP_STAGE" ]]; then
    rm -rf -- "$BACKUP_STAGE"
  fi
  if [[ -d "$INSTALL_STAGE" && "$INSTALL_STAGE" == "$APPS_DIR/.Persona.app.install."* ]]; then
    rm -rf -- "$INSTALL_STAGE"
  fi
  rm -rf -- "$RUN_TMP"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

"$TOOL_NODE" "$MACOS_DIR/state.mjs" capture "$RUN_TMP/live-before.json" \
  --path app="$TARGET" --path profile="$PROFILE" --path preferences="$PREFERENCES" --path codexHooks="$HOOKS"

BACKUP_PARENT="$(dirname "$BACKUP")"
mkdir -p "$BACKUP_PARENT"
BACKUP_STAGE="$BACKUP.staging.$$"
[[ ! -e "$BACKUP_STAGE" ]] || die "backup staging path already exists"
mkdir -p "$BACKUP_STAGE/app" "$BACKUP_STAGE/profile" "$BACKUP_STAGE/preferences" "$BACKUP_STAGE/hooks"
/usr/bin/ditto "$TARGET" "$BACKUP_STAGE/app/Persona.app"
/bin/cp -pRP "$PROFILE" "$BACKUP_STAGE/profile/$PROFILE_NAME"
require_profile_directory "$BACKUP_STAGE/profile/$PROFILE_NAME" "$PROFILE_NAME" \
  "$(profile_metadata "$BACKUP_STAGE/profile/$PROFILE_NAME")"
if [[ -e "$PREFERENCES" || -L "$PREFERENCES" ]]; then
  /bin/cp -pP "$PREFERENCES" "$BACKUP_STAGE/preferences/com.example.persona.desktop.plist"
fi
if [[ -e "$HOOKS" || -L "$HOOKS" ]]; then
  /bin/cp -pP "$HOOKS" "$BACKUP_STAGE/hooks/hooks.json"
fi

"$TOOL_NODE" "$MACOS_DIR/state.mjs" capture "$BACKUP_STAGE/backup.json" \
  --meta bundleId="$(app_bundle_id "$TARGET")" --meta version="$(app_version "$TARGET")" \
  --meta userDataDirectory="$PROFILE_NAME" \
  --path app="$BACKUP_STAGE/app/Persona.app" \
  --path profile="$BACKUP_STAGE/profile/$PROFILE_NAME" \
  --path preferences="$BACKUP_STAGE/preferences/com.example.persona.desktop.plist" \
  --path codexHooks="$BACKUP_STAGE/hooks/hooks.json"
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$RUN_TMP/live-before.json" \
  --path app="$BACKUP_STAGE/app/Persona.app" \
  --path profile="$BACKUP_STAGE/profile/$PROFILE_NAME" \
  --path preferences="$BACKUP_STAGE/preferences/com.example.persona.desktop.plist" \
  --path codexHooks="$BACKUP_STAGE/hooks/hooks.json"

if [[ -e "$BACKUP" ]]; then rmdir "$BACKUP"; fi
mv "$BACKUP_STAGE" "$BACKUP"
BACKUP_STAGE=""
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$RUN_TMP/live-before.json" \
  --path app="$BACKUP/app/Persona.app" \
  --path profile="$BACKUP/profile/$PROFILE_NAME" \
  --path preferences="$BACKUP/preferences/com.example.persona.desktop.plist" \
  --path codexHooks="$BACKUP/hooks/hooks.json"

[[ ! -e "$INSTALL_STAGE" ]] || die "install staging path already exists"
/usr/bin/ditto "$PACKAGE/Persona.app" "$INSTALL_STAGE"
"$TOOL_NODE" "$MACOS_DIR/verify.mjs" --static --app "$INSTALL_STAGE" >/dev/null

"$TOOL_PYTHON" "$MACOS_DIR/atomic-swap.py" "$INSTALL_STAGE" "$TARGET"
APPLIED=1

# This test-only injector is accepted only for a fully temporary fixture tree and can only turn into a rollback.
if [[ "${PERSONA_MAC_INJECT_FAILURE_AFTER_SWAP:-}" == 1 \
  && -n "${PERSONA_MAC_TEST_ROOT:-}" \
  && "$HOME_DIR" == "$PERSONA_MAC_TEST_ROOT/home" \
  && "$APPS_DIR" == "$PERSONA_MAC_TEST_ROOT/apps" ]]; then
  die "injected post-swap verification failure"
fi

"$TOOL_NODE" "$MACOS_DIR/verify.mjs" --static --app "$TARGET" --backup-dir "$BACKUP" \
  --report "$RUN_TMP/install-verification.json" >/dev/null
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$RUN_TMP/live-before.json" \
  --path profile="$PROFILE" --path preferences="$PREFERENCES" --path codexHooks="$HOOKS"

APPLIED=0
rm -rf -- "$INSTALL_STAGE"
/bin/cp -p "$RUN_TMP/install-verification.json" "$BACKUP/install-verification.json"
printf 'install complete: %s\nbackup: %s\nprofile backup: %s\nprevious app: %s\nnew app: %s\n' \
  "$TARGET" "$BACKUP" "$BACKUP/profile/$PROFILE_NAME" "$BACKUP/app/Persona.app" "$TARGET"
