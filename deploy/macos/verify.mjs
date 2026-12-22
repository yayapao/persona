#!/usr/bin/env node
import { lstat, readFile, writeFile } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { BUNDLE_ID, inspectApp, run } from "./lib.mjs";

const scriptDir = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(scriptDir, "..", "..");

function parse(argv) {
  const out = { flags: new Set(), values: new Map() };
  const withValue = new Set(["--app", "--backup-dir", "--hub-url", "--report", "--signing", "--previous-app"]);
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === "--static" || arg === "--isolated") out.flags.add(arg);
    else if (withValue.has(arg)) {
      const value = argv[index + 1];
      if (!value || value.startsWith("--")) throw new Error(`${arg} needs a value`);
      out.values.set(arg, value);
      index += 1;
    } else throw new Error(`unknown argument: ${arg}`);
  }
  return out;
}

async function pathState(path) {
  try {
    const info = await lstat(path);
    return {
      kind: info.isDirectory() ? "directory"
        : info.isSymbolicLink() ? "symlink"
          : info.isFile() ? "file" : "other",
      mode: (info.mode & 0o7777).toString(8).padStart(4, "0"),
    };
  } catch (error) {
    if (error.code === "ENOENT") return { kind: "missing", mode: null };
    throw error;
  }
}

function hubBase(raw) {
  let url;
  try {
    url = new URL(raw);
  } catch {
    throw new Error("hub URL is invalid");
  }
  if (!["http:", "https:"].includes(url.protocol) || url.username || url.password || url.hash) {
    throw new Error("hub URL must be an HTTP(S) URL without credentials or a fragment");
  }
  url.pathname = `${url.pathname.replace(/\/+$/, "")}/healthz`;
  url.search = "";
  return url;
}

function isLoopback(url) {
  return ["127.0.0.1", "::1", "localhost"].includes(url.hostname);
}

const args = parse(process.argv.slice(2));
const appPath = args.values.get("--app");
if (!appPath) throw new Error("--app is required");
if (!args.flags.has("--static") && !args.values.has("--hub-url")) {
  throw new Error("pass --hub-url for full verification or --static for package-only checks");
}

const signingMode = args.values.get("--signing") ?? "ad-hoc";
const privatePackage = signingMode === "ad-hoc";
const app = await inspectApp(appPath, {
  repoRoot,
  signing: signingMode,
  requirePrivatePolicy: privatePackage,
});

const home = process.env.HOME;
if (!home || !home.startsWith("/")) throw new Error("HOME must be an absolute path");
const codexHome = process.env.CODEX_HOME ?? join(home, ".codex");
const profileDirectory = app.userDataDirectory;
const profilePath = join(home, "Library", "Application Support", profileDirectory);
const preferencesPath = join(home, "Library", "Preferences", `${BUNDLE_ID}.plist`);
const hooksPath = join(codexHome, "hooks.json");
const profileState = await pathState(profilePath);
const preferencesState = await pathState(preferencesPath);
const hooksState = await pathState(hooksPath);

const profileContractErrors = [];
let backupMetadata = null;
let backupSnapshot = null;
let backupProfileState = null;
let backupPath = null;
const backupDir = args.values.get("--backup-dir");
if (backupDir) {
  const backupRoot = resolve(backupDir);
  backupPath = join(backupRoot, "backup.json");
  backupSnapshot = JSON.parse(await readFile(backupPath, "utf8"));
  backupMetadata = backupSnapshot.meta ?? {};
  backupProfileState = await pathState(join(backupRoot, "profile", profileDirectory));
  if (backupMetadata.bundleId !== app.bundleId) profileContractErrors.push("backup bundle identifier differs");
  if (backupMetadata.userDataDirectory !== profileDirectory) {
    profileContractErrors.push(`backup Electron userData directory is not ${profileDirectory}`);
  }
  if (backupSnapshot.entries?.profile?.kind !== "directory" || backupProfileState.kind !== "directory") {
    profileContractErrors.push("backup does not contain a complete Electron userData directory");
  }
  for (const name of ["app", "profile", "preferences", "codexHooks"]) {
    if (!(name in (backupSnapshot.entries ?? {}))) profileContractErrors.push(`backup is missing ${name}`);
  }
}
const previousApp = args.values.get("--previous-app");
if (previousApp) {
  const previous = await inspectApp(previousApp, { repoRoot, signing: "valid", requirePrivatePolicy: false });
  if (previous.bundleId !== app.bundleId) profileContractErrors.push("previous app bundle identifier differs");
  if (previous.userDataDirectory !== profileDirectory) {
    profileContractErrors.push("previous app Electron userData directory differs");
  }
}
const profileCompatible = profileContractErrors.length === 0;
if (!profileCompatible) {
  throw new Error(`the old and new app do not preserve the bundle/profile contract: ${profileContractErrors.join("; ")}`);
}
if (backupPath) {
  const backupRoot = dirname(backupPath);
  run(process.execPath, [
    join(scriptDir, "state.mjs"), "compare", backupPath,
    "--path", `app=${join(backupRoot, "app", "Persona.app")}`,
    "--path", `profile=${join(backupRoot, "profile", profileDirectory)}`,
    "--path", `preferences=${join(backupRoot, "preferences", `${BUNDLE_ID}.plist`)}`,
    "--path", `codexHooks=${join(backupRoot, "hooks", "hooks.json")}`,
  ], { label: "backup state compare" });
}

let hubReachable = null;
if (args.values.has("--hub-url")) {
  const url = hubBase(args.values.get("--hub-url"));
  if (args.flags.has("--isolated") && !isLoopback(url)) throw new Error("--isolated only permits a loopback hub");
  let response;
  try {
    response = await fetch(url, { redirect: "manual", signal: AbortSignal.timeout(5000) });
  } catch {
    throw new Error("the configured hub health endpoint is unreachable");
  }
  if (!response.ok) throw new Error(`the configured hub health endpoint returned HTTP ${response.status}`);
  hubReachable = true;
}

const checks = {
  bundleId: app.bundleId === BUNDLE_ID,
  version: app.version === app.buildVersion && app.version.length > 0,
  signature: true,
  arm64: app.architecture === "arm64",
  plist: app.minimumSystemVersion === "15.0",
  desktopBridge: app.desktopBridgeVersion === 1,
  ...(privatePackage ? { updateDisabledByDefault: app.automaticUpdates === false && app.updateFeed === null } : {}),
  profileCompatibility: profileCompatible,
  hubReachable,
  ...app.capabilities,
};
for (const [name, value] of Object.entries(checks)) {
  if (value === false) throw new Error(`verification failed: ${name}`);
}

const report = {
  schema: 1,
  kind: "persona-macos-private-app-verification",
  ok: true,
  mode: args.flags.has("--static") && !args.values.has("--hub-url") ? "static" : "full",
  app: {
    bundleId: app.bundleId,
    product: app.product,
    version: app.version,
    architecture: app.architecture,
    signature: app.signature,
    notarized: app.notarized,
    desktopBridgeVersion: app.desktopBridgeVersion,
    automaticUpdates: app.automaticUpdates,
  },
  checks,
  profile: {
    userDataDirectory: profileDirectory,
    preferencesDomain: BUNDLE_ID,
    existingProfile: profileState.kind === "directory",
    profileKind: profileState.kind,
    profileMode: profileState.mode,
    existingPreferences: preferencesState.kind !== "missing",
    existingCodexHooks: hooksState.kind !== "missing",
    backupBundleMatches: backupSnapshot ? backupMetadata.bundleId === BUNDLE_ID : null,
    backupProfileComplete: backupSnapshot
      ? backupSnapshot.entries?.profile?.kind === "directory" && backupProfileState?.kind === "directory"
      : null,
    backupUserDataMatches: backupSnapshot ? backupMetadata.userDataDirectory === profileDirectory : null,
  },
  manualAcceptance: [
    "Launch Persona and confirm the Hub page appears in the main window with the existing sign-in/profile.",
    "Close the window, confirm the tray icon remains, then reopen and quit from the tray.",
    "Trigger a Hub test notification and confirm clicking it opens the expected Hub route.",
    "Open a persona://open/... link and confirm the existing window receives the route.",
    "Start a second launch and confirm no second main process/window remains.",
    "Toggle launch at login, quit, sign out/in, and confirm the preference persists without replacing it.",
  ],
};

const reportPath = args.values.get("--report");
if (reportPath) await writeFile(resolve(reportPath), `${JSON.stringify(report, null, 2)}\n`, { mode: 0o600 });
process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
