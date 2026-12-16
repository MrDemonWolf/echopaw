import skillSource from "../skills/echopaw-character/SKILL.md?raw";
import pageSource from "./page-prompts.md?raw";
import { buildKit } from "./kit";

export { skillSource };
export const kit = buildKit(skillSource, pageSource);
