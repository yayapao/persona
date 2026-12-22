#!/usr/bin/env node
import { resolve } from "node:path";
import { sourceElectronUserDataDirectory } from "./lib.mjs";

const [command, repoRoot] = process.argv.slice(2);
if (command !== "name" || !repoRoot || !repoRoot.startsWith("/")) {
  throw new Error("usage: profile.mjs name <absolute-repo-root>");
}
process.stdout.write(await sourceElectronUserDataDirectory(resolve(repoRoot)));
