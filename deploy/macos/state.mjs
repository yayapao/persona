#!/usr/bin/env node
import { createHash } from "node:crypto";
import { lstat, readFile, readlink, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { fail, fileDigest, treeDigest } from "./lib.mjs";

function parse(argv, primary) {
  const out = {
    [primary]: argv[0],
    meta: {},
    paths: new Map(),
  };
  for (let index = 1; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg !== "--meta" && arg !== "--path") throw new Error(`unknown argument: ${arg}`);
    const value = argv[index + 1];
    if (!value) throw new Error(`${arg} needs a value`);
    const separator = value.indexOf("=");
    if (separator <= 0) throw new Error(`${arg} expects name=value`);
    const name = value.slice(0, separator);
    const rest = value.slice(separator + 1);
    if (arg === "--meta") out.meta[name] = rest;
    else {
      if (!rest.startsWith("/")) throw new Error(`state path ${name} must be absolute`);
      out.paths.set(name, resolve(rest));
    }
    index += 1;
  }
  return out;
}

async function capturePath(path) {
  let info;
  try {
    info = await lstat(path);
  } catch (error) {
    if (error.code === "ENOENT") return { kind: "missing", mode: null, sha256: null };
    throw error;
  }
  const mode = (info.mode & 0o7777).toString(8).padStart(4, "0");
  if (info.isDirectory()) return { kind: "directory", mode, sha256: await treeDigest(path) };
  if (info.isFile()) return { kind: "file", mode, sha256: await fileDigest(path) };
  if (info.isSymbolicLink()) {
    const target = await readlink(path);
    return { kind: "symlink", mode, sha256: createHash("sha256").update(target).digest("hex") };
  }
  fail("state snapshot encountered an unsupported file type");
}

async function currentEntries(paths) {
  const entries = {};
  for (const [name, path] of paths) entries[name] = await capturePath(path);
  return entries;
}

const command = process.argv[2];
if (command === "capture") {
  const args = parse(process.argv.slice(3), "output");
  if (!args.output) throw new Error("capture needs an output path");
  if (!args.paths.size) throw new Error("capture needs at least one --path name=path");
  const snapshot = {
    schema: 1,
    kind: "persona-macos-state-snapshot",
    meta: args.meta,
    entries: await currentEntries(args.paths),
  };
  await writeFile(args.output, `${JSON.stringify(snapshot, null, 2)}\n`, { mode: 0o600 });
} else if (command === "compare") {
  const args = parse(process.argv.slice(3), "snapshot");
  if (!args.snapshot) throw new Error("compare needs a snapshot path");
  const snapshot = JSON.parse(await readFile(args.snapshot, "utf8"));
  if (snapshot.schema !== 1 || !snapshot.entries) throw new Error("invalid state snapshot");
  if (!args.paths.size) throw new Error("compare needs at least one --path name=path");
  for (const [name, path] of args.paths) {
    const expected = snapshot.entries[name];
    if (!expected) throw new Error(`snapshot has no entry named ${name}`);
    const actual = await capturePath(path);
    if (actual.kind !== expected.kind || actual.mode !== expected.mode || actual.sha256 !== expected.sha256) {
      throw new Error(`protected state changed: ${name}`);
    }
  }
  process.stdout.write(`state compare: ok (${args.paths.size} paths)\n`);
} else {
  throw new Error("usage: state.mjs <capture|compare> ...");
}
