import type { APIRoute } from "astro";
import { skillSource } from "../../../character-kit/skill";

// Serves the hand-edited source unchanged. check:links compares the bytes.
export const GET: APIRoute = () => new Response(skillSource, {
  headers: { "Content-Type": "text/markdown; charset=utf-8" },
});
