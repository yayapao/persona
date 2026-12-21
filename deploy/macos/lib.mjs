import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";
import { lstat, readFile, readdir, readlink } from "node:fs/promises";
import { createRequire } from "node:module";
import { basename, join, posix, resolve } from "node:path";
import { spawnSync } from "node:child_process";

export const BUNDLE_ID = "com.example.persona.desktop";
export const PRODUCT_NAME = "Persona";
export const BRIDGE_VERSION = 1;

export function electronUserDataDirectory(packageJson) {
  const name = packageJson?.productName ?? packageJson?.name;
  if (typeof name !== "string" || !name || name === "." || name === ".." || /[/\\\0]/.test(name)) {
    fail("desktop package does not define a safe Electron application name");
  }
  return name;
}

export async function sourceElectronUserDataDirectory(repoRoot) {
  const packagePath = join(resolve(repoRoot), "desktop", "package.json");
  let packageJson;
  try {
    packageJson = JSON.parse(await readFile(packagePath, "utf8"));
  } catch {
    fail("desktop/package.json is unavailable or invalid");
  }
  return electronUserDataDirectory(packageJson);
}

export function fail(message) {
  throw new Error(message);
}

export function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    encoding: options.encoding ?? "utf8",
    maxBuffer: options.maxBuffer ?? 64 * 1024 * 1024,
    stdio: options.inherit ? "inherit" : "pipe",
  });
  if (result.error) fail(`${options.label ?? command} could not run: ${result.error.message}`);
  if (!options.allowFailure && result.status !== 0) {
    const detail = (result.stderr || result.stdout || "").trim().split("\n").slice(-4).join(" ");
    fail(`${options.label ?? command} failed${detail ? `: ${detail}` : ""}`);
  }
  return result;
}

export async function fileDigest(path) {
  const hash = createHash("sha256");
  await new Promise((resolvePromise, reject) => {
    const input = createReadStream(path);
    input.on("error", reject);
    input.on("data", chunk => hash.update(chunk));
    input.on("end", resolvePromise);
  });
  return hash.digest("hex");
}

export async function treeDigest(root) {
  const hash = createHash("sha256");
  const visit = async (absolute, relative) => {
    const info = await lstat(absolute);
    const mode = (info.mode & 0o7777).toString(8).padStart(4, "0");
    if (info.isSymbolicLink()) {
      hash.update(`L\0${relative}\0${mode}\0${await readlink(absolute)}\0`);
      return;
    }
    if (info.isDirectory()) {
      hash.update(`D\0${relative}\0${mode}\0`);
      const names = (await readdir(absolute)).sort();
      for (const name of names) await visit(join(absolute, name), relative ? `${relative}/${name}` : name);
      return;
    }
    if (!info.isFile()) fail(`Unsupported file type in digest tree: ${relative}`);
    hash.update(`F\0${relative}\0${mode}\0`);
    await new Promise((resolvePromise, reject) => {
      const input = createReadStream(absolute);
      input.on("error", reject);
      input.on("data", chunk => hash.update(chunk));
      input.on("end", resolvePromise);
    });
    hash.update("\0");
  };
  await visit(root, "");
  return hash.digest("hex");
}

export function plistJson(path) {
  const result = run("/usr/bin/plutil", ["-convert", "json", "-o", "-", path], { label: "plutil" });
  try {
    return JSON.parse(result.stdout);
  } catch {
    fail(`plutil returned invalid JSON for ${basename(path)}`);
  }
}

function asarReader(repoRoot) {
  const require = createRequire(join(resolve(repoRoot), "desktop", "package.json"));
  try {
    return require("@electron/asar");
  } catch {
    fail("desktop dependencies are missing; install them with npm ci in desktop/");
  }
}

function asarText(asar, archive, entry) {
  try {
    return asar.extractFile(archive, entry).toString("utf8");
  } catch {
    fail(`packaged app is missing ${entry}`);
  }
}

async function verifyPackagedDist(asar, archive, root) {
  const entries = asar.listPackage(archive)
    .map(entry => entry.replace(/^[/\\]+/, ""))
    .filter(entry => entry && !entry.endsWith("/"));
  const packed = new Set();
  for (const entry of entries) {
    if (!entry.startsWith("dist/") || entry.startsWith("dist/native/")) continue;
    try {
      if (typeof asar.statFile(archive, entry).offset === "string") packed.add(entry);
    } catch {
      // A synthetic directory has no packed file payload.
    }
  }
  const local = [];
  const visit = async (absolute, relative) => {
    for (const name of (await readdir(absolute)).sort()) {
      const childAbsolute = join(absolute, name);
      const childRelative = `${relative}/${name}`;
      const info = await lstat(childAbsolute);
      if (info.isDirectory()) await visit(childAbsolute, childRelative);
      else if (!childRelative.startsWith("dist/native/") && !childRelative.endsWith(".d.ts")) local.push(childRelative);
    }
  };
  await visit(join(root, "desktop", "dist"), "dist");
  if (local.length !== packed.size || local.some(entry => !packed.has(entry))) {
    fail("packaged app.asar does not contain the exact compiled first-party dist file set");
  }
  for (const entry of local) {
    if (!Buffer.from(asar.extractFile(archive, entry)).equals(await readFile(join(root, "desktop", entry)))) {
      fail(`packaged first-party runtime differs from compiled output: ${entry}`);
    }
  }
}

function capabilitiesFromBundle(info, main, ipc, tray, preload, plist, hasUpdateFeed, updateCode, requirePrivatePolicy) {
  const schemes = (plist.CFBundleURLTypes ?? []).flatMap(value => value.CFBundleURLSchemes ?? []);
  return {
    windowBridge: /new BrowserWindow\(/.test(main)
      && /preload\.cjs/.test(main)
      && /contextBridge\.exposeInMainWorld/.test(preload)
      && /version:\s*1\b/.test(preload),
    singleInstance: /app\.requestSingleInstanceLock\(\)/.test(main) && /second-instance/.test(main),
    notifications: /desktop:notify/.test(ipc) && /new Notification\(/.test(ipc)
      && /onOpenNotification/.test(preload),
    tray: /new Tray\(/.test(tray) && /setContextMenu\(/.test(tray),
    deepLink: schemes.includes("persona")
      && /setAsDefaultProtocolClient/.test(main)
      && /app\.on\("open-url"/.test(main),
    launchAtLogin: /setLoginItemSettings/.test(ipc) && /getLoginItemSettings/.test(ipc)
      && /setLaunchAtLogin/.test(preload) && /getLaunchAtLogin/.test(preload),
    sourceBundleIdMatches: plist.CFBundleIdentifier === BUNDLE_ID,
    sourceVersionMatches: plist.CFBundleShortVersionString === info.packageVersion,
    ...(requirePrivatePolicy
      ? { updateDisabledByDefault: /PERSONA_DESKTOP_ENABLE_UPDATE\s*!==\s*"1"/.test(updateCode) && !hasUpdateFeed }
      : {}),
  };
}

export async function inspectApp(appPath, { repoRoot, expectedVersion, signing = "ad-hoc", requirePrivatePolicy } = {}) {
  const root = resolve(repoRoot);
  const app = resolve(appPath);
  const plistPath = join(app, "Contents", "Info.plist");
  const plist = plistJson(plistPath);
  if (plist.CFBundleIdentifier !== BUNDLE_ID) {
    fail(`unexpected bundle identifier: ${plist.CFBundleIdentifier ?? "missing"}`);
  }
  if (expectedVersion && plist.CFBundleShortVersionString !== expectedVersion) {
    fail(`unexpected app version: ${plist.CFBundleShortVersionString ?? "missing"} (expected ${expectedVersion})`);
  }
  if (plist.CFBundleVersion !== plist.CFBundleShortVersionString) {
    fail("CFBundleVersion does not match CFBundleShortVersionString");
  }
  if (plist.LSMinimumSystemVersion !== "15.0") fail("macOS minimum version is not 15.0");
  if (plist.CFBundleExecutable !== PRODUCT_NAME) fail("unexpected main executable name");
  if (!(plist.NSMicrophoneUsageDescription && plist.NSSpeechRecognitionUsageDescription)) {
    fail("microphone and speech-recognition usage descriptions are missing");
  }

  const executable = join(app, "Contents", "MacOS", plist.CFBundleExecutable);
  const arch = run("/usr/bin/lipo", ["-archs", executable], { label: "lipo" }).stdout.trim();
  if (arch !== "arm64") fail(`main executable is not arm64-only: ${arch || "missing"}`);
  const build = run("/usr/bin/vtool", ["-show-build", executable], { label: "vtool" }).stdout;
  if (!/^\s+minos\s+15\.0\s*$/m.test(build)) fail("main executable does not target macOS 15.0");

  run("/usr/bin/codesign", ["--verify", "--deep", "--strict", "--verbose=2", app], { label: "codesign verify" });
  const signature = run("/usr/bin/codesign", ["-d", "--verbose=4", app], { label: "codesign inspect" });
  const signatureText = `${signature.stdout}\n${signature.stderr}`;
  if (signing === "ad-hoc") {
    if (!/Signature=adhoc/.test(signatureText) || /Authority=Developer ID/.test(signatureText)
      || /TeamIdentifier=(?!not set)/.test(signatureText)) {
      fail("private package must be ad-hoc signed and must not carry a Developer ID identity");
    }
  } else if (signing !== "valid") {
    fail(`unknown expected signature mode: ${signing}`);
  }

  const asarPath = join(app, "Contents", "Resources", "app.asar");
  const asar = asarReader(root);
  const entries = asar.listPackage(asarPath).map(entry => entry.replace(/^[/\\]+/, ""));
  const hasUpdateFeed = entries.some(entry => /(^|\/)app-update\.ya?ml$/i.test(entry));
  const privatePolicy = requirePrivatePolicy ?? signing === "ad-hoc";
  if (privatePolicy && hasUpdateFeed) fail("packaged app contains an update feed");
  const packageJson = JSON.parse(asarText(asar, asarPath, "package.json"));
  if (packageJson.version !== plist.CFBundleShortVersionString) fail("packaged package.json version disagrees with Info.plist");
  const userDataDirectory = electronUserDataDirectory(packageJson);
  const sourceUserDataDirectory = await sourceElectronUserDataDirectory(root);
  if (userDataDirectory !== sourceUserDataDirectory) {
    fail(`packaged Electron userData directory ${userDataDirectory} differs from desktop/package.json (${sourceUserDataDirectory})`);
  }
  if (privatePolicy) await verifyPackagedDist(asar, asarPath, root);
  const main = asarText(asar, asarPath, "dist/main.js");
  const ipc = asarText(asar, asarPath, "dist/ipc.js");
  const tray = asarText(asar, asarPath, "dist/tray.js");
  const preload = asarText(asar, asarPath, "dist/preload.cjs");
  const updateCode = asarText(asar, asarPath, "dist/updater.js");
  if (!new RegExp(`version:\\s*${BRIDGE_VERSION}\\b`).test(preload)) {
    fail(`packaged preload does not expose desktop bridge version ${BRIDGE_VERSION}`);
  }
  const spec = await readFile(join(root, "spec", "desktop-bridge.d.ts"), "utf8");
  if (!new RegExp(`readonly version: ${BRIDGE_VERSION}\\b`).test(spec)) {
    fail(`spec/desktop-bridge.d.ts does not declare bridge version ${BRIDGE_VERSION}`);
  }

  const capabilities = capabilitiesFromBundle(
    { packageVersion: packageJson.version }, main, ipc, tray, preload, plist, hasUpdateFeed, updateCode, privatePolicy,
  );
  for (const [name, present] of Object.entries(capabilities)) {
    if (!present) fail(`packaged desktop capability check failed: ${name}`);
  }

  for (const helper of ["macos-dictation", "macos-meeting-transcribe"]) {
    const helperPath = join(app, "Contents", "Resources", "app.asar.unpacked", "dist", "native", helper);
    const helperArch = run("/usr/bin/lipo", ["-archs", helperPath], { label: "lipo" }).stdout.trim();
    if (helperArch !== "arm64") fail(`${helper} is not arm64-only: ${helperArch || "missing"}`);
  }

  return {
    bundleId: plist.CFBundleIdentifier,
    product: plist.CFBundleDisplayName ?? plist.CFBundleName ?? PRODUCT_NAME,
    version: plist.CFBundleShortVersionString,
    buildVersion: plist.CFBundleVersion,
    minimumSystemVersion: plist.LSMinimumSystemVersion,
    architecture: arch,
    signature: signing === "ad-hoc" ? "ad-hoc" : "valid",
    notarized: false,
    desktopBridgeVersion: BRIDGE_VERSION,
    userDataDirectory,
    updateFeed: privatePolicy ? null : (hasUpdateFeed ? "present-but-not-trusted-by-rollback" : null),
    automaticUpdates: privatePolicy ? false : null,
    capabilities,
  };
}

export async function readSnapshotEntries(snapshotPath) {
  const snapshot = JSON.parse(await readFile(snapshotPath, "utf8"));
  if (snapshot.schema !== 1 || !snapshot.entries || typeof snapshot.entries !== "object") {
    fail("invalid state snapshot");
  }
  return snapshot;
}

export function safeReportPath(path) {
  return resolve(path);
}

export function normalizedAsarEntry(entry) {
  return posix.normalize(entry).replace(/^\.\//, "");
}
