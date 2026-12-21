// node scripts/typecheck.mjs [tsc options...]: type-check the production source project used by every Web build.
import { spawnSync } from "node:child_process";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import { nodeOptions } from "./heap.mjs";

const web = fileURLToPath(new URL("..", import.meta.url));
const require = createRequire(import.meta.url);

function main(argv) {
  const tsc = require.resolve("typescript/bin/tsc");
  const env = { ...process.env, NODE_OPTIONS: nodeOptions(process.env.NODE_OPTIONS ?? "") };
  const r = spawnSync(process.execPath, [tsc, "-b", "tsconfig.src.json", ...argv], { stdio: "inherit", env, cwd: web });
  if (r.error) {
    console.error("typecheck.mjs: " + r.error.message);
    return 127;
  }
  return r.signal ? 128 : (r.status ?? 1);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) process.exit(main(process.argv.slice(2)));
