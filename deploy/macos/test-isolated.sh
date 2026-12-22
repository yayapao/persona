#!/usr/bin/env bash
set -euo pipefail
umask 077

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"

require_macos_arm64
if [[ -n "$(git -C "$REPO_ROOT" status --porcelain=v1 --untracked-files=all)" ]]; then
  die "macOS chain acceptance requires a clean committed tree"
fi

TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/persona-macos-chain.XXXXXX")"
TEST_ROOT="$(cd "$TEST_ROOT" && pwd -P)"
export HOME="$TEST_ROOT/home"
export PERSONA_HOME="$HOME"
export CODEX_HOME="$HOME/.codex"
export PERSONA_MAC_TEST_ROOT="$TEST_ROOT"
mkdir -p "$HOME" "$CODEX_HOME" "$TEST_ROOT/apps" "$TEST_ROOT/tmp"
export TMPDIR="$TEST_ROOT/tmp"

HUB_PID=""
cleanup() {
  if [[ -n "$HUB_PID" ]] && kill -0 "$HUB_PID" 2>/dev/null; then
    kill "$HUB_PID" 2>/dev/null || true
    wait "$HUB_PID" 2>/dev/null || true
  fi
  rm -rf -- "$TEST_ROOT"
}
trap cleanup EXIT

HEAD="$(git -C "$REPO_ROOT" rev-parse HEAD)"

echo '[macos-test] build commit guards'
bash "$MACOS_DIR/build-app.sh" --preflight --commit "$HEAD" --output "$TEST_ROOT/package" >/dev/null
if bash "$MACOS_DIR/build-app.sh" --preflight --commit 0000000000000000000000000000000000000000 \
  --output "$TEST_ROOT/wrong-commit" >/dev/null 2>&1; then
  die "build accepted the wrong commit"
fi
git clone --quiet --no-hardlinks "$REPO_ROOT" "$TEST_ROOT/dirty-repo"
touch "$TEST_ROOT/dirty-repo/uncommitted-file"
DIRTY_HEAD="$(git -C "$TEST_ROOT/dirty-repo" rev-parse HEAD)"
if bash "$TEST_ROOT/dirty-repo/deploy/macos/build-app.sh" --preflight --commit "$DIRTY_HEAD" \
  --output "$TEST_ROOT/dirty-output" >/dev/null 2>&1; then
  die "build accepted a dirty working tree"
fi
if bash "$MACOS_DIR/build-app.sh" --preflight --commit "$HEAD" \
  --output "$REPO_ROOT/desktop/forbidden-output" >/dev/null 2>&1; then
  die "build accepted output inside the repository outside build/"
fi

echo '[macos-test] source surface audit'
"$TOOL_NODE" - "$REPO_ROOT" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");
const root = process.argv[2];
const tracked = spawnSync("git", ["-C", root, "ls-files", "desktop"], { encoding: "utf8", check: true }).stdout;
for (const forbidden of ["desktop/test/", "desktop/update-test/", "desktop/dist-test/"]) {
  if (tracked.includes(forbidden)) throw new Error(`removed desktop test surface returned: ${forbidden}`);
}
const scripts = fs.readdirSync(path.join(root, "desktop", "scripts")).sort();
if (JSON.stringify(scripts) !== JSON.stringify(["clean.mjs", "copy-assets.mjs", "macos-after-pack.cjs"])) {
  throw new Error("desktop contains non-runtime scripts");
}
const builder = fs.readFileSync(path.join(root, "desktop", "electron-builder.yml"), "utf8");
if (!/^publish:\s*null\s*$/m.test(builder) || /provider:\s*github|owner:\s*nwverse|repo:\s*persona/i.test(builder)) {
  throw new Error("private builder still references an upstream feed");
}
const updater = fs.readFileSync(path.join(root, "desktop", "src", "updater.ts"), "utf8");
if (!/PERSONA_DESKTOP_ENABLE_UPDATE\s*!==\s*"1"/.test(updater)) throw new Error("automatic updates are not opt-in");
NODE

echo '[macos-test] real arm64 package build, privacy scan, manifest and ZIP round-trip'
PACKAGE="$TEST_ROOT/package"
bash "$MACOS_DIR/build-app.sh" --commit "$HEAD" --output "$PACKAGE" >/dev/null
for required in Persona.app manifest.json SHA256SUMS Persona.app.sha256; do
  [[ -e "$PACKAGE/$required" ]] || die "build output is missing $required"
done
"$TOOL_NODE" - "$PACKAGE/manifest.json" <<'NODE'
const fs = require("node:fs");
const manifest = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
if (manifest.userDataDirectory !== "persona-desktop") {
  throw new Error("build manifest did not record the Electron userData directory contract");
}
NODE
ZIP="$(find "$PACKAGE" -maxdepth 1 -type f -name 'Persona-*-mac-arm64.zip' -print -quit)"
[[ -f "$ZIP" ]] || die "build output is missing the arm64 ZIP"

echo '[macos-test] manifest tamper detection'
/bin/cp -p "$PACKAGE/SHA256SUMS" "$TEST_ROOT/SHA256SUMS.original"
printf '0000000000000000000000000000000000000000000000000000000000000000  Persona.app\n' > "$PACKAGE/SHA256SUMS"
if "$TOOL_NODE" "$MACOS_DIR/manifest.mjs" verify --output "$PACKAGE" >/dev/null 2>&1; then
  die "manifest verification accepted a modified SHA256SUMS"
fi
/bin/cp -p "$TEST_ROOT/SHA256SUMS.original" "$PACKAGE/SHA256SUMS"
"$TOOL_NODE" "$MACOS_DIR/manifest.mjs" verify --output "$PACKAGE" >/dev/null

echo '[macos-test] Hub reachability and package verification'
PORT_FILE="$TEST_ROOT/hub-port"
"$TOOL_NODE" -e '
const http=require("node:http"),fs=require("node:fs");
const server=http.createServer((req,res)=>{
  if(req.url==="/healthz"){res.writeHead(200,{"content-type":"application/json"});res.end("{\"ok\":true}")}
  else {res.writeHead(404);res.end("not found")}
});
server.listen(0,"127.0.0.1",()=>fs.writeFileSync(process.argv[1],String(server.address().port)));
process.on("SIGTERM",()=>server.close(()=>process.exit(0)));
' "$PORT_FILE" &
HUB_PID=$!
for _ in {1..80}; do [[ -s "$PORT_FILE" ]] && break; sleep 0.05; done
[[ -s "$PORT_FILE" ]] || die "isolated Hub did not start"
HUB_PORT="$(<"$PORT_FILE")"
bash "$MACOS_DIR/verify.sh" --app "$PACKAGE/Persona.app" \
  --hub-url "http://127.0.0.1:$HUB_PORT" --isolated --report "$TEST_ROOT/verification.json" >/dev/null
"$TOOL_NODE" - "$TEST_ROOT/verification.json" <<'NODE'
const fs = require("node:fs");
const report = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
for (const name of ["bundleId", "version", "signature", "arm64", "desktopBridge", "profileCompatibility",
  "hubReachable", "windowBridge", "singleInstance", "notifications", "tray", "deepLink", "launchAtLogin",
  "updateDisabledByDefault", "sourceBundleIdMatches", "sourceVersionMatches"]) {
  if (report.checks[name] !== true) throw new Error(`verification check missing: ${name}`);
}
if (report.profile.userDataDirectory !== "persona-desktop") throw new Error("verification did not use persona-desktop");
if (report.profile.existingProfile !== false || report.profile.profileKind !== "missing") {
  throw new Error("verification did not report the missing expected profile explicitly");
}
if (report.manualAcceptance.length !== 6) throw new Error("manual acceptance checklist is incomplete");
NODE

echo '[macos-test] atomic swap primitive'
mkdir -p "$TEST_ROOT/swap-a" "$TEST_ROOT/swap-b"
printf 'A\n' > "$TEST_ROOT/swap-a/value"
printf 'B\n' > "$TEST_ROOT/swap-b/value"
"$TOOL_PYTHON" "$MACOS_DIR/atomic-swap.py" "$TEST_ROOT/swap-a" "$TEST_ROOT/swap-b"
[[ "$(<"$TEST_ROOT/swap-a/value")" == B && "$(<"$TEST_ROOT/swap-b/value")" == A ]]

echo '[macos-test] install fixtures'
OLD_APP="$TEST_ROOT/apps/Persona.app"
/usr/bin/ditto "$PACKAGE/Persona.app" "$OLD_APP"
printf 'legacy app fixture\n' > "$OLD_APP/Contents/Resources/legacy-fixture.txt"
/usr/bin/codesign --force --deep --sign - "$OLD_APP" >/dev/null 2>&1
PROFILE_NAME="$("$TOOL_NODE" "$MACOS_DIR/profile.mjs" name "$REPO_ROOT")"
[[ "$PROFILE_NAME" == persona-desktop ]] || die "desktop package no longer maps to persona-desktop"
PROFILE="$HOME/Library/Application Support/$PROFILE_NAME"
WRONG_PROFILE="$HOME/Library/Application Support/Persona"
PREFERENCES="$HOME/Library/Preferences/com.example.persona.desktop.plist"
HOOKS="$CODEX_HOME/hooks.json"
mkdir -p "$(dirname "$PROFILE")" "$WRONG_PROFILE" "$(dirname "$PREFERENCES")" "$(dirname "$HOOKS")"
printf 'wrong Persona directory must not be used\n' > "$WRONG_PROFILE/wrong-profile.txt"
printf 'synthetic preferences\n' > "$PREFERENCES"
printf '{"synthetic":"hooks"}\n' > "$HOOKS"

if bash "$MACOS_DIR/install.sh" --package "$PACKAGE" --backup-dir "$TEST_ROOT/missing-profile-backup" \
  --applications-dir "$TEST_ROOT/apps" >"$TEST_ROOT/missing-profile-dry-run.txt" \
  2>"$TEST_ROOT/missing-profile-dry-run.err"; then
  die "install dry-run accepted a missing persona-desktop profile"
fi
grep -Fq "expected Electron userData directory '$PROFILE_NAME'" "$TEST_ROOT/missing-profile-dry-run.err"
if bash "$MACOS_DIR/install.sh" --package "$PACKAGE" --backup-dir "$TEST_ROOT/missing-profile-backup" \
  --applications-dir "$TEST_ROOT/apps" --apply >/dev/null 2>&1; then
  die "install apply accepted a missing persona-desktop profile"
fi
[[ ! -e "$PROFILE" && ! -e "$TEST_ROOT/missing-profile-backup" ]]
[[ -f "$WRONG_PROFILE/wrong-profile.txt" && -f "$OLD_APP/Contents/Resources/legacy-fixture.txt" ]]

mkdir -p "$PROFILE/nested"
printf 'synthetic existing profile\n' > "$PROFILE/profile.txt"
printf 'synthetic nested profile data\n' > "$PROFILE/nested/state.json"

bash "$MACOS_DIR/install.sh" --package "$PACKAGE" --backup-dir "$TEST_ROOT/dry-backup" \
  --applications-dir "$TEST_ROOT/apps" > "$TEST_ROOT/install-dry-run.txt"
[[ "$(<"$TEST_ROOT/install-dry-run.txt")" == *"mode: dry-run"* ]]
[[ "$(<"$TEST_ROOT/install-dry-run.txt")" == *"profile: $PROFILE (metadata: directory:"* ]]
[[ "$(<"$TEST_ROOT/install-dry-run.txt")" != *"profile: $WRONG_PROFILE"* ]]
[[ ! -e "$TEST_ROOT/dry-backup" && -f "$OLD_APP/Contents/Resources/legacy-fixture.txt" ]]
bash "$MACOS_DIR/verify.sh" --static --app "$PACKAGE/Persona.app" \
  --report "$TEST_ROOT/profile-verification.json" >/dev/null
"$TOOL_NODE" - "$TEST_ROOT/profile-verification.json" <<'NODE'
const fs = require("node:fs");
const report = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
if (report.profile.userDataDirectory !== "persona-desktop"
  || report.profile.existingProfile !== true
  || report.profile.profileKind !== "directory"
  || report.profile.profileMode !== "0700") {
  throw new Error("verification did not inspect the persona-desktop directory metadata");
}
NODE
if bash "$MACOS_DIR/install.sh" --package "$PACKAGE" --applications-dir "$TEST_ROOT/apps" \
  --apply >/dev/null 2>&1; then
  die "install applied without an explicit backup directory"
fi
if bash "$MACOS_DIR/install.sh" --package "$PACKAGE" --applications-dir "$TEST_ROOT/apps" \
  --backup-dir "$PROFILE/forbidden-backup" >/dev/null 2>&1; then
  die "install accepted a backup inside the Electron profile"
fi
[[ ! -e "$PROFILE/forbidden-backup" && -f "$OLD_APP/Contents/Resources/legacy-fixture.txt" ]]

echo '[macos-test] failed install automatically rolls back'
if PERSONA_MAC_INJECT_FAILURE_AFTER_SWAP=1 bash "$MACOS_DIR/install.sh" --package "$PACKAGE" \
  --backup-dir "$TEST_ROOT/failure-backup" --applications-dir "$TEST_ROOT/apps" --apply >/dev/null 2>&1; then
  die "injected post-swap failure did not fail"
fi
[[ -f "$OLD_APP/Contents/Resources/legacy-fixture.txt" ]]
[[ -f "$TEST_ROOT/failure-backup/app/Persona.app/Contents/Resources/legacy-fixture.txt" ]]
[[ -f "$TEST_ROOT/failure-backup/profile/$PROFILE_NAME/profile.txt" ]]
[[ -f "$TEST_ROOT/failure-backup/profile/$PROFILE_NAME/nested/state.json" ]]
[[ ! -e "$TEST_ROOT/failure-backup/profile/Persona" ]]
[[ ! -e "$TEST_ROOT/failure-backup/profile/$PROFILE_NAME/wrong-profile.txt" ]]
[[ -z "$(find "$TEST_ROOT/apps" -maxdepth 1 -name '.Persona.app.install.*' -print -quit)" ]]

echo '[macos-test] apply install, backup completeness and data preservation'
"$TOOL_NODE" "$MACOS_DIR/state.mjs" capture "$TEST_ROOT/protected-before-install.json" \
  --path profile="$PROFILE" --path preferences="$PREFERENCES" --path codexHooks="$HOOKS"
BACKUP="$TEST_ROOT/backup"
bash "$MACOS_DIR/install.sh" --package "$PACKAGE" --backup-dir "$BACKUP" \
  --applications-dir "$TEST_ROOT/apps" --apply >/dev/null
[[ ! -e "$OLD_APP/Contents/Resources/legacy-fixture.txt" ]]
[[ -f "$BACKUP/app/Persona.app/Contents/Resources/legacy-fixture.txt" ]]
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$TEST_ROOT/protected-before-install.json" \
  --path profile="$PROFILE" --path preferences="$PREFERENCES" --path codexHooks="$HOOKS"
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$BACKUP/backup.json" \
  --path app="$BACKUP/app/Persona.app" --path profile="$BACKUP/profile/$PROFILE_NAME" \
  --path preferences="$BACKUP/preferences/com.example.persona.desktop.plist" \
  --path codexHooks="$BACKUP/hooks/hooks.json"
[[ -f "$BACKUP/profile/$PROFILE_NAME/profile.txt" ]]
[[ -f "$BACKUP/profile/$PROFILE_NAME/nested/state.json" ]]
[[ ! -e "$BACKUP/profile/Persona" && ! -e "$BACKUP/profile/$PROFILE_NAME/wrong-profile.txt" ]]
[[ -f "$WRONG_PROFILE/wrong-profile.txt" ]]
"$TOOL_NODE" - "$BACKUP/backup.json" "$BACKUP/install-verification.json" <<'NODE'
const fs = require("node:fs");
const snapshot = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const report = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
if (snapshot.meta?.userDataDirectory !== "persona-desktop" || snapshot.entries?.profile?.kind !== "directory") {
  throw new Error("backup metadata does not identify the complete persona-desktop profile");
}
if (report.profile?.backupProfileComplete !== true
  || report.profile?.backupUserDataMatches !== true
  || report.profile?.backupBundleMatches !== true) {
  throw new Error("install verification did not validate the persona-desktop backup contract");
}
NODE

echo '[macos-test] rollback restores the old App without losing post-switch data'
printf 'created after switch\n' > "$PROFILE/new-after-switch.txt"
printf '\nnew preference\n' >> "$PREFERENCES"
printf '\n' >> "$HOOKS"
"$TOOL_NODE" "$MACOS_DIR/state.mjs" capture "$TEST_ROOT/protected-after-switch.json" \
  --path profile="$PROFILE" --path preferences="$PREFERENCES" --path codexHooks="$HOOKS"
bash "$MACOS_DIR/rollback.sh" --backup-dir "$BACKUP" --applications-dir "$TEST_ROOT/apps" \
  > "$TEST_ROOT/rollback-dry-run.txt"
[[ "$(<"$TEST_ROOT/rollback-dry-run.txt")" == *"restores only Persona.app"* ]]
[[ "$(<"$TEST_ROOT/rollback-dry-run.txt")" == *"profile: $PROFILE (metadata: directory:"* ]]
[[ "$(<"$TEST_ROOT/rollback-dry-run.txt")" != *"profile: $WRONG_PROFILE"* ]]
[[ ! -e "$OLD_APP/Contents/Resources/legacy-fixture.txt" ]]
mv "$PROFILE" "$TEST_ROOT/profile-temporarily-away"
if bash "$MACOS_DIR/rollback.sh" --backup-dir "$BACKUP" --applications-dir "$TEST_ROOT/apps" \
  >/dev/null 2>"$TEST_ROOT/missing-profile-rollback.err"; then
  die "rollback accepted a missing persona-desktop profile"
fi
grep -Fq "expected Electron userData directory '$PROFILE_NAME'" "$TEST_ROOT/missing-profile-rollback.err"
mv "$TEST_ROOT/profile-temporarily-away" "$PROFILE"
[[ -f "$PROFILE/new-after-switch.txt" ]]
if PERSONA_MAC_INJECT_FAILURE_AFTER_SWAP=1 bash "$MACOS_DIR/rollback.sh" \
  --backup-dir "$BACKUP" --applications-dir "$TEST_ROOT/apps" --apply >/dev/null 2>&1; then
  die "injected post-swap rollback failure did not fail"
fi
[[ ! -e "$OLD_APP/Contents/Resources/legacy-fixture.txt" ]]
[[ -f "$BACKUP/app/Persona.app/Contents/Resources/legacy-fixture.txt" ]]
[[ -z "$(find "$TEST_ROOT/apps" -maxdepth 1 -name '.Persona.app.rollback.*' -print -quit)" ]]
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$TEST_ROOT/protected-after-switch.json" \
  --path profile="$PROFILE" --path preferences="$PREFERENCES" --path codexHooks="$HOOKS"
bash "$MACOS_DIR/rollback.sh" --backup-dir "$BACKUP" --applications-dir "$TEST_ROOT/apps" --apply >/dev/null
[[ -f "$OLD_APP/Contents/Resources/legacy-fixture.txt" ]]
"$TOOL_NODE" "$MACOS_DIR/state.mjs" compare "$TEST_ROOT/protected-after-switch.json" \
  --path profile="$PROFILE" --path preferences="$PREFERENCES" --path codexHooks="$HOOKS"
[[ -f "$PROFILE/new-after-switch.txt" && ! -e "$PROFILE/wrong-profile.txt" ]]
[[ -f "$WRONG_PROFILE/wrong-profile.txt" ]]
[[ -f "$BACKUP/install-verification.json" && -f "$BACKUP/rollback-verification.json" ]]

mv "$BACKUP/profile/$PROFILE_NAME" "$BACKUP/profile/Persona"
if bash "$MACOS_DIR/verify.sh" --static --app "$PACKAGE/Persona.app" --backup-dir "$BACKUP" \
  >/dev/null 2>&1; then
  die "verification accepted a backup using the wrong Persona profile directory"
fi
if bash "$MACOS_DIR/rollback.sh" --backup-dir "$BACKUP" --applications-dir "$TEST_ROOT/apps" \
  >/dev/null 2>&1; then
  die "rollback accepted a backup using the wrong Persona profile directory"
fi
mv "$BACKUP/profile/Persona" "$BACKUP/profile/$PROFILE_NAME"

echo '[macos-test] passed'
