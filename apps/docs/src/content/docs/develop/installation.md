---
title: Developer installation
---

## Native app

Use a Mac with Apple silicon, macOS 15 or later and full Xcode selected. From the repository root:

```bash
./scripts/run-native.sh
```

This builds and opens the offline preview using the shared EchoPaw scheme.

## Twitch client ID

This step is optional. Without a client ID, your build runs with Twitch **Connect** off and the Twitch page says why. CI builds EchoPaw’s own client ID into the test builds it publishes from `main`.

1. Sign in to the [Twitch developer console](https://dev.twitch.tv/console/apps). Your Twitch account needs two-factor authentication.
2. Register an application with a unique name and set its client type to **Public**. The form requires a redirect URL, so enter `http://localhost:3000`. Device sign-in never uses it.
3. From the repository root, copy the template, then paste your application’s **Client ID** after `TWITCH_CLIENT_ID =` in the copy:

   ```bash
   cp apps/native/Config/Config.xcconfig.example apps/native/Config/Config.xcconfig
   ```

4. Rebuild with `./scripts/run-native.sh`.

The client ID is public, not a secret. `Config.xcconfig` is ignored anyway, so the ID stays out of the repository and forks use their own Twitch application. Never add a client secret. EchoPaw does not use one. [App registration](https://dev.twitch.tv/docs/authentication/register-app/)

## Docs site

Install [Bun](https://bun.sh/) and the Node version required by the pinned Astro release. From your checkout:

```bash
cd apps/docs
bun install --frozen-lockfile
bun run dev
```

To validate the static build:

```bash
bun run check
bun run build
bun run check:links
```

Open the printed local address. The browser demo and docs run without Twitch, OpenAI or ElevenLabs credentials.
