import { spawnSync } from "node:child_process";
import { mkdir, copyFile, chmod } from "node:fs/promises";
import { resolve } from "node:path";

const built = spawnSync("moon", ["build", "cmd/main", "--target", "js", "--release"], {
  stdio: "inherit",
  shell: process.platform === "win32",
});
if (built.error) throw built.error;
if (built.status !== 0) process.exit(built.status ?? 1);
const packaged = resolve("dist", "moon-reconcile.cjs");
await mkdir(resolve("dist"), { recursive: true });
await copyFile(resolve("_build", "js", "release", "build", "cmd", "main", "main.js"), packaged);
await chmod(packaged, 0o755);
console.log(packaged);
