import type { APIRoute } from "astro";
import { SKILL_NAME } from "../../character-kit/kit";
import { skillSource } from "../../character-kit/skill";
import { createZip } from "../../character-kit/zip";

// The skill folder sits at the ZIP root, as Claude's custom skill upload expects.
export const GET: APIRoute = () => new Response(createZip([
  { name: `${SKILL_NAME}/`, data: new Uint8Array() },
  { name: `${SKILL_NAME}/SKILL.md`, data: new TextEncoder().encode(skillSource) },
]), {
  headers: { "Content-Type": "application/zip" },
});
