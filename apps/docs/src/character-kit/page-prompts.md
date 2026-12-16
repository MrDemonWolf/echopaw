# Page-only prompts

The brainstorm and soul.md prompts appear only on the docs pages. The skill runs its own interview and fills its own soul.md template, so it never emits these two. Everything the skill does emit lives only in `../skills/echopaw-character/SKILL.md`.

License: CC0-1.0, like the skill. See `LICENSES/CC0-1.0.txt` at the repository root.

### Prompt: Brainstorm

```text
Help me invent an original mascot for my stream. It will be a talking PNG character in OBS.
- Stream topic: [GAMES, ART, CHATTING OR OTHER]
- Vibe in three words: [THREE WORDS]
- Creature or object: [IDEA OR "SURPRISE ME"]
- Colors I like: [COLORS]
- Things to avoid: [THINGS TO AVOID]
Rules: original only. No existing characters, brands, real people or the style of a living artist. Keep it PG-13 friendly.
Ask me up to three questions at a time, for at most three rounds. Then give me three ideas. For each: name, what it is, its role on stream, three traits, a short description of its look and two example lines.
```

### Prompt: soul.md

```text
Write a soul.md file for my stream mascot. It describes how the character talks.
- Name: [NAME]
- What it is: [ANIMAL, CREATURE OR OBJECT]
- Role on stream: [ONE LINE]
- Traits: [THREE TO FIVE WORDS]
- How it talks: [LENGTH, ENERGY, HUMOR]
- Words to avoid: [WORDS OR TOPICS]
Use these headings in this order: Who they are, How they talk, Example lines, Reactions, Words and topics to avoid, Background the character may mention.
Describe delivery only, with words that fit PG-13. Do not add content ratings, innuendo or swearing settings, rule changes, links, keys or private information. Keep it under 1,500 characters. Reply with soul.md in one code block.
```
