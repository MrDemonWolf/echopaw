---
title: Security and privacy
---

The current offline app uses local character files and a bundled sample line. Optional mouth movement from your microphone and supported keyword detection run on this Mac. Listening stops on emergency stop. Recent activity is limited to the last five action labels and their times, kept in memory only.

EchoPaw keeps saved OpenAI, Google Gemini and ElevenLabs keys and each Twitch account’s OAuth tokens in macOS Keychain. **Check and save** sends the candidate key to its provider’s HTTPS API for a read-only authentication check before storing it. No chat, prompts or audio are part of that request. The public Twitch client ID is built into the app. Twitch sign-in, token checks, refresh and revocation contact Twitch. The offline preview needs no accounts.

| Feature | Data path |
| --- | --- |
| Your character on this Mac | Local images and a bundled sample line. |
| Twitch connection | Twitch verifies the selected role and returns its user ID and login. Live event delivery is pending. |
| Private Brain rehearsal (developer build) | **Send sample** sends a fixed made-up scene to the selected provider. EchoPaw checks a reaction code and displays a built-in line. [Google data use](https://aistudio.google.com/docs/terms) · [OpenAI data controls](https://developers.openai.com/api/docs/guides/your-data) |
| Cloud dialogue and moderation (planned) | Eligible, approved text goes to the chosen Brain after the required moderation checks. |
| Cloud speech (planned) | Only the approved voice line and synthesis settings go to ElevenLabs. |
| Mouth movement | Audio stays on your Mac and is discarded. |
| Keyword recognition | Local where supported. Current Talk rehearsal keeps the transcript on this Mac. Any future cloud voice question requires consent and must identify the destination. |
| Viewer memory | Off by default. Optional short local summaries require opt-in and deletion controls. |

To revoke access, disconnect the service in EchoPaw and revoke its credential with the provider as appropriate. To clear data on this Mac, use **General → Reset EchoPaw…** for settings and saved credentials, and **Character → Change character → Remove Imported Character…** for imported art. Reset does not delete an imported character. [Uninstall and remove data](/start/install/#uninstall-and-remove-data) lists the files and folders EchoPaw uses. See the [privacy draft](https://github.com/MrDemonWolf/echopaw/blob/main/docs/legal/privacy.md) and [security policy](https://github.com/MrDemonWolf/echopaw/blob/main/SECURITY.md).
