#!/usr/bin/env bash

MACOS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$MACOS_DIR/../.." && pwd -P)"
export PATH="$PATH:/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/opt/homebrew/bin"

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

if [[ -z "${PERSONA_MAC_NODE_BIN:-}" ]]; then
  NODE_LAUNCHER="$(command -v node)" || die "node is not available"
  PERSONA_MAC_NODE_BIN="$("$NODE_LAUNCHER" -p 'process.execPath')"
fi
if [[ -z "${PERSONA_MAC_PYTHON_BIN:-}" ]]; then
  PYTHON_LAUNCHER="$(command -v python3)" || die "python3 is not available"
  PERSONA_MAC_PYTHON_BIN="$("$PYTHON_LAUNCHER" -c 'import sys; print(sys.executable)')"
fi
TOOL_NODE_BIN_DIR="$(dirname "$PERSONA_MAC_NODE_BIN")"
export PERSONA_MAC_NODE_BIN PERSONA_MAC_PYTHON_BIN
export PERSONA_MAC_NPM_CLI="${PERSONA_MAC_NPM_CLI:-$TOOL_NODE_BIN_DIR/../lib/node_modules/npm/bin/npm-cli.js}"
[[ -f "$PERSONA_MAC_NPM_CLI" ]] || die "npm-cli.js is not available beside the selected Node installation"
export PATH="$TOOL_NODE_BIN_DIR:$(dirname "$PERSONA_MAC_PYTHON_BIN"):$PATH"
TOOL_NODE="$PERSONA_MAC_NODE_BIN"
TOOL_PYTHON="$PERSONA_MAC_PYTHON_BIN"
TOOL_NPM_CLI="$PERSONA_MAC_NPM_CLI"

need_value() {
  local option="$1"
  local value="${2-}"
  [[ -n "$value" && "$value" != --* ]] || die "$option requires a value"
}

require_macos_arm64() {
  [[ "$(uname -s)" == Darwin ]] || die "this command only runs on macOS"
  [[ "$(uname -m)" == arm64 ]] || die "this private package chain requires an arm64 Mac"
}

require_absolute() {
  local name="$1"
  local value="$2"
  [[ "$value" == /* ]] || die "$name must be an absolute path"
}

electron_user_data_directory() {
  "$TOOL_NODE" "$MACOS_DIR/profile.mjs" name "$REPO_ROOT"
}

profile_metadata() {
  local profile="$1"
  "$TOOL_NODE" - "$profile" <<'NODE'
const fs = require("node:fs");
const profile = process.argv[2];
try {
  const info = fs.lstatSync(profile);
  const mode = (info.mode & 0o7777).toString(8).padStart(4, "0");
  const kind = info.isDirectory() ? "directory"
    : info.isSymbolicLink() ? "symlink"
      : info.isFile() ? "file" : "other";
  process.stdout.write(`${kind}:${mode}`);
} catch (error) {
  if (error.code === "ENOENT") process.stdout.write("missing:-");
  else {
    console.error(`Electron userData metadata could not be read: ${error.code ?? "unknown error"}`);
    process.exit(1);
  }
}
NODE
}

require_profile_directory() {
  local profile="$1"
  local expected_name="$2"
  local metadata="$3"
  [[ "$metadata" == directory:* ]] \
    || die "expected Electron userData directory '$expected_name' is $metadata at $profile; refusing to continue because the actual profile cannot be backed up or protected safely"
}

validate_backup_location() {
  local backup="$1"
  local target="$2"
  local profile="$3"
  local codex_home="$4"
  "$TOOL_NODE" - "$REPO_ROOT" "$backup" "$target" "$profile" "$codex_home" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");
const [repo, backup, target, profile, codexHome] = process.argv.slice(2).map(value => path.resolve(value));

function canonical(pathname) {
  const tail = [];
  let cursor = pathname;
  while (!fs.existsSync(cursor)) {
    tail.unshift(path.basename(cursor));
    const parent = path.dirname(cursor);
    if (parent === cursor) break;
    cursor = parent;
  }
  return path.join(fs.realpathSync.native(cursor), ...tail);
}

function inside(parent, child) {
  const relative = path.relative(parent, child);
  return relative === "" || (!relative.startsWith("..") && !path.isAbsolute(relative));
}

const realBackup = canonical(backup);
const forbidden = [
  ["repository", canonical(repo)],
  ["Persona.app", canonical(target)],
  ["Electron profile", canonical(profile)],
  ["CODEX_HOME", canonical(codexHome)],
];
for (const [label, location] of forbidden) {
  if (inside(location, realBackup)) {
    console.error(`backup directory must be outside the ${label}`);
    process.exit(1);
  }
}
NODE
}

app_bundle_id() {
  /usr/bin/plutil -extract CFBundleIdentifier raw -o - "$1/Contents/Info.plist" 2>/dev/null
}

app_version() {
  /usr/bin/plutil -extract CFBundleShortVersionString raw -o - "$1/Contents/Info.plist" 2>/dev/null
}

app_pids() {
  local executable="$1/Contents/MacOS/Persona"
  local line pid rest
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    line="${line#"${line%%[![:space:]]*}"}"
    pid="${line%%[[:space:]]*}"
    rest="${line#"$pid"}"
    rest="${rest#"${rest%%[![:space:]]*}"}"
    [[ "$rest" == "$executable" || "$rest" == "$executable "* ]] && printf '%s\n' "$pid"
  done < <(/bin/ps -axww -o pid=,comm=)
  return 0
}

quit_app_normally() {
  local target="$1"
  local pids
  pids="$(app_pids "$target")"
  [[ -n "$pids" ]] || return 0
  local escaped="${target//\\/\\\\}"
  escaped="${escaped//\"/\\\"}"
  /usr/bin/osascript -e "tell application \"$escaped\" to quit" >/dev/null
  local _
  for _ in {1..80}; do
    [[ -z "$(app_pids "$target")" ]] && return 0
    sleep 0.25
  done
  die "Persona did not exit normally; nothing was replaced"
}
