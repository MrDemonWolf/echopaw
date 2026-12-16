---
title: Connect the Twitch broadcaster
---

EchoPaw signs in through Twitch’s activation page. Its public client ID is built into the app, so there is nothing to register or paste, and EchoPaw needs no client secret. Built from source? Add a client ID as described in [Twitch client ID](/develop/installation/#twitch-client-id). [Device Code Grant](https://dev.twitch.tv/docs/authentication/getting-tokens-oauth/#device-code-grant-flow)

## Sign in as the channel owner

1. Under **Connections** in the sidebar, select **Twitch** and choose **Connect broadcaster**. The status changes to **Waiting for approval**. If the button is unavailable, the line under **Not connected** says why.
2. Choose **Open Twitch to approve**. The link already includes your short-lived sign-in code. Check the account in your browser and approve.
3. Return to the **Twitch** page in EchoPaw and look for **Connected as** with your channel login. **Cancel sign-in** ends a pending attempt. If the code expires, start again.

EchoPaw hides the **Sign-in code** until you choose **Show code**, so a display capture or screen share does not show it to viewers. If Twitch asks for the code, choose **Copy code** and paste it. Copying keeps it hidden. Only enter a code you just requested in EchoPaw. Each new sign-in starts with the code hidden again.

EchoPaw requests no extra permissions for the broadcaster account. It uses the sign-in to confirm your Twitch user ID and login. Whether Twitch accepts a sign-in that lists no permissions still needs a live check, so this step may change. Sign-in leaves live events, chat output and cloud replies off. To switch accounts, disconnect the saved role before connecting again. Review grants in [Twitch Connections](https://www.twitch.tv/settings/connections). [Connect the separate bot](/connect/twitch-bot/)
