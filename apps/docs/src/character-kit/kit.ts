// The character kit has one hand-edited source for everything the skill writes:
// src/skills/echopaw-character/SKILL.md. Pages, downloads and checks read the
// sections below from it, so a copy can never drift. The brainstorm and soul.md
// prompts appear only on the pages, so they live in page-prompts.md instead.

export const SKILL_NAME = "echopaw-character";
export const CANVAS_TOKEN = "{{CANVAS_RULES}}";
export const PROMPT_CHAR_LIMIT = 1_500;
export const SKILL_TEXT_LIMIT = 8_000;
export const SKILL_LINE_LIMIT = 500;
// Claude Desktop truncates q to roughly 14,000 characters. The help article does not
// say whether that counts before or after URL encoding, so the whole encoded link
// must fit, which is the stricter reading.
export const CLAUDE_APP_URL_LIMIT = 14_000;

export const SERVICES = {
  chatgpt: { name: "ChatGPT", href: "https://chatgpt.com/" },
  claude: { name: "Claude", href: "https://claude.ai/new" },
  gemini: { name: "Gemini", href: "https://gemini.google.com/app" },
  grok: { name: "Grok", href: "https://grok.com/" },
} as const;

export type ServiceId = keyof typeof SERVICES;
export const ALL_SERVICES: ServiceId[] = ["chatgpt", "claude", "gemini", "grok"];
// Claude does not make pictures, so image prompts leave it out.
export const IMAGE_SERVICES: ServiceId[] = ["chatgpt", "gemini", "grok"];

export const SOUL_HEADINGS = [
  "Who they are",
  "How they talk",
  "Example lines",
  "Reactions",
  "Words and topics to avoid",
  "Background the character may mention",
];

export type PromptId = "brainstorm" | "reference" | "talking" | "blink" | "talking-blink" | "outfit" | "soul";

interface PromptSpec {
  id: PromptId;
  heading: string;
  title: string;
  saveAs: string | null;
  source: "skill" | "page";
  image: boolean;
}

export const PROMPT_SPECS: PromptSpec[] = [
  { id: "brainstorm", heading: "Prompt: Brainstorm", title: "Brainstorm prompt", saveAs: null, source: "page", image: false },
  { id: "reference", heading: "Prompt: Reference image", title: "Reference image prompt", saveAs: "idle.png", source: "skill", image: true },
  { id: "talking", heading: "Prompt: Talking", title: "Talking prompt", saveAs: "talking.png", source: "skill", image: true },
  { id: "blink", heading: "Prompt: Blink", title: "Blink prompt", saveAs: "blinking.png", source: "skill", image: true },
  { id: "talking-blink", heading: "Prompt: Talking blink", title: "Talking blink prompt", saveAs: "talking-blinking.png", source: "skill", image: true },
  { id: "outfit", heading: "Prompt: Outfit", title: "Outfit prompt", saveAs: "art/[OUTFIT ID]-idle.png", source: "skill", image: true },
  { id: "soul", heading: "Prompt: soul.md", title: "soul.md prompt", saveAs: "soul.md", source: "page", image: false },
];

export interface KitPrompt extends PromptSpec {
  text: string;
}

export interface Kit {
  frontmatter: string;
  plainText: string;
  canvasRules: string;
  soulTemplate: string;
  prompts: KitPrompt[];
  prompt(id: PromptId): KitPrompt;
}

/** Splits YAML frontmatter from the Markdown body. The body is the plain-text skill. */
export function splitFrontmatter(source: string): { frontmatter: string; body: string } {
  const match = /^---\n([\s\S]*?)\n---\n+/.exec(source);
  if (!match) throw new Error("SKILL.md must start with YAML frontmatter between --- lines.");
  return { frontmatter: match[1], body: source.slice(match[0].length) };
}

/** Returns the first fenced block under an exact `### heading`, without its fences. */
export function section(markdown: string, heading: string): string {
  const lines = markdown.split("\n");
  const start = lines.indexOf(`### ${heading}`);
  if (start < 0) throw new Error(`Missing section "### ${heading}".`);
  let open = -1;
  for (let index = start + 1; index < lines.length; index += 1) {
    if (lines[index].startsWith("#")) break;
    if (lines[index].startsWith("```")) {
      open = index;
      break;
    }
  }
  if (open < 0) throw new Error(`Section "### ${heading}" has no fenced block.`);
  const close = lines.indexOf("```", open + 1);
  if (close < 0) throw new Error(`Section "### ${heading}" has an unclosed fenced block.`);
  return lines.slice(open + 1, close).join("\n");
}

export function buildKit(skillSource: string, pageSource: string): Kit {
  const { frontmatter, body } = splitFrontmatter(skillSource);
  const canvasRules = section(body, "Image rules");
  const soulTemplate = `${section(body, "soul.md template")}\n`;
  const prompts = PROMPT_SPECS.map((spec) => {
    const raw = section(spec.source === "skill" ? body : pageSource, spec.heading);
    const tokens = raw.split(CANVAS_TOKEN).length - 1;
    if (tokens !== (spec.image ? 1 : 0)) {
      throw new Error(`${spec.title} must contain ${CANVAS_TOKEN} ${spec.image ? "once" : "zero times"}.`);
    }
    return { ...spec, text: raw.replace(CANVAS_TOKEN, canvasRules) };
  });
  return {
    frontmatter,
    plainText: body,
    canvasRules,
    soulTemplate,
    prompts,
    prompt(id) {
      const found = prompts.find((prompt) => prompt.id === id);
      if (!found) throw new Error(`Unknown prompt ${id}.`);
      return found;
    },
  };
}

/** Claude Desktop's documented link fills the prompt box without sending it. */
export function claudeAppUrl(text: string): string {
  return `claude://claude.ai/new?q=${encodeURIComponent(text)}`;
}

/** Throws unless both byte arrays are identical. Used for every generated download. */
export function sameBytes(actual: Uint8Array, expected: Uint8Array, label: string): void {
  if (actual.length !== expected.length) {
    throw new Error(`${label} has ${actual.length} bytes, expected ${expected.length}.`);
  }
  const index = actual.findIndex((byte, position) => byte !== expected[position]);
  if (index >= 0) throw new Error(`${label} differs from its source at byte ${index}.`);
}
