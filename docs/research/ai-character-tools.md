# AI tools for making a character, December 15, 2026

Research for the character guide and the EchoPaw character skill. Checked December 15, 2026 by reading each vendor's help pages through an automated fetch that summarizes the page. Nothing below was tested by uploading a skill or generating art, so treat menu paths and limits as findings to recheck, not instructions. Vendor pages here showed no update date unless noted.

## What the guide relies on

- **Paste the skill as the first message.** This works in every chat and needs no account feature, so the guide leads with it. The plain text stays at or under 8,000 characters, a design target that the docs check enforces. ChatGPT does not document a project instruction limit.
- **No official web prefill for ChatGPT, Claude, Gemini or Grok** was found in their help centers. The docs copy the prompt, then open the site, and say so on the button.
- **Claude Desktop documents a prefill link.** `claude://claude.ai/new?q=` opens a new chat with the prompt field filled in for review; it does not send. Values must be URL-encoded, and prompt text is truncated to roughly 14,000 characters. The article does not say whether that counts before or after encoding, or what happens without the app. The docs show this link only as a small extra on rows short enough to fit, measuring the whole encoded link. [Open Claude Desktop with a link](https://support.claude.com/en/articles/14729294-open-claude-desktop-with-a-link)

## Skill formats and upload paths

| Service | Finding | Source |
| --- | --- | --- |
| Claude | Custom skills need code execution turned on. `name` is at most 64 characters and `description` at most 200 on claude.ai. The ZIP must hold the skill folder at its root, named like the skill, not loose files. The help page lists Free, Pro, Max, Ultra, Team and Enterprise plans and points to the skills list at Customize > Skills, but gives no exact upload menu. | [How to create custom skills](https://support.claude.com/en/articles/12512198-how-to-create-custom-skills) |
| Gemini | Customize > Skills > Create > Upload accepts a `SKILL.md` file, a folder, or a ZIP "that contains a SKILL.md file in its main folder". Upload works on the web app and the Mac app. Personal accounts, age 18 or over. Skill names use lowercase words with hyphens. Uploads are capped at 100 MB in total. | [Create and manage skills](https://support.google.com/gemini?p=pn_skills) |
| Gemini Gems | For personal accounts 18 or over, Gems became read-only on November 17, 2026 and are removed on December 17, 2026. Workspace business accounts follow in March 2027 and education accounts in June 2027. | [About the transition from Gems to skills](https://support.google.com/gemini/answer/18560919) |
| ChatGPT | Skills are for eligible Business, Enterprise, Healthcare and Edu users: Plugins, then the Skills tab, Add, Upload from your computer. The page does not name a file format. Projects take instructions under Project settings and are listed for Free, Go, Plus, Pro, Business, Enterprise and Edu. Personal accounts can no longer create or publish new GPTs. | [Skills in ChatGPT](https://help.openai.com/en/articles/20001066-skills-in-chatgpt) · [Projects in ChatGPT](https://help.openai.com/en/articles/10169521-projects-in-chatgpt) · [Creating a GPT](https://help.openai.com/en/articles/8554397-creating-a-gpt) |
| Grok | Skills went live on May 18, 2026 on grok.com, iOS and Android. A skill can come from a conversation, an uploaded file or a blank start. Accepted file types and plans are not documented. | [Grok Skills](https://grok.com/news/grok-skills) |

The ZIP layouts differ. Claude wants the skill folder at the ZIP root, so the download holds `echopaw-character/` and `echopaw-character/SKILL.md`. Gemini's wording can be read as wanting `SKILL.md` at the ZIP root, so the guide tells Gemini users to upload `SKILL.md` itself.

## Image tools

| Tool | Finding |
| --- | --- |
| ChatGPT | OpenAI's API prompting guide says its current GPT Image models support transparent backgrounds and warns that "a drawn checkerboard is not transparency." Whether the ChatGPT app returns real alpha is not documented, and community reports are mixed. The guide asks for transparency and tells readers to check each file. [Image prompting guide](https://developers.openai.com/api/docs/guides/image-prompting) |
| Gemini, Grok | Both make images. Real transparency is untested. |
| Claude | Makes no pictures. The guide uses it for brainstorming and soul.md. |
| macOS Preview | **Tools > Adjust Size** sets a size, and the **Remove Background** button removes a flat background. EchoPaw needs macOS 15 or later, so every user has Preview. [Resize](https://support.apple.com/guide/preview/prvw2015/mac) · [Remove a background](https://support.apple.com/guide/preview/prvw15636/mac) |

## Measured in the repository

- The bundled starter art in `apps/native/EchoPaw/Resources/SampleCharacter` is four 512 × 512, 8-bit PNGs with alpha, read with `sips` on December 15, 2026.
- The OBS mascot window is a 512 × 512 point panel that scales art proportionally (`Services/Capture/MascotWindow.swift`). A 1024 × 1024 canvas therefore stays sharp on a Retina display.
- The importer counts every decoded image, including outfit frames, props and a file listed twice, against one 16,777,216-pixel budget, and every file read against 80 MiB (`Services/Characters/CharacterPack.swift`). At 1024 × 1024 that is 16 images. The docs check reads these limits from the Swift source.

## Rights

The US Copyright Office's report on copyrightability (Part 2, January 29, 2025) concludes that prompts alone generally do not give enough control for the output to be protected, while human-authored expression, edits and the selection or arrangement of material can be. The guide asks for original characters, suggests starting from the creator's own sketch, and tells readers to check each tool's terms for monetized use. [Copyright and Artificial Intelligence, Part 2](https://www.copyright.gov/ai/Copyright-and-Artificial-Intelligence-Part-2-Copyrightability-Report.pdf)

## Recheck before release

- [ ] Upload the ZIP to claude.ai and record the exact menu path.
- [ ] Upload `SKILL.md` and the ZIP to Gemini and record which layout works.
- [ ] Find out which files Grok accepts for a skill.
- [ ] Paste the full skill text into ChatGPT Project instructions and confirm nothing is cut.
- [ ] Test copy-then-open in a new tab in Safari, Chrome and Firefox, including the failure message.
- [ ] Recheck the Claude Desktop link article, including the 14,000 limit and what happens without the app.
- [ ] Generate a reference, talking and blink frame in each image tool and record whether the PNGs have real alpha and the same size.
- [ ] Recheck the Copyright Office guidance and each tool's terms.
