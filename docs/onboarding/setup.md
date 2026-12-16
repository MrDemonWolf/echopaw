# First-time setup

## Current macOS onboarding

Quick Start has a welcome, a playable sample and an optional OBS check: **Welcome to EchoPaw**, **Hear your character** and **Check OBS**. Each step name in the progress line is the step's heading. The welcome shows three parts, each with its status: **You talk** (Ready now), **Your character replies** (Coming soon) and **Picture and sound** (You check it in OBS). Progress and navigation stay in place as the content scrolls. Escape goes back when there is an earlier step. Closing the window saves the step. Skipping or finishing ends automatic prompts. **Help > Quick Start** and the EchoPaw menu bar item reopen it. [WolfWave onboarding source](https://github.com/MrDemonWolf/wolfwave/blob/2a9629d497b12b14ee4a357b6b4519749f95143d/apps/native/WolfWave/Views/Onboarding/OnboardingView.swift)

**Check OBS** leads with record, play and play back, then numbers the setup: show the mascot window; in OBS, add macOS Screen Capture in Window Capture mode, select EchoPaw Mascot and turn off **Show cursor**, which OBS turns on by default; add macOS Audio Capture for EchoPaw; record while the sample line plays; stop and play the recording back. [OBS macOS Screen Capture source](https://obsproject.com/kb/macos-screen-capture-source), checked December 16, 2026. After reviewing the recording, the streamer can choose **I saw and heard my character**, which is the default button, so Return chooses it.

When **Play sample line** is dimmed, the line beside it names the reason and offers its fix: **Resume preview** after a stop, **Unmute speech** while muted, and on **Check OBS**, **Choose audio output** when the selected output is missing. The same reason view sits under the Character transport and on the Microphone **Sample line** row. Character leaves Resume to its **Rehearsal stopped** banner, and Microphone shows the stop as a reason only.

The finish screen reports **Sample line played** or **Sample line skipped**, and **Picture and sound confirmed in OBS** or **OBS check skipped**. **Use your own art** closes Quick Start and opens Character. An optional **Practice the stop** says "This really stops sound, listening and the mascot window." **Try Emergency stop** names Shift-Command-K and runs the real stop, the real **Rehearsal stopped** banner offers **Resume preview**, and one line points to the EchoPaw menu bar item. Speech stays muted after Resume, so the finish screen offers **Unmute speech**. Nothing turns back on by itself, and practice never asks for microphone access. **Open Dashboard** closes Quick Start.

Optional setup, window interactions and shortcuts live on the [docs site](../../apps/docs/src/content/docs/start/advanced-setup.md). Use **General → Reset EchoPaw…** to clear the app’s preferences and local copies of credentials. Reopen EchoPaw for a fresh Quick Start prompt. Manage online access in each provider account.

Apple recommends interactive practice and deferring optional configuration. Magnific’s web welcome pairs a brief explanation with a primary action and a nearby skip choice. EchoPaw follows that structure with native SwiftUI controls and an offline sample. [Apple onboarding guidance](https://developer.apple.com/design/human-interface-guidelines/onboarding) · [Magnific welcome on Mobbin](https://mobbin.com/screens/6e83526c-808c-467b-b0e9-0e66dde22896)

## Future setup specification

Research reviewed 2026-11-18. Start in Preview. Keep optional setup in the website guides. Preview simulations never post to Twitch, synthesize with cloud services, or broadcast. A separate explicit provider test can use a key and incur usage. Starting an EchoPaw session enables the selected integrations, while OBS controls recording and broadcasting.

## Quick Start

Five minutes is a usability target from an installed app to a successful local preview. Test it with first-time streamers.

| Step | Action and purpose | Recovery |
| --- | --- | --- |
| 1 of 3 · Choose a character | Open the sample or choose a folder with `idle.png` and `talking.png`. Show both states before continuing. | Keep the picker open and name a missing, invalid, or mismatched image. Offer **Use sample** and **Choose another folder**. |
| 2 of 3 · Try a reaction | **Preview reaction** alternates idle and talking art with a fixed on-screen line. **Test output** is a separate local fixed-clip action at a low level. Start on **System Default**. | Show the detected output and let the user retry the local clip or finish with silent preview. |
| 3 of 3 · Finish | Open Dashboard in Preview with the character visible, Balanced selected, and microphone off. Offer a link to set up streaming later. | Recover the last valid character and in-progress setup on restart. |

Use small progress text with the current step title, one primary action, Back and Cancel. Point streamers to the docs for optional services. Show an accessible explanation that the overlay and local audio are only going to this Mac. When capture verification differs, explicitly state that OBS is a separate app and may already be capturing.

## Optional setup topics

Document one area at a time. Keep the corresponding test and recovery controls on that settings page and show the current status with readable text.

| Area | Default and reason | Error and recovery |
| --- | --- | --- |
| Character | Start with two matching PNGs. Extras appear only once core states pass preview. | Preserve the last valid pack and show which file to correct. Offer numeric placement and reset. |
| Voice & AI | Connect separately. Show where provider data goes, which actions can cost money, selected model, license status, and an explicit local-only alternative. Ask whether the intended output is monetized. | Keep pasted keys masked. Invalid key offers Replace key. Rate limit shows when retry is available. Unsupported or unlicensed selections stay unavailable with a direct explanation. |
| Twitch | Connect broadcaster and bot on separate rows. Explain scopes on the relevant feature only. Keep Twitch-to-cloud gated pending provider and platform clearance. | Show the authenticated identity before confirming. An expired code offers **Get a new code**. A mismatch offers **Switch account**. Passive authorization never posts chat. |
| OBS and Audio Output | Use separate capture and sound checks. System Default with verified OBS per-app capture is the simple starting route. | Show which app needs the macOS permission. Offer a one-source recording check for missing or doubled audio, and the advanced virtual route only when needed. |
| Reactions and PackGuard | Balanced, PG-13 and mild innuendo off. Preview a mention and a redeem using safe fixtures. Explain why a moderation failure silences output. | Link the blocked action to a safe decision reason and offer a canned demo or silent animation without exposing rejected input. |
| Microphone | Activity and keyword listening both off. Ask only on the explicit toggle. Preview the local input level and allow push-to-talk where available. | Denied access links to System Settings. Lost hardware shows **Microphone disconnected** and pauses that feature. A missing keyword backend leaves the listening mode unavailable. |
| Stream Deck | Optional connection after core setup. Keep controls usable with native menus and keyboard. | Show disconnected state and connection instructions. Failure never changes a streaming control. |
| Review | Show Preview, credentials status, selected sound route, budget, content rating and **Emergency stop**. Proposed: show whether mild innuendo is on for this session. Optionally test in a local OBS recording. | Each incomplete requirement links back to its exact setting. Live remains inactive until separately armed. |

Example recovery copy:

- **Twitch code expired.** Get a new code to continue. Your character and audio settings are saved.
- **Microphone access is off.** Enable EchoPaw in System Settings to use voice reactions. You can continue without a microphone.
- **Headphones disconnected.** Speech is paused. Reconnect your headphones or choose another output.
- **Safety check unavailable.** Speech and chat responses are paused. You can still preview character states.
- Proposed, pending the open decision in [decisions](../product/decisions.md#mild-innuendo-opt-in): **Mild innuendo turned off.** The stream ended. Turn it on again when you arm your next Mature stream.

## Acceptance checks

- [ ] Fresh install reaches a sample preview without network access, credentials, microphone permission or a virtual driver.
- [ ] Keyboard-only users can complete onboarding and find the relevant settings. VoiceOver identifies step, purpose, focused field, result, and next action.
- [ ] Simulate button, local clip test, provider test, and actual send have separate labels and permissions. Simulated tests have no outgoing writes.
- [ ] Go back from every step without re-prompting for a granted permission or rerunning a paid test.
- [ ] When focus returns from a browser or System Settings, restore the initiating control and announce a useful status update. Avoid repeated announcements from meters.
- [ ] Test clean install, returning user, canceled sign-in, invalid/missing assets, denied mic permission, voice licensing block, wrong OBS source and disconnected output. Keep the local preview usable.
- [ ] Prototype observation with three to five first-time streamers. Record time to preview, tasks requiring help and first recovery success. The time target remains unmeasured.

## Reference patterns

- Life Reset’s iOS walkthrough uses one prompt per page and a persistent progress treatment. Use a compact macOS step label and native buttons. [Mobbin flow](https://mobbin.com/flows/e91bc9a4-db92-449a-8de2-2d5e81381f6b?tab=screens)
- Canva’s web connected apps use one row per service with actions attached to the row. Show broadcaster, bot, OpenAI and ElevenLabs as separately actionable connections. [Mobbin screen](https://mobbin.com/screens/d6790bb0-b827-473a-9991-526c3f4b03f3)
- Quo’s web audio settings place an input meter under its device and Test audio next to the speaker picker. Pair each EchoPaw test with its own source or destination. [Mobbin screen](https://mobbin.com/screens/f99800d4-e789-47a8-8d2f-2a2aa8d75365)
- Flo’s iOS customization shows selected choices immediately. EchoPaw’s character inspector should update its own preview when safe and show the current selection in text. [Mobbin screen](https://mobbin.com/screens/11d4818e-5e46-4e2f-a821-03fd44f06761)
- CapCut’s iOS prompt puts purpose next to the choice. Adopt the timing and plain explanation, with an explicit cancel before the real macOS prompt. [Mobbin screen](https://mobbin.com/screens/a42c5955-a17e-4abd-80e9-db05b8401273)
- Steep’s web settings show a retry action in the failed connection panel. Keep EchoPaw’s next step similarly close, with sanitized details. [Mobbin screen](https://mobbin.com/screens/c70f80de-5c92-4044-b3b5-b44b819647b9)
- Contra’s web settings show a preview alongside the setting it affects. Adopt paired preview and control placement in Character and The Brain using native layout. [Mobbin screen](https://mobbin.com/screens/bdb59499-1ae4-46dc-8a25-9de7be5e2a71)

[Apple designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos) · [Mac media capture authorization](https://developer.apple.com/documentation/bundleresources/requesting-authorization-for-media-capture-on-macos) · [Apple privacy guidance](https://developer.apple.com/design/human-interface-guidelines/privacy) · [Screen map](screen-map.md)
