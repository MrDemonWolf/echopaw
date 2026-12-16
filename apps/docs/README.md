# EchoPaw documentation site

Astro and Starlight generate a static website. Better-T Stack supports Astro
and Starlight as frontend and docs choices. This project uses those pieces
directly and keeps the website independent from the native app. Bun installs
and runs the tooling. The pinned Astro release requires Node.js 22.23.4 or
later. [Better-T Stack options](https://www.better-t-stack.dev/docs),
[Starlight setup](https://starlight.astro.build/getting-started/).

```bash
bun install --frozen-lockfile
bun run dev
bun run check
bun run build
bun run check:links
```

Content is organized inside `src/content/docs`. The calculator and interface
prototype are browser-only. Fonts are bundled locally. Update setup commands
and screenshots when native behavior is verified.

## Character kit

The EchoPaw character skill has one hand-edited source,
`src/skills/echopaw-character/SKILL.md`. Its frontmatter follows the Agent
Skills format, and its body is the plain text people paste into a chat. The
image rules, the image prompts and the soul.md template are sections of that
file. `src/character-kit/kit.ts` reads them for the pages, so no copy can
drift. The brainstorm and soul.md prompts appear only on the pages and live in
`src/character-kit/page-prompts.md`.

The downloads are static endpoints in `src/pages`, built like `favicon.svg`:

| URL | Built from |
| --- | --- |
| `/skills/echopaw-character/SKILL.md` | The source file, byte for byte |
| `/skills/echopaw-character.zip` | The skill folder at the ZIP root, stored without compression and dated 1980-01-01 so every build is identical |
| `/templates/soul.md` | The soul.md template section |

The skill lives under `src/` on purpose. Vite cannot import from `public/`, so
a copy there would be a second source. Do not add one. The static host picks
the content type from the file extension.

`bun run check` runs `scripts/check-character-kit.ts`. It checks the skill's
frontmatter, size and sections, keeps each prompt at 1,500 characters or
fewer, compares the limits on the pack limits page and in the skill with the
Swift importer, and scans the docs for em dashes and pure white. `bun run
check:links` compares every download with its source, opens the ZIP, counts the
prompt rows and confirms that service links carry no prompt text and that pages
load nothing from other sites.

`src/components/PromptActions.astro` renders a prompt with **Copy prompt**,
copy-and-open links for ChatGPT, Claude, Gemini and Grok, and any downloads.
Without JavaScript the text stays visible and the links still open each site.

## Deployment plan

The intended domain is `echopaw.mrdemonwolf.dev`. On November 18, 2026, it
resolved to the same Cloudflare addresses as a separate probe hostname.
Confirm the exact record, owning zone, project binding and current response
before deployment. The proposed Cloudflare Pages
build uses `apps/docs` as its root, `bun run build` as the build command and
`dist` as the output directory. Pin the matching Bun and Node versions,
verify a preview, confirm the configured canonical site URL and verify HTTPS.
[Cloudflare Pages Astro guide](https://developers.cloudflare.com/pages/framework-guides/deploy-an-astro-site/).
