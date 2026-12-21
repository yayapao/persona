#!/usr/bin/env node
import { access, readFile, writeFile } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { BUNDLE_ID, inspectApp } from "./lib.mjs";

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

async function exists(path) {
  try {
    await access(path);
    return true;
  } catch {
    return false;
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
const profilePath = join(home, "Library", "Application Support", "Persona");
const preferencesPath = join(home, "Library", "Preferences", `${BUNDLE_ID}.plist`);
const hooksPath = join(codexHome, "hooks.json");

let profileCompatible = true;
let backupMetadata = null;
const backupDir = args.values.get("--backup-dir");
if (backupDir) {
  const snapshot = JSON.parse(await readFile(resolve(backupDir, "backup.json"), "utf8"));
  backupMetadata = snapshot.meta ?? {};
  if (backupMetadata.bundleId !== app.bundleId) profileCompatible = false;
  for (const name of ["app", "profile", "preferences", "codexHooks"]) {
    if (!(name in (snapshot.entries ?? {}))) profileCompatible = false;
  }
}
const previousApp = args.values.get("--previous-app");
if (previousApp) {
  const previous = await inspectApp(previousApp, { repoRoot, signing: "valid", requirePrivatePolicy: false });
  if (previous.bundleId !== app.bundleId) profileCompatible = false;
}
if (!profileCompatible) throw new Error("the old and new app do not preserve the bundle/profile contract");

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
    productDirectory: "Persona",
    preferencesDomain: BUNDLE_ID,
    existingProfile: await exists(profilePath),
    existingPreferences: await exists(preferencesPath),
    existingCodexHooks: await exists(hooksPath),
    backupBundleMatches: backupMetadata?.bundleId === BUNDLE_ID,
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
