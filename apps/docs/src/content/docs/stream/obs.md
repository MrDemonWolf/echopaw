---
title: Set up OBS
---

Start with native per-app audio capture in OBS Studio 30 or later on macOS 15 or later. This path uses no virtual audio driver. The mascot window and one copy of the sample line were recorded on OBS 33.0.1 and macOS 27.0.1.

1. In EchoPaw, select **Show mascot window**. In OBS, add **macOS Screen Capture** in **Window Capture** mode and choose **EchoPaw Mascot**. Turn off **Show cursor**, which OBS turns on by default, so your pointer stays out of the scene ([OBS macOS Screen Capture source](https://obsproject.com/kb/macos-screen-capture-source), checked December 16, 2026). Grant OBS the relevant macOS capture permission. Test alpha against a contrasting scene. If the background is opaque, select **Output** under **Stream** in the EchoPaw sidebar. Turn on **Use green screen** and apply the [OBS Chroma Key filter](https://obsproject.com/kb/chroma-key-filter).
2. Add **macOS Audio Capture** in application mode and choose **EchoPaw**. Capture the game through its own source. Disable overlapping audio from the mascot window capture or all-desktop source if they also carry its voice.
3. Record locally. Play your game, speak into your mic and play a character line separately. Each should move only its intended mixer meter and the recording should contain one copy of each voice.
4. If per-app capture fails, keep macOS output on a physical device and [route only EchoPaw](/stream/audio/) to [BlackHole](https://existential.audio/blackhole/). Add BlackHole as **Audio Input Capture** and disable duplicate per-app or window audio. For headphone monitoring, set the OBS monitoring device to physical headphones and use **Monitor and Output** on the BlackHole source.

```text
EchoPaw voice -> OBS mascot source
Game audio   -> OBS game source
Your mic     -> OBS microphone source
```

See the [OBS macOS capture guide](https://obsproject.com/kb/macos-desktop-audio-capture-guide).

## Troubleshoot the picture and sound

- **Controls in the recording**. Set the source to Window Capture and select **EchoPaw Mascot**. Application or display capture also includes the editor.
- **Your character is visible, but the recording is silent**. Play the sample line and check you can hear it. Confirm the OBS source is active, unmuted and assigned to a track selected for recording. Check the mute state of any scene containing that source. Review OBS access under **System Settings > Privacy & Security > Screen & System Audio Recording**. [OBS recording tracks](https://obsproject.com/kb/multiple-audio-track-recording-guide) · [Apple recording permissions](https://support.apple.com/guide/mac-help/mchld6aa7d23/mac)
- **No character after an emergency stop**. Choose **Resume preview** in the **Rehearsal stopped** banner, then **Show mascot window** in the **Still off after the stop** list. If OBS stays empty, choose **EchoPaw Mascot** again in Window Capture.
- **Audio plays twice**. Use per-app audio or the mascot window’s audio as the one mascot feed. Both worked independently in the local test. Disable overlapping sources, then record another local test.
