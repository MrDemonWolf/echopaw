---
title: Connect the Twitch broadcaster
---

You sign in on Twitch’s own activation page, so EchoPaw never sees your password and there is nothing to register or paste. If you built EchoPaw from source, set up [Twitch sign-in for your build](/develop/installation/#twitch-client-id) first. [Device Code Grant](https://dev.twitch.tv/docs/authentication/getting-tokens-oauth/#device-code-grant-flow)

## Sign in as the channel owner

1. Under **Connections** in the sidebar, select **Twitch** and choose **Connect broadcaster**. The status changes to **Waiting for approval**. If the button is unavailable, the line under **Not connected** says why.
2. Choose **Open Twitch to approve**. The link already includes your sign-in code. Check that Twitch shows your broadcaster account, then approve before the time shown beside **Cancel sign-in**.
3. Return to the **Twitch** page in EchoPaw and look for **Connected as** with your channel login. **Cancel sign-in** ends a sign-in you no longer want. If the code expires, choose **Connect broadcaster** again.

EchoPaw hides the **Sign-in code** until you choose **Show code**, so a display capture or screen share does not show it to viewers. If Twitch asks for the code, choose **Copy code** and paste it. Copying keeps it hidden. Only enter a code you just requested in EchoPaw. Each new sign-in starts with the code hidden again.

EchoPaw asks for no extra permissions for the broadcaster account. It uses the sign-in only to know which channel is yours. Whether Twitch accepts a sign-in that lists no permissions still needs a live check, so this step may change. Signing in leaves live events, chat output and cloud replies off. To switch accounts, choose **Disconnect…** and then connect again. Review what you have approved in [Twitch Connections](https://www.twitch.tv/settings/connections). [Connect the separate bot](/connect/twitch-bot/)
