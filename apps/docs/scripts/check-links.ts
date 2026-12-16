import assert from "node:assert/strict";
import { estimateCost } from "../src/components/estimate";
import {
  CLAUDE_APP_URL_LIMIT,
  SERVICES,
  SKILL_NAME,
  buildKit,
  claudeAppUrl,
  sameBytes,
} from "../src/character-kit/kit";
import { readZip } from "../src/character-kit/zip";

const baseline = {
  replies: 300, inputTokens: 900, outputTokens: 80, spokenCharacters: 120,
  inputPrice: 0.10, outputPrice: 0.50, speechPrice: 0.04,
};
assert.equal(estimateCost(baseline)?.total.toFixed(2), "1.48");
assert.equal(estimateCost({ ...baseline, replies: 0 })?.total, 0);
assert.equal(estimateCost({ ...baseline, replies: -1 }), null);

const pages = new Map<string, string>();
const files = new Set<string>();
for await (const path of new Bun.Glob("**/*").scan("dist")) {
  files.add("/" + path);
  if (!path.endsWith(".html")) continue;
  const route = "/" + path.replace(/(^|\/)index\.html$/, "$1");
  pages.set(route, await Bun.file("dist/" + path).text());
}
assert(pages.has("/"), "Build the docs before checking links.");
const failures = [];

const decode = (value: string) => value.replaceAll("&amp;", "&").replaceAll("&quot;", "\"").replaceAll("&#39;", "'");
const attributes = (tag: string) => Object.fromEntries(
  [...tag.matchAll(/\s([\w:-]+)(?:="([^"]*)")?/g)].map(([, name, value]) => [name, decode(value ?? "")]),
);
const anchors = (html: string) => [...html.matchAll(/<a\s[^>]*>/g)].map(([tag]) => attributes(tag));

for (const [route, html] of pages) {
  for (const { href } of anchors(html)) {
    if (!href) continue;
    const url = new URL(href, "https://docs.test" + route);
    if (url.origin !== "https://docs.test") continue;
    const target = pages.get(url.pathname) ?? pages.get(url.pathname + "/");
    if (!target && !url.hash && files.has(decodeURIComponent(url.pathname))) continue;
    if (!target || (url.hash && !target.includes(`id="${decodeURIComponent(url.hash.slice(1))}"`))) {
      failures.push(`${route} → ${href}`);
    }
  }
}
assert.equal(failures.length, 0, `Broken links:\n${failures.join("\n")}`);

// Character kit downloads must be byte-identical to the one source.
const skillBytes = await Bun.file(`src/skills/${SKILL_NAME}/SKILL.md`).bytes();
const kit = buildKit(new TextDecoder().decode(skillBytes), await Bun.file("src/character-kit/page-prompts.md").text());
sameBytes(await Bun.file(`dist/skills/${SKILL_NAME}/SKILL.md`).bytes(), skillBytes, "The SKILL.md download");
sameBytes(await Bun.file("dist/templates/soul.md").bytes(), new TextEncoder().encode(kit.soulTemplate), "The soul.md template download");
const entries = readZip(await Bun.file(`dist/skills/${SKILL_NAME}.zip`).bytes());
assert.deepEqual(entries.map((entry) => entry.name), [`${SKILL_NAME}/`, `${SKILL_NAME}/SKILL.md`],
  "The skill ZIP holds exactly the skill folder and its SKILL.md.");
sameBytes(entries[1].data, skillBytes, "SKILL.md inside the ZIP");

// Prompt rows: expected count, a hidden Copy button, a status region and a no-script hint each.
const rows: Record<string, number> = { "/character/create/": 1, "/character/prompts/": 6, "/character/soul/": 2 };
for (const [route, count] of Object.entries(rows)) {
  const html = pages.get(route) ?? "";
  const found = (pattern: RegExp) => html.match(pattern)?.length ?? 0;
  assert.equal(found(/data-prompt-actions="/g), count, `${route} should render ${count} prompt rows.`);
  assert.equal(found(/<button[^>]*data-copy[^>]*\shidden[\s>]/g), count, `${route} hides each Copy button until its script runs.`);
  assert.equal(found(/<p class="pa-status" role="status"/g), count, `${route} needs one status region per row.`);
  assert.equal(found(/<noscript><p class="pa-hint"/g), count, `${route} needs a no-script hint per row.`);
}
const downloads = new Map([...pages].flatMap(([, html]) => anchors(html))
  .filter((link) => "download" in link).map((link) => [link.href, link.download]));
assert.deepEqual(Object.fromEntries(downloads), {
  [`/skills/${SKILL_NAME}.zip`]: `${SKILL_NAME}.zip`,
  [`/skills/${SKILL_NAME}/SKILL.md`]: "SKILL.md",
  "/templates/soul.md": "soul.md",
}, "Unexpected download links.");

// Service links are bare site addresses, so prompt text never travels in an https URL.
// Only the Claude desktop app link carries a prefill, and it must fit the documented limit.
const serviceHosts = new Set(Object.values(SERVICES).map(({ href }) => new URL(href).host));
const prompts = new Set([kit.plainText, kit.soulTemplate, ...kit.prompts.map((prompt) => prompt.text)]);
let serviceLinks = 0;
let appLinks = 0;
for (const [route, html] of pages) {
  for (const link of anchors(html)) {
    if (link["data-service"]) {
      serviceLinks += 1;
      const service = SERVICES[link["data-service"] as keyof typeof SERVICES];
      assert(service, `${route} links to an unknown service.`);
      assert.equal(link.href, service.href, `${route} must link to ${service.name} without a prompt.`);
      assert.equal(link.target, "_blank");
      assert.equal(link.rel, "noopener noreferrer");
    }
    if (link.href?.startsWith("claude://")) {
      appLinks += 1;
      const text = new URL(link.href).searchParams.get("q") ?? "";
      assert(prompts.has(text), `${route} has a Claude app link that is not a kit prompt.`);
      assert.equal(link.href, claudeAppUrl(text));
      assert(link.href.length <= CLAUDE_APP_URL_LIMIT, `${route} has a Claude app link over ${CLAUDE_APP_URL_LIMIT} characters.`);
    }
    if (/^https?:/.test(link.href ?? "")) {
      const url = new URL(link.href);
      if (serviceHosts.has(url.host)) assert(!url.search && !url.hash, `${route} sends text to ${url.host}.`);
      assert(!url.search.includes("utm_"), `${route} has a tracking parameter.`);
    }
  }
  // Pages load nothing from other sites.
  for (const [, tag] of html.matchAll(/<(script|img|iframe|source|audio|video)\s[^>]*\bsrcset?="(?:https?:)?\/\//g)) {
    failures.push(`${route} loads a <${tag}> from another site.`);
  }
  for (const [link] of html.matchAll(/<link\s[^>]*>/g)) {
    const { rel = "", href = "" } = attributes(link);
    if (/^(https?:)?\/\//.test(href) && !/^(canonical|alternate|sitemap)$/.test(rel)) failures.push(`${route} loads ${href}`);
  }
}
assert.equal(failures.length, 0, `Third-party requests:\n${failures.join("\n")}`);
assert.equal(serviceLinks, 4 + 4 * 2 + 3 * 5, "Expected service links on the skill, brainstorm, soul and five image rows.");
assert.equal(appLinks, 2, "Expected Claude app links on the brainstorm and soul.md rows only.");
console.log(`Checked internal links across ${pages.size} pages, the character kit downloads and ${serviceLinks} service links, and verified calculator examples.`);
