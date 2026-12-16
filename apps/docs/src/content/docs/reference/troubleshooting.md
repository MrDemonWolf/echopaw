---
title: Troubleshooting
---

| What you see | Try this first |
| --- | --- |
| The character jumps | Export both PNGs on the same canvas with the same anchor, then [import](/character/import/) again. |
| OBS shows a blank window | Confirm screen capture permission and the selected mascot window, then follow the [OBS test](/stream/obs/). |
| Your character’s voice plays twice | Disable overlapping desktop or window audio. Check the recording track assignments. |
| A headset disconnects | **Output** lists it as not connected. Reconnect it or choose another output, then play [the sample line](/stream/audio/) again. |
| The mic never reacts | Confirm the selected input, macOS permission and activity meter. Retry with a physical mic. |
| Keyword recognition is unreliable | Use headphones, choose a distinct phrase and try [push-to-talk](/stream/keyword/). |
| Connect is unavailable: **Twitch sign-in is not set up in this build** | Use a test build from GitHub. If you build EchoPaw from source, add a client ID as described in [Twitch client ID](/develop/installation/#twitch-client-id) and rebuild. |
| Twitch connects but your character ignores chat | The pilot verifies account identity. Live chat reactions are planned. |
| The sample is silent but your character is visible | Check the output device and volume. If the session is stopped, choose **Resume**. If muted, choose **Unmute speech**, then **Play sample line**. |
| An API test fails | Verify provider status, valid scoped keys, model or voice access and billing. The app shows whether the key was saved. |

For help, share app and OS versions, a timestamp and short redacted steps in the [GitHub issue tracker](https://github.com/MrDemonWolf/echopaw/issues). Report security concerns using the [security policy](https://github.com/MrDemonWolf/echopaw/blob/main/SECURITY.md).
