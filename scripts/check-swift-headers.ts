// EchoPaw follows the Swift file header convention used in MrDemonWolf/WolfWave.
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { basename, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../", import.meta.url));
function git(...args: string[]): string {
  return execFileSync("git", args, { cwd: root, encoding: "utf8" });
}

const files = git("ls-files", "-co", "--exclude-standard", "-z", "--", "apps/native/**/*.swift")
  .split("\0").filter(path => path && !path.endsWith(".generated.swift"));
const fullHistory = git("rev-parse", "--is-shallow-repository").trim() === "false";
let failures = 0;
for (const path of files) {
  const lines = readFileSync(join(root, path), "utf8").split("\n");
  const date = lines[4]?.match(/^\/\/  Created by Nathanial Henniges on (\d{4}-\d{2}-\d{2})\.$/)?.[1];
  const added = fullHistory && git("log", "--follow", "--diff-filter=A", "-1", "--format=%as", "--", path).trim();
  if (lines[0] !== "//" || lines[1] !== "//  " + basename(path) || lines[2] !== "//  EchoPaw" ||
      lines[3] !== "//" || !date || (added && added !== date) ||
      !/^\/\/  Copyright © \d{4} MrDemonWolf, Inc\. All rights reserved\.$/.test(lines[5] ?? "") ||
      lines[6] !== "//") {
    console.error(path + ": expected the shared EchoPaw Xcode header" + (added ? " dated " + added : ""));
    failures++;
  }
}
if (failures) process.exit(1);
console.log(`Verified ${files.length} Swift file headers.`);
