---
title: Connect the Twitch broadcaster
---

## Set the public client ID once

This source build needs a Twitch application registered as a **Public** client. Both the broadcaster and bot use its client ID. Use an EchoPaw registration you control.

1. Sign in to the [Twitch developer console](https://dev.twitch.tv/console/apps) with two-factor authentication enabled. Register an application or manage an existing public client.
2. If the registration form requests a redirect URL, Twitch’s example uses `http://localhost:3000`. Device sign-in completes on Twitch’s activation page and does not start a local web server.
3. Copy the **Client ID**. Under **Connections** in the EchoPaw sidebar, select **Twitch**. In the **Twitch application** box, paste the ID into **Client ID** and choose **Save client ID**. **Open Twitch developer console** below the box opens the same console. EchoPaw needs no client secret. [App registration](https://dev.twitch.tv/docs/authentication/register-app/) · [Device Code Grant](https://dev.twitch.tv/docs/authentication/getting-tokens-oauth/#device-code-grant-flow)

## Sign in as the channel owner

1. Choose **Connect broadcaster**. The status changes to **Waiting for approval**. If the button is unavailable, the line under **Not connected** says why, such as saving a client ID first.
2. Choose **Open Twitch to approve**. The link already includes your short-lived sign-in code. Check the account in your browser and approve.
3. Return to the **Twitch** page in EchoPaw and look for **Connected as** with your channel login. **Cancel sign-in** ends a pending attempt. If the code expires, start again.

EchoPaw hides the **Sign-in code** until you choose **Show code**, so a display capture or screen share does not show it to viewers. If Twitch asks for the code, choose **Copy code** and paste it. Copying keeps it hidden. Only enter a code you just requested in EchoPaw. Each new sign-in starts with the code hidden again.

EchoPaw requests no extra permissions for the broadcaster account. It uses the sign-in to confirm your Twitch user ID and login. Whether Twitch accepts a sign-in that lists no permissions still needs a live check, so this step may change. Sign-in leaves live events, chat output and cloud replies off. To switch accounts, disconnect the saved role before connecting again. Review grants in [Twitch Connections](https://www.twitch.tv/settings/connections). [Connect the separate bot](/connect/twitch-bot/)
