# EchoPaw

![EchoPaw wolf in a speech bubble](assets/icons/echopaw-readme.svg)

EchoPaw is a native PNGTuber app for Macs with Apple silicon. Bring your
own character or start with the blinking starter wolf, play a line through
your chosen audio output, and capture it in OBS. Your character works
offline without accounts or keys.

![EchoPaw dashboard showing the starter wolf and its playback controls](docs/onboarding/screenshots/rehearsal-dashboard.png)

## Features

- **Bring two PNGs.** Choose idle and talking poses. Add closed-eye art
  for blinking during speech, or use the starter wolf.
- **Check before you stream.** Test playback, mute speech, and check the
  mascot window in OBS first.
- **Connect optional services.** Check provider access
  and connect separate Twitch broadcaster and bot accounts. Live chat,
  cloud speech and Stream Deck controls are on the [pilot checklist](docs/product/next-steps.md).

## Getting started

On a Mac with Apple silicon, macOS 15 or later, and full Xcode selected,
run these commands from Terminal:

```bash
git clone https://github.com/MrDemonWolf/echopaw.git
cd echopaw
./scripts/run-native.sh
```

## Usage

1. In onboarding, choose **Play sample line**. Watch your character blink
   while the spoken line drives its mouth.
2. On the dashboard, choose **Show mascot window**. In OBS, select
   **EchoPaw Mascot** and make a short test recording.
3. In **Character**, replace the idle and talking PNGs when you’re ready.

For optional setup, see the [audio routing guide](apps/docs/src/content/docs/stream/audio.md),
[character import guide](apps/docs/src/content/docs/character/import.md)
and [starter personality](apps/docs/src/content/docs/character/personality.md).

## Tech stack

| Layer | Technology |
| --- | --- |
| Desktop app | Swift 6, SwiftUI, AppKit for the capture window, Apple Silicon macOS 15+ |
| Docs and prototype | Astro, Starlight, TypeScript and Bun |

## Development

Use Bun 1.4.4 and Node.js 22.23.4 or later, as required by the pinned Astro
version. From the repository root:

```bash
cd apps/docs
bun install --frozen-lockfile
bun run dev
```

`bun run check` type-checks the docs. `bun run build` builds the static site.
Run `bun run check:links` afterward to verify generated internal links and the
calculator examples. See [contributing](CONTRIBUTING.md) for the workflow.

## Project structure

```text
apps/native/      Xcode project, Swift app and tests
apps/docs/        Static website and browser prototype
apps/streamdeck/  Optional plugin plan
assets/           Brand assets, icon exports and previews
design-system/    Shared design tokens and visual conventions
docs/             Research, design, architecture and legal drafts
```

## License

[![GitHub license](https://img.shields.io/github/license/MrDemonWolf/echopaw.svg?style=for-the-badge&logo=github)](LICENSE)

EchoPaw is licensed under [GPL-3.0](LICENSE). The character skill with its
prompts and soul.md template (`apps/docs/src/skills/`) and the page prompts
(`apps/docs/src/character-kit/page-prompts.md`) are dedicated to the public
domain by MrDemonWolf, Inc. under [CC0-1.0](LICENSES/CC0-1.0.txt). See [third-party
disclosures](docs/legal/third-party.md) for service and asset terms.

## Contact

- Project questions and feedback go to [GitHub Issues](https://github.com/MrDemonWolf/echopaw/issues) or [Discord](https://mrdwolf.net/discord).
- Report security concerns using the [security policy](SECURITY.md).

Made with love by [MrDemonWolf, Inc.](https://www.mrdemonwolf.com)
