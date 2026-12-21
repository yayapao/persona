#!/usr/bin/env node
import { readFile, writeFile } from "node:fs/promises";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import {
  BUNDLE_ID,
  BRIDGE_VERSION,
  PRODUCT_NAME,
  fileDigest,
  inspectApp,
  run,
  treeDigest,
} from "./lib.mjs";

const scriptDir = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(scriptDir, "..", "..");

function parse(argv) {
  const out = { flags: new Set(), values: new Map() };
  const valued = new Set(["--output", "--app", "--zip", "--commit", "--source-date"]);
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (valued.has(arg)) {
      const value = argv[index + 1];
      if (!value || value.startsWith("--")) throw new Error(`${arg} needs a value`);
      out.values.set(arg, value);
      index += 1;
    } else throw new Error(`unknown argument: ${arg}`);
  }
  return out;
}

async function create(args) {
  const output = resolve(args.values.get("--output") ?? "");
  const app = resolve(args.values.get("--app") ?? "");
  const archive = resolve(args.values.get("--zip") ?? "");
  const commit = args.values.get("--commit") ?? "";
  const sourceDate = args.values.get("--source-date") ?? "";
  if (!/^[0-9a-f]{40}$/.test(commit)) throw new Error("--commit must be a full 40-character Git commit");
  if (!/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/.test(sourceDate)) {
    throw new Error("--source-date must be UTC RFC 3339 (without fractional seconds)");
  }
  const appInfo = await inspectApp(app, { repoRoot, signing: "ad-hoc" });
  const desktopPackage = JSON.parse(await readFile(join(repoRoot, "desktop", "package.json"), "utf8"));
  const appSha256 = await treeDigest(app);
  const archiveSha256 = await fileDigest(archive);
  const manifest = {
    schema: 1,
    kind: "persona-macos-private-app",
    product: PRODUCT_NAME,
    bundleId: BUNDLE_ID,
    userDataDirectory: appInfo.userDataDirectory,
    version: appInfo.version,
    buildVersion: appInfo.buildVersion,
    architecture: appInfo.architecture,
    commit,
    sourceDate,
    minimumSystemVersion: appInfo.minimumSystemVersion,
    signing: {
      mode: appInfo.signature,
      developerId: false,
      notarized: false,
    },
    update: {
      automatic: false,
      feed: null,
    },
    desktopBridgeVersion: BRIDGE_VERSION,
    toolchain: {
      node: process.version,
      electron: desktopPackage.devDependencies.electron,
      electronBuilder: desktopPackage.devDependencies["electron-builder"],
    },
    files: {
      app: { path: basename(app), sha256: appSha256 },
      archive: { path: basename(archive), sha256: archiveSha256 },
    },
  };
  const manifestText = `${JSON.stringify(manifest, null, 2)}\n`;
  const manifestPath = join(output, "manifest.json");
  await writeFile(manifestPath, manifestText, { mode: 0o644 });
  await writeFile(join(output, `${basename(app)}.sha256`), `${appSha256}  ${basename(app)}\n`, { mode: 0o644 });
  const manifestSha256 = await fileDigest(manifestPath);
  const sums = [
    `${archiveSha256}  ${basename(archive)}`,
    `${manifestSha256}  manifest.json`,
  ].join("\n") + "\n";
  await writeFile(join(output, "SHA256SUMS"), sums, { mode: 0o644 });
  process.stdout.write(`manifest: ${manifestPath}\napp-tree-sha256: ${appSha256}\narchive-sha256: ${archiveSha256}\n`);
}

async function verify(args) {
  const output = resolve(args.values.get("--output") ?? "");
  const manifest = JSON.parse(await readFile(join(output, "manifest.json"), "utf8"));
  if (manifest.schema !== 1 || manifest.kind !== "persona-macos-private-app") throw new Error("unexpected manifest schema");
  if (manifest.product !== PRODUCT_NAME || manifest.bundleId !== BUNDLE_ID) throw new Error("manifest identity mismatch");
  if (!/^[0-9a-f]{40}$/.test(manifest.commit)) throw new Error("manifest commit is invalid");
  if (manifest.signing?.mode !== "ad-hoc" || manifest.signing?.developerId !== false
    || manifest.signing?.notarized !== false) throw new Error("manifest signing contract is invalid");
  if (manifest.update?.automatic !== false || manifest.update?.feed !== null) {
    throw new Error("manifest must disable updates and carry no feed");
  }
  const app = join(output, manifest.files.app.path);
  const archive = join(output, manifest.files.archive.path);
  const appInfo = await inspectApp(app, { repoRoot, expectedVersion: manifest.version, signing: "ad-hoc" });
  if (manifest.userDataDirectory !== appInfo.userDataDirectory) {
    throw new Error("manifest Electron userData directory does not match the packaged app");
  }
  if (appInfo.desktopBridgeVersion !== BRIDGE_VERSION || manifest.desktopBridgeVersion !== BRIDGE_VERSION) {
    throw new Error("manifest desktop bridge version mismatch");
  }
  const appSha256 = await treeDigest(app);
  const archiveSha256 = await fileDigest(archive);
  if (appSha256 !== manifest.files.app.sha256) throw new Error("app bundle digest does not match manifest;");
  if (archiveSha256 !== manifest.files.archive.sha256) throw new Error("archive digest does not match manifest");
  const sidecar = (await readFile(join(output, `${basename(app)}.sha256`), "utf8")).trim();
  if (sidecar !== `${appSha256}  ${basename(app)}`) throw new Error("app checksum sidecar mismatch");
  const manifestSha256 = await fileDigest(join(output, "manifest.json"));
  const expectedSums = [`${archiveSha256}  ${basename(archive)}`, `${manifestSha256}  manifest.json`].join("\n") + "\n";
  if (await readFile(join(output, "SHA256SUMS"), "utf8") !== expectedSums) throw new Error("SHA256SUMS mismatch");
  const archiveEntries = run("/usr/bin/unzip", ["-Z1", archive], { label: "unzip inspect" }).stdout.trim().split("\n");
  if (!archiveEntries.length || archiveEntries.some(entry => entry !== "Persona.app" && !entry.startsWith("Persona.app/"))) {
    throw new Error("archive does not contain Persona.app at its top level");
  }
  if (JSON.stringify(manifest).includes(repoRoot)) throw new Error("manifest contains a local source path");
  process.stdout.write(`manifest verify: ok (${manifest.version}, ${manifest.commit})\n`);
}

const command = process.argv[2];
const args = parse(process.argv.slice(3));
if (command === "create") await create(args);
else if (command === "verify") await verify(args);
else throw new Error("usage: manifest.mjs <create|verify> ...");
