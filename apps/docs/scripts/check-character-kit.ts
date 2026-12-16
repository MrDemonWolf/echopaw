// Checks the character kit sources before the build: the skill's format and size, the
// prompts, the soul.md template, the pack limits against the app's code, and em dashes
// and pure white across the docs. Run from apps/docs as part of `bun run check`.
import assert from "node:assert/strict";
import { join } from "node:path";
import {
  CLAUDE_APP_URL_LIMIT,
  PROMPT_CHAR_LIMIT,
  SKILL_LINE_LIMIT,
  SKILL_NAME,
  SKILL_TEXT_LIMIT,
  SOUL_HEADINGS,
  buildKit,
  claudeAppUrl,
  sameBytes,
  splitFrontmatter,
} from "../src/character-kit/kit";
import { createZip, readZip } from "../src/character-kit/zip";

const docs = join(import.meta.dir, "..");
const repo = join(docs, "../..");
const read = (path: string) => Bun.file(path).text();

const skillPath = join(docs, "src/skills", SKILL_NAME, "SKILL.md");
const skillSource = await read(skillPath);
const pageSource = await read(join(docs, "src/character-kit/page-prompts.md"));
const kit = buildKit(skillSource, pageSource);

// Skill format. claude.ai allows 200 description characters; the open format allows more.
const { frontmatter, body } = splitFrontmatter(skillSource);
const meta = Bun.YAML.parse(frontmatter) as Record<string, unknown>;
assert.deepEqual(Object.keys(meta).filter((key) => !["name", "description", "license"].includes(key)), [],
  "SKILL.md frontmatter allows only name, description and license.");
const name = String(meta.name ?? "");
const description = String(meta.description ?? "");
assert.equal(name, SKILL_NAME, "The skill name must match its folder.");
assert.match(name, /^[a-z0-9]+(-[a-z0-9]+)*$/, "The skill name uses lowercase words joined by hyphens.");
assert(name.length <= 64 && !/claude|anthropic/.test(name), "The skill name is 64 characters or fewer, without reserved words.");
assert(description.length > 0 && description.length <= 200, `The description has ${description.length} characters; keep 1 to 200.`);
assert(!/[<>]/.test(description), "The description cannot contain angle brackets.");
assert(body.split("\n").length < SKILL_LINE_LIMIT, "Keep SKILL.md under 500 lines.");
assert(kit.plainText.length <= SKILL_TEXT_LIMIT,
  `The plain skill text has ${kit.plainText.length} characters; keep it at ${SKILL_TEXT_LIMIT} or fewer.`);

// Prompts: short enough to paste anywhere, and image edits keep the canvas and alpha.
for (const prompt of kit.prompts) {
  assert(prompt.text.length <= PROMPT_CHAR_LIMIT, `${prompt.title} has ${prompt.text.length} characters.`);
  if (prompt.image) {
    assert(prompt.text.includes(kit.canvasRules), `${prompt.title} must end with the image rules.`);
    assert(prompt.text.includes("transparent background"), `${prompt.title} must keep the transparent background.`);
  } else {
    assert(claudeAppUrl(prompt.text).length <= CLAUDE_APP_URL_LIMIT, `${prompt.title} is too long for a Claude app link.`);
  }
}
for (const id of ["talking", "blink", "talking-blink", "outfit"] as const) {
  assert(kit.prompt(id).text.includes("Change only the"), `${kit.prompt(id).title} must change one thing only.`);
}

// soul.md: exact headings, delivery only, and the page prompt lists the same headings.
const soulLines = kit.soulTemplate.split("\n");
assert.equal(soulLines[0], "# [NAME]", "The soul.md template starts with # [NAME].");
assert.deepEqual(soulLines.filter((line) => line.startsWith("## ")).map((line) => line.slice(3)), SOUL_HEADINGS,
  "The soul.md template headings changed. Update SOUL_HEADINGS and the soul.md prompt together.");
assert(!/rating|innuendo|mature|nsfw|swear/i.test(kit.soulTemplate), "The soul.md template must not mention content settings.");
assert(kit.prompt("soul").text.includes(`Use these headings in this order: ${SOUL_HEADINGS.join(", ")}.`),
  "The soul.md prompt must list the template headings in order.");

// Pack limits: read the app's code by pattern, so a missing pattern fails loudly.
const swift = (path: string) => read(join(repo, "apps/native/EchoPaw/Services/Characters", path));
const pack = await swift("CharacterPack.swift");
const wardrobe = await swift("CharacterWardrobe.swift");
function find(source: string, pattern: RegExp, label: string): string[] {
  const match = pattern.exec(source);
  assert(match, `Could not find the ${label} in the Swift source. Update scripts/check-character-kit.ts to match the code.`);
  return match.slice(1);
}
const product = (expression: string) => expression.split("*")
  .map((part) => Number(part.trim().replaceAll("_", "")))
  .reduce((total, value) => {
    assert(Number.isInteger(value), `Cannot read "${expression}".`);
    return total * value;
  }, 1);
const limits = {
  pngBytes: product(find(pack, /maximumPNGBytes = ([\d_ *]+)$/m, "PNG byte limit")[0]),
  packBytes: product(find(pack, /maximumPackBytes = ([\d_ *]+)$/m, "pack byte limit")[0]),
  manifestBytes: product(find(pack, /maximumManifestBytes = ([\d_ *]+)$/m, "manifest byte limit")[0]),
  dimension: product(find(pack, /maximumDimension = ([\d_]+)$/m, "dimension limit")[0]),
  pixels: product(find(pack, /var remainingPixels = ([\d_ *]+)$/m, "pixel budget")[0]),
  filenameBytes: Number(find(pack, /filename\.utf8\.count <= (\d+)/, "filename limit")[0]),
  nameCharacters: Number(find(pack, /cleaned\.prefix\((\d+)\)/, "name limit")[0]),
  outfits: Number(find(wardrobe, /outfits\.count <= (\d+), props\.count <= \d+/, "outfit limit")[0]),
  props: Number(find(wardrobe, /outfits\.count <= \d+, props\.count <= (\d+)/, "prop limit")[0]),
  anchors: Number(find(wardrobe, /anchors\.count <= (\d+)/, "anchor limit")[0]),
  idBytes: Number(find(wardrobe, /id\.utf8\.count <= (\d+)/, "ID limit")[0]),
  scale: find(wardrobe, /\(([\d.]+)\.\.\.([\d.]+)\)\.contains\(scale\)/, "scale range"),
  rotation: find(wardrobe, /\((-?\d+)\.\.\.(\d+)\)\.contains\(rotation\)/, "rotation range"),
  version: Number(find(wardrobe, /guard version == (\d+)/, "manifest version")[0]),
};
const [packOutfits, packProps] = find(pack, /outfitAssets\.count <= (\d+), accessoryAssets\.count <= (\d+)/, "saved wardrobe limits").map(Number);
assert.deepEqual([packOutfits, packProps], [limits.outfits, limits.props], "CharacterPack and CharacterWardrobe disagree on wardrobe limits.");

const mib = (bytes: number) => bytes / 1024 / 1024;
const fits = (side: number) => Math.floor(limits.pixels / (side * side));
const pixels = limits.pixels.toLocaleString("en-US");
const tableRows: [string, string][] = [
  ["Size of each PNG", `${mib(limits.pngBytes)} MiB`],
  ["Width and height of each PNG", `${limits.dimension} × ${limits.dimension} pixels or smaller`],
  ["Pixels in the whole pack", pixels],
  ["Source files in the whole pack", `${mib(limits.packBytes)} MiB`],
  ["manifest.json", `${limits.manifestBytes / 1024} KiB`],
  ["Manifest version", `The number ${limits.version}`],
  ["Outfits", `${limits.outfits}`],
  ["Props (accessories)", `${limits.props}`],
  ["Anchors per layout", `${limits.anchors}`],
  ["Outfit, prop and anchor IDs", `${limits.idBytes} characters`],
  ["File names", `${limits.filenameBytes} bytes`],
  ["Character name", `${limits.nameCharacters} characters`],
  ["Prop scale", `${limits.scale[0]} to ${limits.scale[1]}`],
  ["Prop rotation", `${limits.rotation[0]} to ${limits.rotation[1]} degrees`],
  ...[2048, 1024, 512].map((side): [string, string] => [`${side} × ${side}`, `${fits(side)}`]),
];
const skillPhrases = [
  `${limits.dimension} x ${limits.dimension} or smaller and ${mib(limits.pngBytes)} MiB or smaller`,
  `"version" is the number ${limits.version}, the file is ${limits.manifestBytes / 1024} KiB or smaller`,
  `up to ${limits.outfits} outfits, ${limits.props} props and ${limits.anchors} anchors`,
  `up to ${limits.idBytes} characters`,
  `${limits.filenameBytes} bytes or shorter`,
  `${pixels} pixels per pack`,
  `${fits(1024)} images at 1024 x 1024, or ${fits(512)} at 512 x 512`,
  `${mib(limits.packBytes)} MiB or smaller`,
];
function checkLimits(limitsPage: string, skill: string): void {
  for (const [label, value] of tableRows) {
    assert(limitsPage.includes(`| ${label} | ${value}`), `pack-limits.md needs the row "| ${label} | ${value}".`);
  }
  for (const phrase of skillPhrases) assert(skill.includes(phrase), `SKILL.md needs "${phrase}".`);
}
const limitsPage = await read(join(docs, "src/content/docs/reference/pack-limits.md"));
checkLimits(limitsPage, skillSource);

// Each guard must fail when a copy drifts, or it is checking nothing.
assert.throws(() => checkLimits(limitsPage, skillSource.replace("16 MiB", "32 MiB")), "The limits check missed an edited skill.");
assert.throws(() => checkLimits(limitsPage.replace("| Outfits | 8", "| Outfits | 9"), skillSource), "The limits check missed an edited page.");
assert.throws(() => buildKit(skillSource.replace("### Prompt: Talking\n", "### Talking\n"), pageSource), "A missing prompt section went unnoticed.");
const skillBytes = new TextEncoder().encode(skillSource);
const edited = skillBytes.slice();
edited[edited.length - 2] ^= 1;
assert.throws(() => sameBytes(edited, skillBytes, "test copy"), "The byte comparison missed an edited copy.");
const zipped = readZip(createZip([{ name: `${SKILL_NAME}/SKILL.md`, data: skillBytes }]));
sameBytes(zipped[0].data, skillBytes, "ZIP round trip");

// Em dashes and pure white across authored docs and styles (AGENTS.md).
const emDash = String.fromCharCode(0x2014);
const pureWhite = /#fff(?:fff)?(?:ff)?\b|rgba?\(\s*255\s*,\s*255\s*,\s*255\b|hsla?\(\s*0\s*,\s*0%\s*,\s*100%|:\s*white\b/i;
const scanned: string[] = [];
const roots: [string, string][] = [
  [docs, "{src,scripts}/**/*.{md,mdx,astro,ts,mjs,css,json}"],
  [docs, "{README.md,astro.config.mjs}"],
  [repo, "docs/**/*.md"],
  [repo, "design-system/**/*.{css,md,ts}"],
];
const problems: string[] = [];
for (const [base, pattern] of roots) {
  for await (const path of new Bun.Glob(pattern).scan(base)) {
    const text = await read(join(base, path));
    scanned.push(path);
    if (text.includes(emDash)) problems.push(`${path}: em dash`);
    const styles = path.endsWith(".css") ? [text] : path.endsWith(".astro") ? [...text.matchAll(/<style[^>]*>([\s\S]*?)<\/style>/g)].map((match) => match[1]) : [];
    if (styles.some((style) => pureWhite.test(style))) problems.push(`${path}: pure white`);
  }
}
assert(scanned.includes("src/components/PromptActions.astro"), "The style scan did not reach PromptActions.");
assert.equal(problems.length, 0, `Fix these:\n${problems.join("\n")}`);

console.log(`Checked the character skill (${kit.plainText.length} characters), ${kit.prompts.length} prompts, the soul.md template, ${tableRows.length + skillPhrases.length} pack limits against Swift and ${scanned.length} files for em dashes and pure white.`);
