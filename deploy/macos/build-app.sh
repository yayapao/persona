#!/usr/bin/env bash
set -euo pipefail
umask 022

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"

COMMIT=""
OUTPUT="$REPO_ROOT/build/macos/private"
PREFLIGHT=0
while (($#)); do
  case "$1" in
    --commit) need_value "$1" "${2-}"; COMMIT="$2"; shift 2 ;;
    --output) need_value "$1" "${2-}"; OUTPUT="$2"; shift 2 ;;
    --preflight) PREFLIGHT=1; shift ;;
    -h|--help)
      printf 'usage: build-app.sh --commit <HEAD-sha> [--output <outside-path>] [--preflight]\n'
      exit 0
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

require_macos_arm64
[[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]] || die "--commit must be the full 40-character HEAD commit"
require_absolute "--output" "$OUTPUT"
OUTPUT="$("$TOOL_NODE" -e 'process.stdout.write(require("node:path").resolve(process.argv[1]))' "$OUTPUT")"

HEAD="$(git -C "$REPO_ROOT" rev-parse --verify HEAD)"
[[ "$HEAD" == "$COMMIT" ]] || die "HEAD $HEAD does not match requested commit $COMMIT"
git -C "$REPO_ROOT" cat-file -e "$COMMIT^{commit}" 2>/dev/null || die "requested commit is not available"
[[ -z "$(git -C "$REPO_ROOT" status --porcelain=v1 --untracked-files=all)" ]] \
  || die "working tree is dirty; commit or remove all tracked and untracked changes first"

"$TOOL_NODE" - "$REPO_ROOT" "$OUTPUT" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");
const [repo, output] = process.argv.slice(2).map(value => path.resolve(value));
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
const relative = path.relative(canonical(repo), canonical(output));
if (relative === "" || (!relative.startsWith("..") && !path.isAbsolute(relative))) {
  const first = relative.split(path.sep)[0];
  if (relative === "" || first !== "build") {
    console.error("build output inside the repository is allowed only below build/");
    process.exit(1);
  }
}
NODE

if [[ -e "$OUTPUT" ]]; then
  die "output already exists: $OUTPUT (choose a new output path for a repeatable build)"
fi

"$TOOL_NODE" - "$REPO_ROOT/desktop/electron-builder.yml" <<'NODE'
const fs = require("node:fs");
const text = fs.readFileSync(process.argv[2], "utf8");
if (!/^publish:\s*null\s*$/m.test(text) || /provider:\s*github|owner:\s*nwverse|repo:\s*persona/i.test(text)) {
  console.error("private builder configuration must have publish: null and no upstream publish source");
  process.exit(1);
}
NODE

if ((PREFLIGHT)); then
  printf 'build preflight: ok\ncommit: %s\noutput: %s\n' "$COMMIT" "$OUTPUT"
  exit 0
fi

ISOLATED_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/persona-macos-build.XXXXXX")"
cleanup() { rm -rf -- "$ISOLATED_ROOT"; }
trap cleanup EXIT
mkdir -p "$ISOLATED_ROOT/home/.codex" "$ISOLATED_ROOT/npm" "$ISOLATED_ROOT/config"
export HOME="$ISOLATED_ROOT/home"
export PERSONA_HOME="$HOME"
export CODEX_HOME="$HOME/.codex"
export XDG_CONFIG_HOME="$ISOLATED_ROOT/config"
export npm_config_cache="$ISOLATED_ROOT/npm"
export npm_config_userconfig="$ISOLATED_ROOT/npmrc"

EPOCH="$(git -C "$REPO_ROOT" show -s --format=%ct "$COMMIT")"
SOURCE_DATE="$(date -u -r "$EPOCH" '+%Y-%m-%dT%H:%M:%SZ')"
export SOURCE_DATE_EPOCH="$EPOCH"
export CSC_IDENTITY_AUTO_DISCOVERY=false

echo '[macos] source privacy scan'
"$TOOL_PYTHON" "$REPO_ROOT/scripts/privacy_check.py"

echo '[macos] install locked desktop dependencies and typecheck'
(
  cd "$REPO_ROOT/desktop"
  "$TOOL_NODE" "$TOOL_NPM_CLI" ci --no-audit --fund=false
  "$TOOL_NODE" "$TOOL_NPM_CLI" run typecheck
  "$TOOL_NODE" "$TOOL_NPM_CLI" run build
)

[[ -z "$(git -C "$REPO_ROOT" status --porcelain=v1 --untracked-files=all)" ]] \
  || die "the build changed tracked or untracked source files"

mkdir -p "$OUTPUT"
echo '[macos] package arm64 ad-hoc App'
(
  cd "$REPO_ROOT/desktop"
  ./node_modules/.bin/electron-builder --config electron-builder.yml \
    --mac dir --arm64 --publish never -c.directories.output="$OUTPUT/.builder"
)

BUILT_APP="$OUTPUT/.builder/mac-arm64/Persona.app"
[[ -d "$BUILT_APP" ]] || die "electron-builder did not produce mac-arm64/Persona.app"
/usr/bin/ditto "$BUILT_APP" "$OUTPUT/Persona.app"
VERSION="$(app_version "$OUTPUT/Persona.app")"
ARCHIVE_NAME="Persona-$VERSION-mac-arm64.zip"
(
  cd "$OUTPUT"
  /usr/bin/ditto -c -k --norsrc --keepParent Persona.app "$ARCHIVE_NAME"
)

echo '[macos] verify bundle, signature, bridge and privacy'
"$TOOL_NODE" "$MACOS_DIR/verify.mjs" --static --app "$OUTPUT/Persona.app" >/dev/null
PRIVACY_PAYLOAD="$ISOLATED_ROOT/first-party-payload"
mkdir -p "$PRIVACY_PAYLOAD"
/usr/bin/ditto "$REPO_ROOT/desktop/dist" "$PRIVACY_PAYLOAD/dist"
/bin/cp -p "$REPO_ROOT/desktop/package.json" "$PRIVACY_PAYLOAD/package.json"
"$TOOL_PYTHON" "$REPO_ROOT/scripts/release/check_bundle_privacy.py" --no-local-config "$PRIVACY_PAYLOAD"
"$TOOL_PYTHON" "$REPO_ROOT/scripts/release/check_bundle_privacy.py" --no-local-config \
  "$OUTPUT/Persona.app/Contents/Resources/app.asar.unpacked"
"$TOOL_NODE" "$MACOS_DIR/manifest.mjs" create --output "$OUTPUT" --app "$OUTPUT/Persona.app" \
  --zip "$OUTPUT/$ARCHIVE_NAME" --commit "$COMMIT" --source-date "$SOURCE_DATE"
"$TOOL_NODE" "$MACOS_DIR/manifest.mjs" verify --output "$OUTPUT"

ROUNDTRIP="$ISOLATED_ROOT/roundtrip"
mkdir -p "$ROUNDTRIP"
/usr/bin/ditto -x -k "$OUTPUT/$ARCHIVE_NAME" "$ROUNDTRIP"
"$TOOL_NODE" "$MACOS_DIR/verify.mjs" --static --app "$ROUNDTRIP/Persona.app" >/dev/null
"$TOOL_NODE" "$MACOS_DIR/state.mjs" capture "$ISOLATED_ROOT/original.json" --path app="$OUTPUT/Persona.app"
"$TOOL_NODE" "$MACOS_DIR/state.mjs" capture "$ISOLATED_ROOT/roundtrip.json" --path app="$ROUNDTRIP/Persona.app"
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$ISOLATED_ROOT/original.json" --path app="$ROUNDTRIP/Persona.app"

rm -rf -- "$OUTPUT/.builder"
[[ -z "$(git -C "$REPO_ROOT" status --porcelain=v1 --untracked-files=all)" ]] \
  || die "the completed build left repository source dirty"

printf 'build complete: %s\ncommit: %s\napp: Persona.app\narchive: %s\n' "$OUTPUT" "$COMMIT" "$ARCHIVE_NAME"
