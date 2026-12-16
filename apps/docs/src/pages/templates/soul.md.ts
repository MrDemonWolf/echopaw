import type { APIRoute } from "astro";
import { kit } from "../../character-kit/skill";

// The template is read from SKILL.md, so the download and the skill always match.
export const GET: APIRoute = () => new Response(kit.soulTemplate, {
  headers: { "Content-Type": "text/markdown; charset=utf-8" },
});
