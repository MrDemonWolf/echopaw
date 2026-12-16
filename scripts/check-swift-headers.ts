// EchoPaw follows the Swift file header convention used in MrDemonWolf/WolfWave.
// Pass --fix to rewrite failing headers with the date each file first entered Git.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { basename, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../", import.meta.url));
const fixing = process.argv.includes("--fix");
function git(...args: string[]): string {
  return execFileSync("git", args, { cwd: root, encoding: "utf8" });
}

// Xcode fills ___DATE___ with the Mac's short date, such as 12/2/26 on a US Mac.
function isoDate(text: string | undefined): string | undefined {
  if (text && /^\d{4}-\d{2}-\d{2}$/.test(text)) return text;
  const us = text?.match(/^(\d{1,2})\/(\d{1,2})\/(\d{2}|\d{4})$/);
  if (!us || +us[1] < 1 || +us[1] > 12 || +us[2] < 1 || +us[2] > 31) return undefined;
  return [us[3].length === 2 ? "20" + us[3] : us[3], us[1].padStart(2, "0"), us[2].padStart(2, "0")].join("-");
}

// The date a path first entered Git, following renames. Empty when it has no history yet.
function firstAdded(path: string): string {
  return git("log", "--follow", "--diff-filter=A", "-1", "--format=%as", "--", path).trim();
}

function today(): string {
  const now = new Date();
  return [now.getFullYear(), now.getMonth() + 1, now.getDate()].map(part => String(part).padStart(2, "0")).join("-");
}

// Replace the leading comment block only when it is a file header, so a doc comment on line 1 survives.
// The header ends at its Copyright line and the // after it, so comments below the header are kept.
// A byte order mark or blank lines above the old header do not hide it.
function rewrite(original: string[], path: string, date: string): string {
  const lines = [...original];
  if (lines[0]?.startsWith("\uFEFF")) lines[0] = lines[0].slice(1);
  while (lines.length > 1 && lines[0].trim() === "") lines.shift();
  let end = 0;
  while (end < lines.length && /^\/\/(?!\/)/.test(lines[end])) end++;
  const isHeader = lines.slice(0, end).some(line => /^\/\/\s+(Created by |\S+\.swift$)/.test(line));
  const copyright = lines.findIndex((line, i) => i < end && /^\/\/\s+Copyright /.test(line));
  if (isHeader && copyright >= 0) end = copyright + 1 + (lines[copyright + 1] === "//" ? 1 : 0);
  const body = lines.slice(isHeader ? end : 0);
  while (body.length > 1 && body[0].trim() === "") body.shift();
  return ["//", "//  " + basename(path), "//  EchoPaw", "//",
    `//  Created by Nathanial Henniges on ${date}.`,
    `//  Copyright © ${date.slice(0, 4)} MrDemonWolf, Inc. All rights reserved.`,
    "//", "", ...body].join("\n");
}

// Skip a tracked file that is already deleted on disk, such as the old name after an Xcode rename.
const files = git("ls-files", "-co", "--exclude-standard", "-z", "--", "apps/native/**/*.swift")
  .split("\0").filter(path => path && !path.endsWith(".generated.swift") && existsSync(join(root, path)));
const fullHistory = git("rev-parse", "--is-shallow-repository").trim() === "false";
// A path that HEAD does not track may reuse a deleted file's name, so that old history does not apply.
const tracked = new Set(fullHistory ? git("ls-tree", "-r", "--name-only", "-z", "HEAD", "--", "apps/native").split("\0") : []);

// A renamed file has no history at its new path until it is committed, but CI follows the rename.
// git mv stages the rename, so date the new path from the old one.
const renamedFrom = new Map<string, string>();
if (fullHistory) {
  const renames = git("diff", "--cached", "-M", "-z", "--name-status", "--diff-filter=R").split("\0");
  for (let i = 0; i + 2 < renames.length; i += 3) renamedFrom.set(renames[i + 2], renames[i + 1]);
}

let failures = 0;
let fixed = 0;
for (const path of files) {
  const lines = readFileSync(join(root, path), "utf8").split("\n");
  const date = lines[4]?.match(/^\/\/  Created by Nathanial Henniges on (\d{4}-\d{2}-\d{2})\.$/)?.[1];
  const from = renamedFrom.get(path);
  const added = fullHistory && (tracked.has(path) ? firstAdded(path) : from ? firstAdded(from) : "");
  if (lines[0] !== "//" || lines[1] !== "//  " + basename(path) || lines[2] !== "//  EchoPaw" ||
      lines[3] !== "//" || !date || (added && added !== date) ||
      !/^\/\/  Copyright © \d{4} MrDemonWolf, Inc\. All rights reserved\.$/.test(lines[5] ?? "") ||
      lines[6] !== "//") {
    if (fixing) {
      // A file with no Git history keeps a valid ISO date, since an Xcode rename or duplicate
      // carries its source's date and git log --follow finds that source after the commit.
      // A new file with a locale date enters Git with its next commit, so date it today.
      const written = lines[4]?.match(/^\/\/  Created by .+ on (.+)\.$/)?.[1];
      const dated = added || date || (fullHistory ? today() : isoDate(written) ?? today());
      writeFileSync(join(root, path), rewrite(lines, path, dated));
      console.log(path + ": rewrote the header dated " + dated);
      fixed++;
      continue;
    }
    console.error(path + ": expected the shared EchoPaw Xcode header" + (added ? " dated " + added : ""));
    failures++;
  }
}
if (failures) {
  console.error('Run "bun scripts/check-swift-headers.ts --fix" from the repository root to rewrite them.');
  process.exit(1);
}
if (fixed) console.log(`Rewrote ${fixed} of ${files.length} Swift file headers.`);
else console.log(`Verified ${files.length} Swift file headers.`);
