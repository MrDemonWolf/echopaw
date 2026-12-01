import { readFile, writeFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const source = new URL("apps/native/EchoPaw/Resources/AppIcon.icon/", root);
const output = new URL("assets/icons/", root);
const checking = process.argv.includes("--check");

type IconGroup = { layers: { "image-name": string }[] };
const icon: { groups: IconGroup[] } = JSON.parse(await readFile(new URL("icon.json", source), "utf8"));
const layers: string[] = [];
// Composer lists the nearest group first. SVG paints from back to front.
for (const group of icon.groups.toReversed()) {
  for (const layer of group.layers.toReversed()) {
    const name = layer["image-name"];
    const svg = await readFile(new URL("Assets/" + name, source), "utf8");
    const geometry = svg.match(/<svg\b[^>]*\bviewBox="0 0 256 256"[^>]*>([\s\S]*?)<\/svg>/);
    if (!geometry) throw new Error("Expected a 256-unit SVG artboard in " + name);
    layers.push(geometry[1].trim());
  }
}

const palette = await readFile(new URL("design-system/tokens.css", root), "utf8");
function color(token: string) {
  const value = palette.match(new RegExp("--ep-" + token + ":\\s*(#[a-f0-9]{6});", "i"))?.[1];
  if (!value) throw new Error("Missing EchoPaw color " + token);
  return value;
}

const tile = `<defs>
    <linearGradient id="navy" x2="0.6" y2="1">
      <stop stop-color="${color("navy-800")}"/>
      <stop offset="1" stop-color="${color("navy-900")}"/>
    </linearGradient>
  </defs>
  <rect width="256" height="256" rx="56" fill="url(#navy)"/>`;

const exports = [
  { name: "echopaw.svg", background: tile, size: 1024 },
  { name: "echopaw-mark.svg", background: "", size: 1024 },
  { name: "echopaw-readme.svg", background: tile, size: 96 },
];

for (const { name, background, size } of exports) {
  const markup = [
    `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 256 256" role="img" aria-labelledby="title">`,
    "  <title id=\"title\">EchoPaw, a howling wolf in a speech bubble</title>",
    ...[background, ...layers].filter(Boolean).map(element => "  " + element),
    "</svg>\n",
  ].join("\n");
  const file = new URL(name, output);
  if (checking) {
    if (await readFile(file, "utf8") !== markup) throw new Error("Run bun scripts/sync-icon-logo.ts to update " + name);
  } else {
    await writeFile(file, markup);
  }
}
