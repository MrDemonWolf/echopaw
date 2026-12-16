# Decisions and open questions

Status reviewed December 16, 2026. The project brief and its three project pages are the product sources. This register captures public decisions and research changes. The personal character, voice design and stream information are maintained outside the public repository.

## Locked

- Swift 6, SwiftUI and Apple Silicon macOS 15+. Use AppKit for capture-window behavior where needed.
- Public GitHub and GPL-3.0. Free and open source initially. Signed and notarized DMG with Sparkle updates.
- Updated November 24, 2026. The streamer can select OpenAI or Google Gemini for the Brain. GPT-6 Luna stays the default. Voice is independent. ElevenLabs is the preferred first cloud voice, and Gemini TTS is a candidate for a later comparison. User-owned keys live in Keychain. No required EchoPaw account, backend or local LLM.
- Twitch primary, with distinct broadcaster and user-controlled bot credentials. OBS is the primary broadcast target. Balanced and always-on PackGuard are defaults, with PG-13 as the default rating.
- Require idle and talking PNGs for a talking character. Other states, microphone features, viewer memory and Stream Deck are optional. Default audio route is System Default. Support explicit output selection.
- EchoPaw stays a working name. Follow MrDemonWolf Brand System v6. The creator's personal character remains separate from the app icon and any public sample art.
- Content rating and personality, approved by the owner on December 15, 2026 in a written brief kept outside the repository. The [handoff](handoff.md) does not cover it yet. Only these five rules are locked:
  - PG-13 is the default rating.
  - Swearing stays sparse and aimed at the situation.
  - Mild, non-explicit innuendo starts off. It needs an explicit opt-in from the creator, and only for a Mature stream.
  - A character's personality describes delivery only. EchoPaw owns the rating and the innuendo setting.
  - PackGuard checks outgoing speech and chat against the active policy, including applicable platform rules.
- Personality file name, approved by the owner on December 15, 2026. The file is `soul.md` in lowercase, following the SOUL.md convention other agent tools use for voice and personality. When EchoPaw reads it, `SOUL.md` is accepted too, a folder with both spellings is rejected, and the app labels it Personality. The template opens by saying no file can change EchoPaw's settings or PackGuard. [Write a soul.md](../../apps/docs/src/content/docs/character/soul.mdx)
- Character skill and prompt license, approved by the owner on December 15, 2026. The character skill with its image prompts and soul.md template (`apps/docs/src/skills/`) and the page prompts (`apps/docs/src/character-kit/page-prompts.md`) are dedicated to the public domain under CC0-1.0, so streamers can paste and adapt them freely. The skill's `license` field, the README and the character pages say so. Make your own character adds, beside the dated copyright caveat, that EchoPaw claims nothing in the characters people make. The app, the docs site code and the rest of the repository stay GPL-3.0. [CC0-1.0 legal code](../../LICENSES/CC0-1.0.txt) · [Make your own character](../../apps/docs/src/content/docs/character/create.mdx)
- Native design pass, approved by the owner on December 16, 2026 with every recommendation in the [design review](../research/design-review-2026-12-16.md). A1 to A6 and C1 are built. One line per owner call:
  - B1: the sidebar page Audio & capture is now Output, and API Keys is API keys. The 176-point sidebar token stays. Round 2 found why the sidebar drew narrower and fixed it (C3).
  - B2: the toolbar always shows Emergency stop, disabled while stopped. A stopped banner on Dashboard and Character carries Resume, and the Session menu keeps its separate items. Round 2 renamed the banner and the button (C14 and C15 below).
  - B3: Blue 600 `#1178B8` is the app's global accent. Native body text uses the system font, Montserrat stays for display headings, and the app bundles no Roboto. Roboto stays the docs and web body face.
  - B4: the setup window and Help item are Quick Start, the welcome strip reads Ready now, Coming soon and You check it in OBS, the pose is Talking, the Character section is Look, menu and menu bar items use Title Case while in-window buttons keep sentence case, and I saw and heard the mascot is the default button.
  - B5: in light appearance the preview stage uses the off-white `EP.paper` base, with 16-point tiles at about 1.08:1.
  - B6: Reduce Motion pauses automatic blinks in the in-app preview only. The OBS mascot window follows only the Auto-blink switch.
- Character-neutral copy, directed by the owner on December 16, 2026. The streamer can bring any character, so app and docs copy says your character and never assumes a wolf. Only the built-in starter is a wolf: starter wolf names it, and Blue wolf is its sample name. Mascot window names only the OBS capture window. The starter personality is written for any character. This renames the B4 default button to I saw and heard my character.
- Twitch sign-in, approved by the owner on December 16, 2026. EchoPaw uses WolfWave's model:
  - One EchoPaw Twitch application, registered as a Public client.
  - Its client ID is built into the app from an ignored Config.xcconfig. CI writes that file from the TWITCH_CLIENT_ID secret.
  - Device Code Grant with no client secret and no EchoPaw auth server.
  - Streamers never enter a client ID. A build without one keeps Connect off and says why.
  - Tokens from another client ID are removed and the role shows Not connected.
  - [Twitch architecture](../architecture/twitch.md)
- Native design pass round 2, approved by the owner on December 16, 2026 with every recommendation in the [round 2 design review](../research/design-review-round-2-2026-12-16.md). Waves 1 and 2 are built. B1 is done: CI run 49925681806 (December 16, 2026) measured Blue 600 on the filled controls, the Quick Start step capsules and the welcome symbols on macOS 26. On macOS 15, the same run drew the capsules and symbols in Blue 600 and the filled buttons as a gradient near it. B21 waits for OBS hardware. A13, the Twitch half of A10 and the client ID link in B12 no longer apply, because the client ID ships in the app. One line per owner call:
  - C14: the stopped banner button is Resume. The copy pass on December 16, 2026 renamed it from Resume preview, with the Session and menu bar items, the Quick Start fix and every reason that points to it. The Character menu item is Auto-Blink in Title Case, and the inspector switch stays Auto-blink.
  - C15: the local character, with its mouth following the microphone, is meant for real streams now. Live arming gates only Twitch chat and AI replies. The copy pass on December 16, 2026 replaced the rehearsal wording with what is off: the Dashboard line reads Twitch chat and AI replies are off, the banner heading reads EchoPaw is stopped, the menu bar item reads EchoPaw, stopped, reasons start with Stopped, and the Quick Start finish title reads Your character is ready. Talk rehearsal and Private Brain rehearsal keep their names, because each one is a try-out of a feature that has no live reply yet.
  - C11: the feature is Mouth movement everywhere, and its switch reads Move your character’s mouth when you speak.
  - The starter personality stays character-neutral, as already shipped.

## Proposed for the first build

- Start with one app and one test target. Validate render and audio in a signed test build before adding provider connections.
- Primary OBS path is a capture window plus per-app audio. Use an explicit color-key fallback only after testing it. If a specific output disappears, stop the current item and ask the streamer to confirm a replacement before resuming.
- Enable public provider features only after policy confirmation. While gated, keep safe local preview, synthetic scenarios and local Twitch event animations where authorized.
- Use an Astro and Starlight static docs site with Bun and TypeScript. This matches the Better-T Stack Astro/Starlight choices without generating an unused application stack. Keep website code independent of the Swift app.
- Start with native in-app keyboard controls and reserve deck actions for an optional plugin. Begin with local-only mic activity after core streaming and audio validation. Treat keyword listening as an independent milestone.
- Reserve durable viewer memory for later, where opt-in, deletion and third-party terms can be tested. Use small settings storage and introduce transactional storage only as needed.

## Decisions still open

| Decision | Evidence to close it |
| --- | --- |
| Final app name, icon and identifiers | Search similar marks in launch markets, review overlap, then approve the name and rendered icon. [Naming](../research/naming.md). |
| Twitch data in third-party providers | Confirm written scope under the Twitch Developer Services Agreement before sharing upstream data or derived text. Scope viewer memory, retention and downstream deletion. |
| Public OpenAI desktop BYOK | Confirm the proposed local user-owned key flow is compatible with provider policy. Confirm account access to Responses and moderation, and distribution controls. |
| Public Gemini integration | Clarify operator-provided desktop keys and audience eligibility, especially viewer-driven Twitch use. Verify paid-service requirements where applicable. [Google key guidance](https://aistudio.google.com/docs/api-key) · [Gemini terms](https://aistudio.google.com/docs/terms) |
| OBS alpha and device-loss recovery | Record evidence on macOS 15 and a current macOS release. Check capture and routing at normal stream load. |
| Voice plan, model and rights | Confirm actual account entitlement, compatible voice and broadcast license. Check metering and format support before choosing the production profile. |
| Controls, speech and IPC | Verify VoiceOver, reduced motion and background shortcuts. Prove local wake reliability, then test Elgato hardware and packaging before promising it. |

### Mild innuendo opt-in

The owner suggested an **Allow mild innuendo** control under PackGuard, available only for Mature and reset to off for each stream, and one rephrase after a rejected line. Both are suggestions, not decisions. Every row below is a recommendation until the owner approves it. The design that follows these recommendations is in [PackGuard](../architecture/packguard.md#mild-innuendo-opt-in-proposed).

| Decision | Recommendation and evidence to close it |
| --- | --- |
| Where the control lives | One control: a checkbox in the arming step, shown only for a Mature session. The PackGuard screen shows its state read-only. When it is unavailable, the reason sits beside it ([design system](design-system.md), Unavailable state). One copy of the state leaves one way for it to carry over. |
| What "one stream" means | An armed EchoPaw session, sharing one session ID with the per-stream budget caps ([scheduler](../architecture/reaction-scheduler.md#budget-proposals), [budgets](budgets.md)). The opt-in is derived, not stored: it is on only while the rating is Mature, its recorded session ID equals the current armed session, less than 12 hours have passed and the Mac has not slept or re-armed. Disarm, Emergency stop, leaving Mature, relaunch, Reset and a reliable Twitch offline report are tests of that rule. Resume never restores it. |
| Rehearsal preview | Allow the same checkbox when arming a rehearsal, so the streamer hears it privately first. A rehearsal has its own session ID, so a live session can never read a rehearsal opt-in. Add a test. Rehearsal and live are already separate sessions ([scheduler](../architecture/reaction-scheduler.md#presets)). |
| Twitch labels | Fail closed. Keep the opt-in unavailable until a dated manual recheck of Twitch's Content Classification Guidelines. If the recheck shows the Sexual Themes label is required, read the labels with Helix Get Channel Information and deny when they are missing or unreadable. The confirmation names the scope, asks the creator to confirm the stream is on Twitch and carries the right labels, and states that labels are the streamer's duty. [Content Classification Guidelines](https://safety.twitch.tv/s/article/Content-Classification-Guidelines?language=en_US) · [Get Channel Information](https://dev.twitch.tv/docs/api/reference/#get-channel-information) |
| Speech only, or chat too | Speech only in v1. Chat text persists and a sent message cannot be retracted. |
| Innuendo aimed at a viewer or a real person | Always deny, opt-in or not. |
| After a rejected line | No retry in v1; use a silent animation. A rephrase needs a second generation, and the scheduler allows one AI request per accepted event ([scheduler](../architecture/reaction-scheduler.md#balanced-defaults)). Reconcile with **Rewrite safely** once budgets are measured. |
| Input or output | Output only. Viewer input keeps the normal rating rules, so viewers cannot use the opt-in to steer content. |
| Preset name | "Mature" in the UI, with a footer saying it stays within the safety floor and Twitch rules. The approved rules say Mature, so the PackGuard design now uses that name instead of "Twitch-safe Mature". |
| Does Mature itself reset each stream? | No. The rating persists like other settings. Only the opt-in resets. |
| Destinations EchoPaw cannot see | Speech goes to the voice provider and then through OBS to wherever the streamer broadcasts, which EchoPaw cannot observe. Check speech against Twitch rules as the baseline. Any chat destination without a reviewed rule set stays closed, with the opt-in off there. |
| When the control lands | Docs now. The policy model lands with the PackGuard contract (handoff item 3). The visible control lands with live arming (item 5) and the first generated speech route (item 6). |

See the [risk matrix](../research/feasibility.md) for release gates and the [roadmap](roadmap.md) for sequencing.
